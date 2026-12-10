import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tokokita/data/order_store.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await OrderStore.loadPersistedOrders(
      initialStock: {'hoodie-1': 10},
      forceReload: true,
    );
  });

  test('Includes rejected payments in the failed order filter', () {
    expect(
      OrderStore.matchesStatusFilter(
        'Pembayaran Ditolak',
        'Gagal atau kedaluwarsa',
      ),
      isTrue,
    );
  });

  test(
    'Keeps checkout details, decrements stock once, and persists progress',
    () async {
      await _createPendingOrder('DEMO-ORDER-1');
      final pending = OrderStore.orderFor('DEMO-ORDER-1')!;
      expect(pending['productName'], 'Hoodie Premium ×2');
      expect(pending['qty'], 2);
      expect(pending['recipientName'], 'Nama Pembeli');
      expect(pending['shippingAddress'], 'Jalan Contoh No. 8, Jakarta');
      expect((pending['items'] as List).single['size'], 'M');
      expect(OrderStore.stockFor('hoodie-1'), 10);

      final paid = await OrderStore.completeDemoPayment('DEMO-ORDER-1');
      expect(paid['status'], 'Sedang Dikemas (Simulasi)');
      expect(OrderStore.stockFor('hoodie-1'), 8);
      await expectLater(
        OrderStore.completeDemoPayment('DEMO-ORDER-1'),
        throwsStateError,
      );
      expect(OrderStore.stockFor('hoodie-1'), 8);

      final shipped = await OrderStore.advanceFulfillment('DEMO-ORDER-1');
      expect(shipped['status'], 'Sedang Dikirim (Simulasi)');
      expect(shipped['trackingNumber'], 'DEMO-DEMO-ORDER-1');
      final completed = await OrderStore.advanceFulfillment('DEMO-ORDER-1');
      expect(completed['status'], 'Selesai (Simulasi)');

      await OrderStore.loadPersistedOrders(forceReload: true);
      final restored = OrderStore.orderFor('DEMO-ORDER-1')!;
      expect(restored['totalPrice'], 'Rp 508.000');
      expect(restored['paymentMethod'], 'GoPay / QRIS');
      expect((restored['items'] as List).single['quantity'], 2);
      expect((restored['statusHistory'] as List), hasLength(4));
      expect(OrderStore.stockFor('hoodie-1'), 8);
    },
  );

  test('Updates the shipping address only while payment is pending', () async {
    await _createPendingOrder('DEMO-ADDRESS-UPDATE');

    final updated = await OrderStore.updatePendingOrderShippingAddress(
      orderId: 'DEMO-ADDRESS-UPDATE',
      recipientName: 'Pembeli Baru',
      recipientPhone: '08123456789',
      shippingAddress: 'Jalan Baru No. 10, Bandung',
      recipientLatitude: -6.9,
      recipientLongitude: 107.6,
    );
    expect(updated['recipientName'], 'Pembeli Baru');
    expect(updated['recipientPhone'], '08123456789');
    expect(updated['shippingAddress'], 'Jalan Baru No. 10, Bandung');
    expect(updated['recipientLatitude'], -6.9);
    expect(updated['recipientLongitude'], 107.6);

    await OrderStore.loadPersistedOrders(forceReload: true);
    expect(
      OrderStore.orderFor('DEMO-ADDRESS-UPDATE')!['shippingAddress'],
      'Jalan Baru No. 10, Bandung',
    );

    await OrderStore.completeDemoPayment('DEMO-ADDRESS-UPDATE');
    await expectLater(
      OrderStore.updatePendingOrderShippingAddress(
        orderId: 'DEMO-ADDRESS-UPDATE',
        recipientName: 'Pembeli Baru',
        recipientPhone: '08123456789',
        shippingAddress: 'Jalan Lain No. 1, Bandung',
      ),
      throwsStateError,
    );
  });

  test('Migrates saved product image paths after image file renames', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'local_store_simulation_v3',
      jsonEncode({
        'ordersByScope': {
          'guest': [
            {
              'orderId': 'LEGACY-IMAGE-ORDER',
              'status': 'Selesai',
              'productName': 'Hoodie',
              'totalPrice': 'Rp 249.000',
              'image': 'assets/images/pk_001.jpg',
              'items': [
                {'image': 'assets/images/ak_003.jpg'},
              ],
            },
          ],
        },
        'inventory': <String, int>{},
      }),
    );

    await OrderStore.loadPersistedOrders(forceReload: true);

    final order = OrderStore.orderFor('LEGACY-IMAGE-ORDER')!;
    expect(order['image'], 'assets/images/pk_001.jpeg');
    expect(
      (order['items'] as List).single['image'],
      'assets/images/ak_003.jpeg',
    );
  });

  test(
    'Failure, expiry, retry, and cancellation never decrement stock',
    () async {
      await _createPendingOrder('DEMO-ORDER-2');
      await OrderStore.markPaymentFailed('DEMO-ORDER-2');
      expect(
        OrderStore.orderFor('DEMO-ORDER-2')!['status'],
        'Pembayaran Gagal (Simulasi)',
      );
      expect(OrderStore.stockFor('hoodie-1'), 10);

      await OrderStore.retryPayment('DEMO-ORDER-2');
      await OrderStore.expirePayment('DEMO-ORDER-2');
      expect(
        OrderStore.orderFor('DEMO-ORDER-2')!['status'],
        'Pembayaran Kedaluwarsa (Simulasi)',
      );
      expect(OrderStore.stockFor('hoodie-1'), 10);

      await OrderStore.retryPayment('DEMO-ORDER-2');
      await OrderStore.cancelOrder('DEMO-ORDER-2');
      expect(
        OrderStore.orderFor('DEMO-ORDER-2')!['status'],
        'Dibatalkan (Simulasi)',
      );
      expect(OrderStore.stockFor('hoodie-1'), 10);
    },
  );

  test('Cancels packed orders and restores stock before shipment', () async {
    await _createPendingOrder('DEMO-CANCEL-PACKED');
    await OrderStore.completeDemoPayment('DEMO-CANCEL-PACKED');
    expect(OrderStore.stockFor('hoodie-1'), 8);

    final cancelled = await OrderStore.cancelOrder('DEMO-CANCEL-PACKED');
    expect(cancelled['status'], 'Dibatalkan (Simulasi)');
    expect(cancelled['paymentStatus'], 'Refund (Simulasi)');
    expect(
      cancelled['cancellationNote'],
      contains('Pengembalian dana belum dapat diproses melalui aplikasi'),
    );
    expect(OrderStore.stockFor('hoodie-1'), 10);
    await expectLater(
      OrderStore.cancelOrder('DEMO-CANCEL-PACKED'),
      throwsStateError,
    );
  });

  test('COD cancellation before shipment does not claim a refund', () async {
    await _createPendingOrder(
      'DEMO-CANCEL-COD',
      paymentMethod: 'COD (Bayar di Tempat)',
    );
    await OrderStore.completeDemoPayment('DEMO-CANCEL-COD');

    final cancelled = await OrderStore.cancelOrder('DEMO-CANCEL-COD');

    expect(cancelled['paymentStatus'], 'Dibatalkan');
    expect(cancelled['cancellationNote'], contains('COD belum dibayarkan'));
    expect(OrderStore.stockFor('hoodie-1'), 10);
  });

  test('Rejects an order above available stock', () async {
    await expectLater(
      _createPendingOrder('DEMO-ORDER-3', quantity: 11),
      throwsA(isA<InsufficientStockException>()),
    );
    expect(OrderStore.orderFor('DEMO-ORDER-3'), isNull);
    expect(OrderStore.stockFor('hoodie-1'), 10);
  });

  test('Keeps different variants in separate cart order lines', () async {
    await OrderStore.createPendingOrder(
      orderId: 'VARIANT-ORDER',
      subtotalAmount: 249000 * 3,
      shippingFee: 10000,
      discountAmount: 0,
      voucherCode: 'Tanpa Voucher',
      paymentMethod: 'GoPay / QRIS',
      recipientName: 'Nama Pembeli',
      recipientPhone: '+62 812 3456 7890',
      recipientEmail: 'buyer@example.test',
      shippingAddress: 'Jalan Contoh No. 8, Jakarta',
      items: const [
        {
          'productId': 'hoodie-1',
          'name': 'Hoodie Premium',
          'price': 249000,
          'quantity': 1,
          'size': 'M',
          'color': 'Hitam',
        },
        {
          'productId': 'hoodie-1',
          'name': 'Hoodie Premium',
          'price': 249000,
          'quantity': 2,
          'size': 'L',
          'color': 'Navy',
        },
      ],
    );

    final orderItems = OrderStore.orderFor('VARIANT-ORDER')!['items'] as List;
    expect(orderItems, hasLength(2));
    expect(orderItems[0]['size'], 'M');
    expect(orderItems[0]['color'], 'Hitam');
    expect(orderItems[1]['size'], 'L');
    expect(orderItems[1]['color'], 'Navy');
  });

  test(
    'Reviews require a completed purchase and can only be submitted once',
    () async {
      await _createPendingOrder('REVIEW-ORDER', quantity: 1);
      await expectLater(
        OrderStore.submitReview(
          orderId: 'REVIEW-ORDER',
          productId: 'hoodie-1',
          rating: 5,
          comment: 'Kualitasnya bagus.',
        ),
        throwsStateError,
      );

      await OrderStore.completeDemoPayment('REVIEW-ORDER');
      await OrderStore.advanceFulfillment('REVIEW-ORDER');
      await OrderStore.advanceFulfillment('REVIEW-ORDER');
      final review = await OrderStore.submitReview(
        orderId: 'REVIEW-ORDER',
        productId: 'hoodie-1',
        rating: 5,
        comment: 'Kualitasnya bagus dan ukurannya pas.',
      );

      expect(review['verifiedPurchase'], isTrue);
      expect(review['reviewerName'], 'Nama P.');
      expect(OrderStore.reviewsForProduct('hoodie-1'), hasLength(1));
      expect(OrderStore.orderFor('REVIEW-ORDER')!['reviewedProductIds'], [
        'hoodie-1',
      ]);
      await expectLater(
        OrderStore.submitReview(
          orderId: 'REVIEW-ORDER',
          productId: 'hoodie-1',
          rating: 4,
          comment: 'Ulasan kedua.',
        ),
        throwsStateError,
      );

      await OrderStore.loadPersistedOrders(forceReload: true);
      expect(OrderStore.reviewsForProduct('hoodie-1'), hasLength(1));
      expect(OrderStore.orderFor('REVIEW-ORDER')!['reviewedProductIds'], [
        'hoodie-1',
      ]);
    },
  );

  test(
    'Combines stock checks across separate variants of one product',
    () async {
      await expectLater(
        OrderStore.createPendingOrder(
          orderId: 'VARIANT-STOCK-OVERFLOW',
          subtotalAmount: 249000 * 11,
          shippingFee: 10000,
          discountAmount: 0,
          voucherCode: 'Tanpa Voucher',
          paymentMethod: 'GoPay / QRIS',
          recipientName: 'Nama Pembeli',
          recipientPhone: '+62 812 3456 7890',
          recipientEmail: 'buyer@example.test',
          shippingAddress: 'Jalan Contoh No. 8, Jakarta',
          items: const [
            {
              'productId': 'hoodie-1',
              'name': 'Hoodie Premium ukuran M',
              'price': 249000,
              'quantity': 6,
              'size': 'M',
            },
            {
              'productId': 'hoodie-1',
              'name': 'Hoodie Premium ukuran L',
              'price': 249000,
              'quantity': 5,
              'size': 'L',
            },
          ],
        ),
        throwsA(isA<InsufficientStockException>()),
      );
      expect(OrderStore.orderFor('VARIANT-STOCK-OVERFLOW'), isNull);
    },
  );

  test('Persists selected delivery coordinates with the order', () async {
    await _createPendingOrder(
      'MAP-ORDER',
      recipientLatitude: -6.2,
      recipientLongitude: 106.8,
    );
    expect(OrderStore.orderFor('MAP-ORDER')!['recipientLatitude'], -6.2);
    expect(OrderStore.orderFor('MAP-ORDER')!['recipientLongitude'], 106.8);

    await OrderStore.loadPersistedOrders(forceReload: true);

    expect(OrderStore.orderFor('MAP-ORDER')!['recipientLatitude'], -6.2);
    expect(OrderStore.orderFor('MAP-ORDER')!['recipientLongitude'], 106.8);
  });

  test(
    'Keeps orders isolated by account while inventory stays shared',
    () async {
      await OrderStore.loadPersistedOrders(
        accountScope: 'buyer@example.test',
        initialStock: {'hoodie-1': 10},
        forceReload: true,
      );
      await _createPendingOrder('BUYER-ORDER');
      await OrderStore.completeDemoPayment('BUYER-ORDER');

      await OrderStore.loadPersistedOrders(
        accountScope: 'another@example.test',
        forceReload: true,
      );
      expect(OrderStore.orders, isEmpty);
      expect(OrderStore.orderFor('BUYER-ORDER'), isNull);
      expect(OrderStore.stockFor('hoodie-1'), 8);

      await OrderStore.loadPersistedOrders(
        accountScope: 'buyer@example.test',
        forceReload: true,
      );
      expect(OrderStore.orderFor('BUYER-ORDER'), isNotNull);
      expect(OrderStore.stockFor('hoodie-1'), 8);
    },
  );

  test('Allows local return and refund simulation within seven days', () async {
    await _createPendingOrder('RETURN-ORDER');
    await OrderStore.completeDemoPayment('RETURN-ORDER');
    await OrderStore.advanceFulfillment('RETURN-ORDER');
    await OrderStore.advanceFulfillment('RETURN-ORDER');

    var order = OrderStore.orderFor('RETURN-ORDER')!;
    expect(OrderStore.canRequestReturn(order), isTrue);
    order = await OrderStore.requestReturn(
      'RETURN-ORDER',
      reason: 'Produk diterima dalam keadaan rusak.',
    );
    expect(
      (order['returnRequest'] as Map)['status'],
      'Menunggu Peninjauan (Simulasi)',
    );

    order = await OrderStore.resolveReturnRequest(
      'RETURN-ORDER',
      approved: true,
    );
    order = await OrderStore.markReturnItemReceived('RETURN-ORDER');
    order = await OrderStore.completeReturnRefund('RETURN-ORDER');
    expect(
      (order['returnRequest'] as Map)['status'],
      'Refund Selesai (Simulasi)',
    );
    expect(OrderStore.stockFor('hoodie-1'), 8);

    final expiredOrder = Map<String, dynamic>.from(order);
    final history = (expiredOrder['statusHistory'] as List)
        .map((event) => Map<String, dynamic>.from(event as Map))
        .toList();
    final completionIndex = history.lastIndexWhere(
      (event) => (event['status'] as String).contains('Selesai'),
    );
    history[completionIndex]['timestamp'] = DateTime.now()
        .subtract(const Duration(days: 8))
        .toIso8601String();
    expiredOrder['statusHistory'] = history;
    expiredOrder.remove('returnRequest');
    expect(OrderStore.canRequestReturn(expiredOrder), isFalse);
  });

  test('Does not allow returns before order completion', () async {
    await _createPendingOrder('PENDING-RETURN');
    expect(
      OrderStore.canRequestReturn(OrderStore.orderFor('PENDING-RETURN')!),
      isFalse,
    );
    await expectLater(
      OrderStore.requestReturn(
        'PENDING-RETURN',
        reason: 'Barang rusak saat diterima.',
      ),
      throwsStateError,
    );
  });
}

Future<void> _createPendingOrder(
  String orderId, {
  int quantity = 2,
  String paymentMethod = 'GoPay / QRIS',
  double? recipientLatitude,
  double? recipientLongitude,
}) {
  return OrderStore.createPendingOrder(
    orderId: orderId,
    subtotalAmount: 249000 * quantity,
    shippingFee: 10000,
    discountAmount: 0,
    voucherCode: 'Tanpa Voucher',
    paymentMethod: paymentMethod,
    recipientName: 'Nama Pembeli',
    recipientPhone: '+62 812 3456 7890',
    recipientEmail: 'buyer@example.test',
    shippingAddress: 'Jalan Contoh No. 8, Jakarta',
    recipientLatitude: recipientLatitude,
    recipientLongitude: recipientLongitude,
    items: [
      {
        'productId': 'hoodie-1',
        'name': 'Hoodie Premium',
        'price': 249000,
        'quantity': quantity,
        'image': 'assets/images/pk_001.jpeg',
        'size': 'M',
      },
    ],
  );
}
