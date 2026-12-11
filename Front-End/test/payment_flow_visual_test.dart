import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tokokita/data/order_store.dart';
import 'package:tokokita/screens/order_success_screen.dart';
import 'package:tokokita/screens/payment_gateway_screen.dart';
import 'package:tokokita/theme/app_colors.dart';
import 'package:tokokita/theme/app_radii.dart';
import 'package:tokokita/widgets/standard_tap_target.dart';

void main() {
  setUp(() {
    AppColors.setDarkMode(false);
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Payment and completion screens adapt to short and wide views', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in const [
      Size(320, 480),
      Size(400, 800),
      Size(800, 320),
      Size(1280, 900),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        const MaterialApp(
          home: PaymentGatewayScreen(
            totalAmount: 125000,
            paymentMethod: 'GoPay / QRIS',
            userName: 'Pengguna',
            userEmail: 'pengguna@tokokita.id',
            recipientPhone: '+62 812 3456 7890',
            shippingAddress: 'Jl. Contoh No. 1, Jakarta dengan keterangan alamat yang cukup panjang.',
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(tester.takeException(), isNull);
      expect(
        tester
            .getSize(find.byKey(const ValueKey('payment-confirmation-card')))
            .width,
        lessThanOrEqualTo(960),
      );
      if (size.width > 960) {
        expect(
          tester
              .getSize(find.byKey(const ValueKey('payment-total-banner')))
              .width,
          size.width,
        );
      }
      expect(
        tester.getSize(find.byKey(const ValueKey('payment-confirm-cta'))).width,
        closeTo(size.width > 1000 ? 960 : size.width - 40, 1),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: OrderSuccessScreen(
            totalAmount: 125000,
            paymentMethod: 'GoPay / QRIS',
            userName: 'Pengguna',
            userEmail: 'pengguna@tokokita.id',
            orderId: 'DEMO-123',
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byKey(const ValueKey('order-summary-card'))).width,
        lessThanOrEqualTo(960),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('order-success-cta'))).width,
        closeTo(size.width > 1000 ? 912 : size.width - 48, 1),
      );
      if (size == const Size(400, 800)) {
        expect(
          tester
              .getTopLeft(find.byKey(const ValueKey('order-success-content')))
              .dy,
          greaterThan(90),
        );
        expect(
          tester
              .getBottomRight(find.byKey(const ValueKey('order-success-cta')))
              .dy,
          closeTo(776, 1),
        );
      }
    }

    tester.view.physicalSize = const Size(320, 300);
    await tester.pumpWidget(
      const MaterialApp(
        home: OrderSuccessScreen(
          totalAmount: 125000,
          paymentMethod: 'GoPay / QRIS',
          userName: 'Pengguna',
          userEmail: 'pengguna@tokokita.id',
          orderId: 'DEMO-123',
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('order-success-content'))).dy,
      greaterThan(40),
    );
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -300),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Payment address can be changed from the confirmation screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var addressChangeRequested = false;
    await tester.pumpWidget(
      MaterialApp(
        home: PaymentGatewayScreen(
          totalAmount: 125000,
          paymentMethod: 'COD',
          userName: 'Pengguna',
          userEmail: 'pengguna@tokokita.id',
          recipientPhone: '0811111111',
          shippingAddress: 'Jl. Contoh No. 1, Jakarta',
          onAddressChange: () async {
            addressChangeRequested = true;
            return {
              'name': 'Pembeli Baru',
              'phone': '0822222222',
              'address': 'Jl. Alamat Baru No. 2, Bandung',
              'latitude': '-6.9',
              'longitude': '107.6',
            };
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final shippingAddress = find.byKey(
      const ValueKey('payment-shipping-address'),
    );
    expect(tester.widget<TextButton>(shippingAddress).onPressed, isNotNull);
    await tester.ensureVisible(shippingAddress);
    await tester.pumpAndSettle();
    tester.widget<TextButton>(shippingAddress).onPressed!.call();
    await tester.pumpAndSettle();

    expect(addressChangeRequested, isTrue);
    expect(find.text('Dikirim kepada Pembeli Baru'), findsOneWidget);
    expect(find.text('0822222222'), findsOneWidget);
    expect(find.text('Jl. Alamat Baru No. 2, Bandung'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Order completion card and CTA follow shared tokens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final brightness in [Brightness.light, Brightness.dark]) {
      AppColors.setDarkMode(brightness == Brightness.dark);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: const OrderSuccessScreen(
            totalAmount: 125000,
            paymentMethod: 'GoPay / QRIS',
            userName: 'Pengguna',
            userEmail: 'pengguna@tokokita.id',
            orderId: 'DEMO-123',
          ),
        ),
      );
      await tester.pumpAndSettle();

      final summary = tester.widget<Container>(
        find.byKey(const ValueKey('order-summary-card')),
      );
      final summaryDecoration = summary.decoration! as BoxDecoration;
      expect(
        summaryDecoration.borderRadius,
        BorderRadius.circular(AppRadii.card),
      );
      expect(summaryDecoration.border, isNull);
      expect(summaryDecoration.boxShadow, isNull);

      final cta = tester.widget<Ink>(
        find.byKey(const ValueKey('order-success-cta')),
      );
      final ctaDecoration = cta.decoration! as BoxDecoration;
      expect(
        tester.getSize(find.byKey(const ValueKey('order-success-cta'))).height,
        48,
      );
      expect(
        ctaDecoration.borderRadius,
        BorderRadius.circular(AppRadii.control),
      );
      expect(ctaDecoration.boxShadow, isNull);
      expect(
        tester.widget<Text>(find.text('Kembali ke Beranda')).style?.fontSize,
        14,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Backend completion does not show the local demo message', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: OrderSuccessScreen(
          totalAmount: 125000,
          paymentMethod: 'GoPay / QRIS',
          userName: 'Pengguna',
          userEmail: 'pengguna@tokokita.id',
          orderId: 'TK-BACKEND-123',
          isBackendOrder: true,
        ),
      ),
    );

    expect(find.text('Pembayaran berhasil'), findsOneWidget);
    expect(
      find.textContaining('Cek status pengiriman di Riwayat Pesanan.'),
      findsOneWidget,
    );
    expect(find.text('Pesanan demo berhasil dibuat'), findsNothing);
  });

  testWidgets('Payment confirmation card and CTA follow shared tokens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final brightness in [Brightness.light, Brightness.dark]) {
      AppColors.setDarkMode(brightness == Brightness.dark);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: PaymentGatewayScreen(
            key: ValueKey(brightness),
            totalAmount: 125000,
            paymentMethod: 'GoPay / QRIS',
            userName: 'Pengguna',
            userEmail: 'pengguna@tokokita.id',
            recipientPhone: '+62 812 3456 7890',
            shippingAddress: 'Jl. Contoh No. 1, Jakarta',
          ),
        ),
      );
      await tester.pump();

      final appBar = tester.widget<AppBar>(find.byType(AppBar).first);
      expect(appBar.backgroundColor, AppColors.primary);
      expect((appBar.title! as Text).style!.color, AppColors.primaryForeground);
      for (final label in ['QRIS', 'QR SIMULASI']) {
        expect(
          tester.widget<Text>(find.text(label)).style!.color,
          AppColors.primaryText,
        );
      }

      final card = tester.widget<Container>(
        find.byKey(const ValueKey('payment-confirmation-card')),
      );
      final cardDecoration = card.decoration! as BoxDecoration;
      expect(cardDecoration.borderRadius, BorderRadius.circular(AppRadii.card));
      expect(cardDecoration.boxShadow, isNull);

      final cta = tester.widget<Ink>(
        find.byKey(const ValueKey('payment-confirm-cta')),
      );
      final ctaDecoration = cta.decoration! as BoxDecoration;
      expect(ctaDecoration.color, AppColors.primary);
      expect(
        tester
            .getSize(find.byKey(const ValueKey('payment-confirm-cta')))
            .height,
        48,
      );
      expect(
        ctaDecoration.borderRadius,
        BorderRadius.circular(AppRadii.control),
      );
      expect(ctaDecoration.boxShadow, isNull);
      expect(
        tester
            .widget<Text>(find.text('Tandai pembayaran berhasil (demo)'))
            .style
            ?.fontSize,
        14,
      );
      expect(
        tester
            .widget<Text>(find.text('Tandai pembayaran berhasil (demo)'))
            .style
            ?.color,
        AppColors.primaryForeground,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Payment methods have clear, non-chargeable demo instructions', (
    tester,
  ) async {
    for (final method in [
      'GoPay / QRIS',
      'Transfer BCA',
      'Kartu Kredit / Debit',
      'COD (Bayar di Tempat)',
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: PaymentGatewayScreen(
            totalAmount: 125000,
            paymentMethod: method,
            userName: 'Pengguna',
            userEmail: 'pengguna@tokokita.id',
            shippingAddress: 'Jl. Contoh No. 1, Jakarta',
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('Mode simulasi:'), findsOneWidget);
      if (method.contains('Transfer')) {
        expect(find.textContaining('Nomor VA demo:'), findsOneWidget);
        expect(
          find.textContaining('Jangan gunakan untuk transfer'),
          findsOneWidget,
        );
      } else if (method.contains('Kartu')) {
        expect(find.textContaining('Kartu demo.'), findsOneWidget);
        expect(find.textContaining('Tidak ada tagihan'), findsOneWidget);
      } else if (method.contains('COD')) {
        expect(find.text('Konfirmasi pesanan COD (demo)'), findsOneWidget);
      } else {
        expect(find.text('QR SIMULASI'), findsOneWidget);
        expect(find.text('Tandai pembayaran berhasil (demo)'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Expired payment simulation cannot be confirmed', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PaymentGatewayScreen(
          totalAmount: 125000,
          paymentMethod: 'GoPay / QRIS',
          userName: 'Pengguna',
          userEmail: 'pengguna@tokokita.id',
          shippingAddress: 'Jl. Contoh No. 1, Jakarta',
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 301));
    await tester.pump();

    expect(find.text('Waktu pembayaran habis'), findsOneWidget);
    expect(find.textContaining('Waktu konfirmasi berakhir.'), findsOneWidget);

    final confirmTarget = tester.widget<StandardTapTarget>(
      find.ancestor(
        of: find.byKey(const ValueKey('payment-confirm-cta')),
        matching: find.byType(StandardTapTarget),
      ),
    );
    expect(confirmTarget.onTap, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Failed payment can be retried without losing stock', (
    tester,
  ) async {
    await OrderStore.loadPersistedOrders(
      initialStock: {'DEMO-PRODUCT': 10},
      forceReload: true,
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: PaymentGatewayScreen(
          totalAmount: 110000,
          subtotalAmount: 100000,
          shippingFee: 10000,
          paymentMethod: 'GoPay / QRIS',
          userName: 'Pengguna',
          userEmail: 'pengguna@tokokita.id',
          shippingAddress: 'Jl. Contoh No. 1, Jakarta',
          recipientPhone: '+62 812 3456 7890',
          orderItems: [
            {
              'productId': 'DEMO-PRODUCT',
              'initialStock': 10,
              'name': 'Produk Demo',
              'price': 100000,
              'quantity': 1,
              'image': 'assets/images/el_001.jpg',
            },
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final order = OrderStore.orders.firstWhere(
      (item) => item['isLocalOrder'] == true,
    );
    expect(order['status'], 'Menunggu Pembayaran (Simulasi)');

    await tester.tap(find.text('Tandai pembayaran gagal (demo)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      OrderStore.orderFor(order['orderId'] as String)!['status'],
      'Pembayaran Gagal (Simulasi)',
    );
    expect(OrderStore.stockFor('DEMO-PRODUCT'), 10);

    await tester.tap(find.text('Coba pembayaran lagi'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Pesanan demo berhasil dibuat'), findsOneWidget);
    expect(
      OrderStore.orderFor(order['orderId'] as String)!['status'],
      'Sedang Dikemas (Simulasi)',
    );
    expect(OrderStore.stockFor('DEMO-PRODUCT'), 9);
    expect(tester.takeException(), isNull);
  });
}
