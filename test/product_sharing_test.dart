import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tokokita/data/product_data.dart';
import 'package:tokokita/screens/product_detail_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  String? copiedText;

  setUp(() {
    copiedText = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('Copies real product details from the share menu', (
    tester,
  ) async {
    final product = products.first;
    await tester.pumpWidget(
      MaterialApp(
        home: ProductDetailScreen(
          product: product,
          isFavorite: false,
          onFavoriteToggle: () {},
          onAddToCart: (_) => true,
          isGuest: true,
          onBuyNowAuthGate: () {},
          userName: 'Pengguna',
          userEmail: 'pengguna@tokokita.id',
          shippingAddress: 'Jl. Contoh No. 1, Jakarta',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Bagikan produk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salin Detail'));
    await tester.pumpAndSettle();

    expect(copiedText, contains(product.name));
    expect(copiedText, contains(product.formattedPrice));
    expect(
      copiedText,
      contains('Produk ini dibagikan dari TokoKita dalam mode demo.'),
    );
    expect(tester.takeException(), isNull);
  });
}
