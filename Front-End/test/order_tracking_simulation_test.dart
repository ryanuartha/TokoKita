import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tokokita/data/order_store.dart';
import 'package:tokokita/screens/order_tracking_screen.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await OrderStore.loadPersistedOrders(
      initialStock: {'tracking-demo-product': 3},
      forceReload: true,
    );
  });

  testWidgets('Tracking actions advance a clearly labeled local demo order', (
    tester,
  ) async {
    const orderId = 'DEMO-TRACKING-1';
    await OrderStore.createPendingOrder(
      orderId: orderId,
      subtotalAmount: 100000,
      shippingFee: 10000,
      discountAmount: 0,
      voucherCode: 'Tanpa Voucher',
      paymentMethod: 'GoPay / QRIS',
      recipientName: 'Pembeli Demo',
      recipientPhone: '08123456789',
      recipientEmail: 'demo@example.test',
      shippingAddress: 'Jl. Simulasi No. 1',
      items: const [
        {
          'productId': 'tracking-demo-product',
          'initialStock': 3,
          'name': 'Produk Demo',
          'price': 100000,
          'quantity': 1,
          'image': 'assets/images/el_001.jpg',
        },
      ],
    );
    await OrderStore.completeDemoPayment(orderId);

    await tester.pumpWidget(
      MaterialApp(
        home: OrderTrackingScreen(
          orderId: orderId,
          productName: 'Produk Demo',
          totalPrice: 'Rp 110.000',
          status: 'Sedang Dikemas (Simulasi)',
          imageAsset: 'assets/images/el_001.jpg',
          date: 'Hari ini',
          orderData: OrderStore.orderFor(orderId),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining(
        'Mode simulasi: status pengiriman bisa diubah manual.',
      ),
      findsOneWidget,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -240));
    await tester.pumpAndSettle();
    final shippedAction = find.text('Simulasikan pesanan dikirim');
    await tester.tap(shippedAction);
    await tester.pumpAndSettle();

    expect(
      find.text('Nomor resi simulasi: DEMO-$orderId • Kurir Demo'),
      findsOneWidget,
    );
    final receivedAction = find.text('Simulasikan pesanan diterima');
    await tester.drag(find.byType(ListView), const Offset(0, -240));
    await tester.pumpAndSettle();
    await tester.tap(receivedAction);
    await tester.pumpAndSettle();
    expect(OrderStore.orderFor(orderId)!['status'], 'Selesai (Simulasi)');

    await tester.ensureVisible(
      find.byKey(const ValueKey('tracking-customer-reviews-card')),
    );
    await tester.tap(find.text('Beri ulasan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Beri 5 bintang'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Ulasan (opsional)'),
      'Produk sesuai deskripsi dan diterima dengan baik.',
    );
    await tester.tap(find.text('Kirim ulasan'));
    await tester.pumpAndSettle();

    expect(OrderStore.orderFor(orderId)!['reviewedProductIds'], [
      'tracking-demo-product',
    ]);
    expect(OrderStore.reviewsForProduct('tracking-demo-product'), hasLength(1));
    await tester.ensureVisible(
      find.byKey(const ValueKey('tracking-customer-reviews-card')),
    );
    expect(find.text('Sudah diulas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Return submission validates the reason and keeps the card sized', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const orderId = 'DEMO-RETURN-1';
    await OrderStore.createPendingOrder(
      orderId: orderId,
      subtotalAmount: 100000,
      shippingFee: 10000,
      discountAmount: 0,
      voucherCode: 'Tanpa Voucher',
      paymentMethod: 'GoPay / QRIS',
      recipientName: 'Pembeli Demo',
      recipientPhone: '08123456789',
      recipientEmail: 'demo@example.test',
      shippingAddress: 'Jl. Simulasi No. 1',
      items: const [
        {
          'productId': 'tracking-demo-product',
          'initialStock': 3,
          'name': 'Produk Demo',
          'price': 100000,
          'quantity': 1,
          'image': 'assets/images/el_001.jpg',
        },
      ],
    );
    await OrderStore.completeDemoPayment(orderId);
    await OrderStore.advanceFulfillment(orderId);
    await OrderStore.advanceFulfillment(orderId);

    await tester.pumpWidget(
      MaterialApp(
        home: OrderTrackingScreen(
          orderId: orderId,
          productName: 'Produk Demo',
          totalPrice: 'Rp 110.000',
          status: 'Selesai (Simulasi)',
          imageAsset: 'assets/images/el_001.jpg',
          date: 'Hari ini',
          orderData: OrderStore.orderFor(orderId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('tracking-return-card')),
    );
    await tester.tap(find.text('Ajukan retur'));
    await tester.pumpAndSettle();

    final reasonField = find.byKey(const ValueKey('return-reason-field'));
    await tester.enterText(reasonField, 'Alasan');
    await tester.tap(find.text('Kirim pengajuan'));
    await tester.pumpAndSettle();
    expect(
      find.text('Jelaskan alasan pengajuan minimal 10 karakter.'),
      findsOneWidget,
    );
    expect(reasonField, findsOneWidget);

    const longReason =
        'Barang diterima rusak dan terdapat goresan pada beberapa bagian. '
        'Kemasan juga robek sehingga produk tidak dapat digunakan sebagaimana mestinya.';
    await tester.enterText(reasonField, longReason);
    await tester.tap(find.text('Kirim pengajuan'));
    await tester.pumpAndSettle();

    final savedOrder = OrderStore.orderFor(orderId)!;
    expect(
      (savedOrder['returnRequest'] as Map)['status'],
      'Menunggu Peninjauan (Simulasi)',
    );
    final reasonText = tester.widget<Text>(find.text('Alasan: $longReason'));
    expect(reasonText.maxLines, 2);
    expect(reasonText.overflow, TextOverflow.ellipsis);
    expect(
      tester.getSize(find.byKey(const ValueKey('tracking-return-card'))).width,
      closeTo(368, 1),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('tracking-return-card'))).height,
      lessThan(400),
    );

    final longReasonCardHeight = tester
        .getSize(find.byKey(const ValueKey('tracking-return-card')))
        .height;
    final shortOrder = Map<String, dynamic>.from(savedOrder);
    final shortReturnRequest = Map<String, dynamic>.from(
      savedOrder['returnRequest'] as Map,
    )..['reason'] = 'Produk rusak.';
    shortOrder['returnRequest'] = shortReturnRequest;
    await tester.pumpWidget(
      MaterialApp(
        home: OrderTrackingScreen(
          orderId: orderId,
          productName: 'Produk Demo',
          totalPrice: 'Rp 110.000',
          status: 'Selesai (Simulasi)',
          imageAsset: 'assets/images/el_001.jpg',
          date: 'Hari ini',
          orderData: shortOrder,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('tracking-return-card')),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('tracking-return-card'))).height,
      closeTo(longReasonCardHeight, 1),
    );
    expect(tester.takeException(), isNull);
  });
}
