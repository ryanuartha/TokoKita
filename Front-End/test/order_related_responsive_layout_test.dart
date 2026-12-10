import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tokokita/data/order_store.dart';
import 'package:tokokita/screens/help_center_screen.dart';
import 'package:tokokita/screens/notification_screen.dart';
import 'package:tokokita/screens/order_history_screen.dart';
import 'package:tokokita/screens/order_tracking_screen.dart';
import 'package:tokokita/screens/payment_methods_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Order history total aligns with the card right edge', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await OrderStore.loadPersistedOrders(forceReload: true);
    OrderStore.orders.add({
      'orderId': 'TK-TOTAL-ALIGNMENT',
      'productName': 'Hoodie Classic Fleece Premium',
      'totalPrice': 'Rp 259.000',
      'status': 'Selesai',
      'image': 'assets/images/el_001.jpg',
      'date': '9 Des 2026',
      'qty': 1,
    });

    await _pumpScreen(tester, const OrderHistoryScreen());

    final totalRow = find.byKey(
      const ValueKey('order-history-total-row-TK-TOTAL-ALIGNMENT'),
    );
    final price = find.descendant(
      of: totalRow,
      matching: find.text('Rp 259.000'),
    );
    expect(
      tester.getRect(price).right,
      closeTo(tester.getRect(totalRow).right, 0.1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tracking status aligns with the product title and card edge', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pumpScreen(
      tester,
      const OrderTrackingScreen(
        orderId: 'TK-TRACKING-STATUS-ALIGNMENT',
        productName: 'Sneakers Daily Comfort Runner ×1',
        totalPrice: 'Rp 509.000',
        status: 'Sedang Dikemas',
        imageAsset: 'assets/images/el_001.jpg',
        date: '9 Des 2026',
      ),
    );

    final summaryCard = find.byKey(
      const ValueKey('tracking-order-summary-card'),
    );
    final productTitle = find.descendant(
      of: summaryCard,
      matching: find.text('Sneakers Daily Comfort Runner ×1'),
    );
    final status = find.byKey(const ValueKey('tracking-order-status'));
    expect(
      tester.getRect(status).top,
      closeTo(tester.getRect(productTitle).top, 0.1),
    );
    expect(
      tester.getRect(status).right,
      closeTo(tester.getRect(summaryCard).right - 16, 0.1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Order-related reading screens adapt to short and wide views', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const notificationOrders = [
      {
        'orderId': 'TK-RESPONSIVE',
        'productName':
            'Produk contoh dengan nama panjang untuk menguji ruang baca',
        'totalPrice': 'Rp 3.499.000',
        'status': 'Sedang Dikirim',
        'image': 'assets/images/el_001.jpg',
        'date': '24 Feb 2025',
        'statusHistory': [
          {'status': 'Pesanan diproses', 'timestamp': '2026-12-07T00:00:00'},
        ],
      },
    ];

    for (final size in const [
      Size(320, 480),
      Size(400, 800),
      Size(800, 320),
      Size(1280, 900),
    ]) {
      tester.view.physicalSize = size;

      await _pumpScreen(tester, const PaymentMethodsScreen());
      expect(tester.takeException(), isNull);
      if (size.width > 960) {
        final card = tester.getRect(
          find.byKey(const ValueKey('payment-method-0')),
        );
        expect(card.width, lessThanOrEqualTo(960));
        expect(card.center.dx, closeTo(size.width / 2, 1));
      }

      await _pumpScreen(
        tester,
        const OrderTrackingScreen(
          orderId: 'TK-RESPONSIVE',
          productName: 'Produk contoh',
          totalPrice: 'Rp 3.499.000',
          status: 'Sedang Dikirim',
          imageAsset: 'assets/images/el_001.jpg',
          date: '24 Feb 2025',
          shippingAddress:
              'Jl. Contoh No. 1, Jakarta dengan keterangan alamat panjang.',
        ),
      );
      expect(tester.takeException(), isNull);
      if (size.width > 960) {
        expect(
          tester
              .getSize(
                find.byKey(const ValueKey('tracking-order-summary-card')),
              )
              .width,
          lessThanOrEqualTo(960),
        );
      }

      SharedPreferences.setMockInitialValues({});
      await _pumpScreen(tester, const OrderHistoryScreen());
      expect(tester.takeException(), isNull);
      if (size.width > 960) {
        expect(
          tester
              .getSize(find.byKey(const ValueKey('order-history-filter-bar')))
              .width,
          lessThanOrEqualTo(960),
        );
      }

      await _pumpScreen(
        tester,
        const NotificationScreen(orders: notificationOrders),
      );
      expect(tester.takeException(), isNull);
      if (size.width > 960) {
        final notification = tester.getRect(
          find.byKey(const ValueKey('notification-card-0')),
        );
        expect(notification.width, lessThanOrEqualTo(960));
        expect(notification.center.dx, closeTo(size.width / 2, 1));
      }

      await _pumpScreen(tester, const HelpCenterScreen());
      expect(tester.takeException(), isNull);
      if (size.width > 960) {
        final contact = tester.getRect(
          find.byKey(const ValueKey('help-contact-card')),
        );
        expect(contact.width, lessThanOrEqualTo(960));
        expect(contact.center.dx, closeTo(size.width / 2, 1));
      }
    }
  });
}

Future<void> _pumpScreen(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
}
