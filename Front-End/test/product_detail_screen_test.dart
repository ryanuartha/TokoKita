import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tokokita/data/order_store.dart';
import 'package:tokokita/data/product_data.dart';
import 'package:tokokita/models/product.dart';
import 'package:tokokita/screens/product_detail_screen.dart';
import 'package:tokokita/theme/app_colors.dart';
import 'package:tokokita/theme/app_radii.dart';
import 'package:tokokita/widgets/app_back_button.dart';
import 'package:tokokita/widgets/product_card_grid.dart';

ImageProvider<Object> _baseImageProvider(ImageProvider<Object> provider) =>
    provider is ResizeImage ? provider.imageProvider : provider;

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await OrderStore.loadPersistedOrders(forceReload: true);
  });

  testWidgets('New catalog cards show their synchronized product photo', (
    tester,
  ) async {
    final product = products.firstWhere((product) => product.id == 'EL-007');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 180,
              child: ProductCardGrid(product: product, onTap: () {}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final productImage = tester.widget<Image>(find.byType(Image).first);
    final imageProvider = _baseImageProvider(productImage.image);
    expect(imageProvider, isA<AssetImage>());
    expect((imageProvider as AssetImage).assetName, 'assets/images/el_007.jpg');
    expect(find.text('FOTO MENYUSUL'), findsNothing);
    expect(find.text('Belum ada ulasan'), findsOneWidget);
    expect(find.text('Belum terjual'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('New clothing details show product photo and variants', (
    tester,
  ) async {
    final product = products.firstWhere((product) => product.id == 'PK-007');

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

    final productImage = tester
        .widgetList<Image>(find.byType(Image))
        .firstWhere(
          (image) =>
              _baseImageProvider(image.image) is AssetImage &&
              (_baseImageProvider(image.image) as AssetImage).assetName ==
                  product.imageAsset,
        );
    expect(
      (_baseImageProvider(productImage.image) as AssetImage).assetName,
      product.imageAsset,
    );
    expect(find.text('FOTO MENYUSUL'), findsNothing);
    expect(find.text('Belum ada ulasan'), findsOneWidget);
    expect(find.text('Belum terjual'), findsOneWidget);
    expect(find.text('Pilih Ukuran'), findsOneWidget);
    expect(find.text('Pilih Warna'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Product detail updates available stock when a SKU is selected', (
    tester,
  ) async {
    final baseProduct = products.first;
    final product = Product(
      id: baseProduct.id,
      name: baseProduct.name,
      category: baseProduct.category,
      imageAsset: baseProduct.imageAsset,
      description: baseProduct.description,
      detailDescription: baseProduct.detailDescription,
      price: baseProduct.price,
      availableSizes: const ['S', 'M'],
      availableColors: const ['Hitam'],
      variantStocks: {
        Product.variantStockKey('S', 'Hitam'): 2,
        Product.variantStockKey('M', 'Hitam'): 0,
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ProductDetailScreen(
          product: product,
          isFavorite: false,
          onFavoriteToggle: () {},
          onAddToCart: (_) => true,
          availableStock: 2,
          isGuest: true,
          onBuyNowAuthGate: () {},
          userName: 'Pengguna',
          userEmail: 'pengguna@tokokita.id',
          shippingAddress: 'Jl. Contoh No. 1, Jakarta',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Stok varian: 0 unit'), findsOneWidget);
    await tester.ensureVisible(find.text('S').first);
    await tester.tap(find.text('S').first);
    await tester.pumpAndSettle();
    expect(find.text('Stok varian: 2 unit'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    await tester.ensureVisible(find.text('M').first);
    await tester.tap(find.text('M').first);
    await tester.pumpAndSettle();
    expect(find.text('Stok varian: 0 unit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Product detail identifies TokoKita as the sole seller', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ProductDetailScreen(
          product: products.first,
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

    expect(
      find.text('Produk milik dan dijual langsung oleh TokoKita'),
      findsOneWidget,
    );
    final sellerPanel = find.byKey(const ValueKey('product-seller-panel'));
    final sellerLogo = tester.widget<Image>(
      find.descendant(of: sellerPanel, matching: find.byType(Image)),
    );
    expect(sellerLogo.image, isA<AssetImage>());
    expect(
      (sellerLogo.image as AssetImage).assetName,
      'assets/images/logo.png',
    );
    expect(sellerLogo.color, AppColors.primary);
    expect(sellerLogo.colorBlendMode, BlendMode.srcIn);
    final logoCircle = tester.widget<Container>(
      find.byKey(const ValueKey('product-seller-logo-circle')),
    );
    expect(logoCircle.alignment, Alignment.center);
    expect(find.text('+ Ikuti'), findsNothing);
    expect(find.text('TokoKita Official Mall'), findsNothing);
    expect(find.text('Pilih Ukuran'), findsNothing);
    expect(find.text('Pilih Warna'), findsNothing);
  });

  testWidgets('Verified customer reviews appear on product details', (
    tester,
  ) async {
    final product = products.first;
    await OrderStore.createPendingOrder(
      orderId: 'DETAIL-REVIEW-ORDER',
      subtotalAmount: product.price,
      shippingFee: 10000,
      discountAmount: 0,
      voucherCode: 'Tanpa Voucher',
      paymentMethod: 'GoPay / QRIS',
      recipientName: 'Pembeli Contoh',
      recipientPhone: '08123456789',
      recipientEmail: 'buyer@example.test',
      shippingAddress: 'Jl. Contoh No. 1',
      items: [
        {
          'productId': product.id,
          'name': product.name,
          'price': product.price,
          'quantity': 1,
          'image': product.imageAsset,
        },
      ],
    );
    await OrderStore.completeDemoPayment('DETAIL-REVIEW-ORDER');
    await OrderStore.advanceFulfillment('DETAIL-REVIEW-ORDER');
    await OrderStore.advanceFulfillment('DETAIL-REVIEW-ORDER');
    await OrderStore.submitReview(
      orderId: 'DETAIL-REVIEW-ORDER',
      productId: product.id,
      rating: 5,
      comment: 'Produk sesuai deskripsi dan berkualitas.',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ProductDetailScreen(
          product: product,
          isFavorite: false,
          onFavoriteToggle: () {},
          onAddToCart: (_) => true,
          userName: 'Pembeli',
          userEmail: 'buyer@example.test',
          shippingAddress: 'Jl. Contoh No. 1',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Produk sesuai deskripsi dan berkualitas.'),
      findsOneWidget,
    );
    expect(find.text('Pembelian terverifikasi'), findsOneWidget);
    expect(find.text('Pembeli C.'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 180,
              child: ProductCardGrid(product: product, onTap: () {}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('(329 ulasan)'), findsOneWidget);
  });

  testWidgets(
    'Product detail supports narrow screens and accessible variants',
    (tester) async {
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final baseProduct = products.first;
      final productWithVariants = Product(
        id: baseProduct.id,
        name: baseProduct.name,
        category: baseProduct.category,
        imageAsset: baseProduct.imageAsset,
        description: baseProduct.description,
        detailDescription: baseProduct.detailDescription,
        price: baseProduct.price,
        originalPrice: baseProduct.originalPrice,
        rating: baseProduct.rating,
        reviewCount: baseProduct.reviewCount,
        soldCount: baseProduct.soldCount,
        badge: baseProduct.badge,
        availableSizes: const ['S', 'XL'],
        availableColors: const ['Navy'],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ProductDetailScreen(
            product: productWithVariants,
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

      expect(
        tester.getSize(find.byKey(const ValueKey('product-price-panel'))).width,
        320,
      );
      final pricePanelRect = tester.getRect(
        find.byKey(const ValueKey('product-price-panel')),
      );
      final sellerPanelRect = tester.getRect(
        find.byKey(const ValueKey('product-seller-panel')),
      );
      final fulfillmentPanelRect = tester.getRect(
        find.byKey(const ValueKey('product-fulfillment-panel')),
      );
      expect(sellerPanelRect.top, closeTo(pricePanelRect.bottom + 8, 1));
      expect(sellerPanelRect.bottom, closeTo(fulfillmentPanelRect.top - 8, 1));
      expect(
        tester
            .getSize(find.byKey(const ValueKey('product-quantity-panel')))
            .width,
        320,
      );
      expect(
        (tester.getCenter(find.text('Jumlah Pembelian')).dy -
                tester
                    .getCenter(
                      find.byKey(const ValueKey('product-quantity-stepper')),
                    )
                    .dy)
            .abs(),
        lessThan(1),
      );
      final stepperSurface = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('product-quantity-stepper-surface')),
      );
      expect((stepperSurface.decoration as BoxDecoration).border, isNull);
      final stepperRect = tester.getRect(
        find.byKey(const ValueKey('product-quantity-stepper')),
      );
      final stepperSurfaceRect = tester.getRect(
        find.byKey(const ValueKey('product-quantity-stepper-surface')),
      );
      final quantityPanelRect = tester.getRect(
        find.byKey(const ValueKey('product-quantity-panel')),
      );
      expect(stepperRect.right, closeTo(quantityPanelRect.right - 16, 1));
      expect(stepperRect.width, closeTo(120, 1));
      expect(stepperRect.height, 48);
      expect(stepperSurfaceRect.height, 36);
      expect(
        tester.getSize(find.byTooltip('Tambah jumlah')),
        const Size(48, 48),
      );
      await tester.ensureVisible(find.text('Pilih Ukuran'));
      final smallSizeChip = find.ancestor(
        of: find.text('S'),
        matching: find.byType(AnimatedContainer),
      );
      final largeSizeChip = find.ancestor(
        of: find.text('XL'),
        matching: find.byType(AnimatedContainer),
      );
      final smallSizeRect = tester.getRect(smallSizeChip.first);
      final largeSizeRect = tester.getRect(largeSizeChip.first);
      expect(smallSizeRect.width, lessThan(100));
      expect(largeSizeRect.width, lessThan(100));
      expect(largeSizeRect.top, closeTo(smallSizeRect.top, 1));
      expect(largeSizeRect.left, greaterThan(smallSizeRect.right));
      final colorChip = find.ancestor(
        of: find.text('Navy'),
        matching: find.byType(AnimatedContainer),
      );
      expect(tester.getRect(colorChip.first).width, lessThan(100));
      await tester.tap(find.text('XL').first);
      await tester.pumpAndSettle();
      expect(find.text('Dipilih: XL'), findsOneWidget);
      expect(find.byTooltip('Kurangi jumlah'), findsOneWidget);
      expect(find.byTooltip('Tambah jumlah'), findsOneWidget);
      expect(find.byTooltip('Simpan ke Favorit'), findsOneWidget);
      expect(find.byType(Divider), findsOneWidget);
      expect(find.text('Budi Santoso'), findsNothing);
      expect(
        find.text('Ulasan pelanggan belum tersedia untuk produk ini.'),
        findsOneWidget,
      );
      final productTitle = tester.widget<Text>(
        find.text(products.first.name).first,
      );
      expect(productTitle.style?.fontSize, 12);
      expect(productTitle.style?.fontWeight, FontWeight.w600);

      final productPrice = tester.widget<Text>(
        find.text(products.first.formattedPrice).first,
      );
      expect(productPrice.style?.fontSize, 16);
      expect(productPrice.style?.fontWeight, FontWeight.w700);

      final buyNowLabel = tester.widget<Text>(find.text('Beli Sekarang'));
      expect(buyNowLabel.style?.fontSize, 12);
      expect(buyNowLabel.style?.fontWeight, FontWeight.w600);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Product detail adapts to landscape and wide layouts', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in [const Size(800, 360), const Size(1280, 900)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: ProductDetailScreen(
            product: products.first,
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

      final pricePanelRect = tester.getRect(
        find.byKey(const ValueKey('product-price-panel')),
      );
      if (size.width > 960) {
        expect(pricePanelRect.width, 960);
        expect(pricePanelRect.left, (size.width - 960) / 2);
      } else {
        expect(pricePanelRect.width, size.width);
      }

      final buyButtonRect = tester.getRect(find.text('Beli Sekarang'));
      expect(buyButtonRect.left, greaterThanOrEqualTo(0));
      expect(buyButtonRect.right, lessThanOrEqualTo(size.width));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
    'Product actions stay pinned when the keyboard inset is present',
    (tester) async {
      tester.view.physicalSize = const Size(768, 1706);
      tester.view.devicePixelRatio = 3;
      tester.view.viewInsets = const FakeViewPadding(bottom: 250);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);

      await tester.pumpWidget(
        MaterialApp(
          home: ProductDetailScreen(
            product: products.first,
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

      final actionBar = tester.getRect(
        find.byKey(const ValueKey('product-detail-action-bar')),
      );
      expect(actionBar.bottom, closeTo(1706 / 3, 1));
      expect(actionBar.height, lessThan(120));
      expect(find.byKey(const ValueKey('product-price-panel')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Product detail renders in light and dark themes', (
    tester,
  ) async {
    addTearDown(() => AppColors.setDarkMode(false));

    for (final brightness in [Brightness.light, Brightness.dark]) {
      AppColors.setDarkMode(brightness == Brightness.dark);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: ProductDetailScreen(
            key: ValueKey(brightness),
            product: products.first,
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

      expect(find.text('Rincian Produk'), findsOneWidget);
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(appBar.centerTitle, isTrue);
      expect(appBar.toolbarHeight, AppBackButton.toolbarHeight);
      expect(
        tester.getRect(find.text('Rincian Produk')).center.dy,
        closeTo(tester.getRect(find.byTooltip('Kembali')).center.dy, 1),
      );
      expect(find.text('Stok varian: 10 unit'), findsOneWidget);
      if (products.first.badge != null) {
        expect(find.text(products.first.badge!), findsNothing);
      }
      expect(
        tester
            .widget<Text>(
              find.text('Hemat ${products.first.discountPercentage}%'),
            )
            .style!
            .color,
        Colors.white,
      );
      expect(
        find.text('Ulasan pelanggan belum tersedia untuk produk ini.'),
        findsOneWidget,
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.star_rounded)).color,
        AppColors.ratingStar,
      );
      final shippingIconBackground = tester.widget<Container>(
        find
            .ancestor(
              of: find.byIcon(Icons.local_shipping_outlined),
              matching: find.byType(Container),
            )
            .first,
      );
      final protectionIconBackground = tester.widget<Container>(
        find
            .ancestor(
              of: find.byIcon(Icons.shield_outlined),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(
        (shippingIconBackground.decoration! as BoxDecoration).color,
        AppColors.stockAvailableBg,
      );
      expect(
        (protectionIconBackground.decoration! as BoxDecoration).color,
        AppColors.stockAvailableBg,
      );
      final ratingStar = find.byIcon(Icons.star_rounded);
      final ratingValue = find.text('${products.first.rating}');
      final ratingPair = find.ancestor(
        of: ratingStar,
        matching: find.byWidgetPredicate(
          (widget) => widget is Row && widget.mainAxisSize == MainAxisSize.min,
        ),
      );
      expect(
        find.descendant(of: ratingPair, matching: ratingValue),
        findsOneWidget,
      );
      expect(
        tester.getCenter(ratingStar).dy,
        closeTo(tester.getCenter(ratingValue).dy - 0.1, 0.25),
      );
      Color favoriteIconColor(String tooltip) {
        final appBar = tester.widget<AppBar>(find.byType(AppBar));
        final button = appBar.actions!.whereType<IconButton>().singleWhere(
          (button) => button.tooltip == tooltip,
        );
        return ((button.icon as AnimatedSwitcher).child! as Icon).color!;
      }

      expect(
        favoriteIconColor('Simpan ke Favorit'),
        AppColors.appBarForeground,
      );
      await tester.tap(find.byTooltip('Simpan ke Favorit'));
      await tester.pumpAndSettle();
      expect(favoriteIconColor('Hapus dari Favorit'), AppColors.accent);
    }
  });

  testWidgets('Guest buy now saves its variant before opening auth', (
    tester,
  ) async {
    var addedQuantity = 0;
    var addedSize = '';
    var addedColor = '';
    var authGateOpened = false;
    final product = products.firstWhere((product) => product.id == 'PK-010');

    await tester.pumpWidget(
      MaterialApp(
        home: ProductDetailScreen(
          product: product,
          isFavorite: false,
          onFavoriteToggle: () {},
          onAddToCart: (_) => fail('Variant-aware add-to-cart should be used'),
          onAddVariantToCart: (quantity, size, color) {
            addedQuantity += quantity;
            addedSize = size;
            addedColor = color;
            return true;
          },
          isGuest: true,
          onBuyNowAuthGate: () => authGateOpened = true,
          userName: 'Pengguna',
          userEmail: 'pengguna@tokokita.id',
          shippingAddress: 'Jl. Contoh No. 1, Jakarta',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Beli Sekarang'));
    await tester.pump();
    expect(addedQuantity, 1);
    expect(addedSize, 'M');
    expect(addedColor, 'Hitam');

    expect(authGateOpened, isTrue);
  });

  testWidgets('Rejected cart additions do not show success feedback', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ProductDetailScreen(
          product: products.first,
          isFavorite: false,
          onFavoriteToggle: () {},
          onAddToCart: (_) => false,
          userName: 'Pengguna',
          userEmail: 'pengguna@tokokita.id',
          shippingAddress: 'Jl. Contoh No. 1, Jakarta',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('+ Keranjang'));
    await tester.pumpAndSettle();

    expect(find.text('+ Keranjang'), findsOneWidget);
    expect(find.text('Ditambahkan'), findsNothing);
    expect(find.textContaining('ditambahkan ke keranjang'), findsNothing);
  });

  testWidgets(
    'Checkout uses selected address without adding the item to cart',
    (tester) async {
      const shippingAddress = 'Jl. Pilihan No. 9, Bandung';
      var addedQuantity = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: ProductDetailScreen(
            product: products.first,
            isFavorite: false,
            onFavoriteToggle: () {},
            onAddToCart: (quantity) {
              addedQuantity += quantity;
              return true;
            },
            userName: 'Pengguna',
            userEmail: 'pengguna@tokokita.id',
            recipientPhone: '+62 812 3456 7890',
            shippingAddress: shippingAddress,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Beli Sekarang'));
      await tester.pumpAndSettle();

      expect(find.text(shippingAddress), findsOneWidget);
      expect(addedQuantity, 0);

      final continueButton = find.ancestor(
        of: find.text('Lanjutkan Pembayaran'),
        matching: find.byType(ElevatedButton),
      );
      expect(tester.getSize(continueButton).height, 48);
      expect(
        (tester.widget<ElevatedButton>(continueButton).style!.shape!.resolve({})
                as RoundedRectangleBorder)
            .borderRadius,
        BorderRadius.circular(AppRadii.control),
      );
      expect(
        tester.widget<Text>(find.text('Lanjutkan Pembayaran')).style?.fontSize,
        12,
      );

      await tester.ensureVisible(find.text('Lanjutkan Pembayaran'));
      await tester.tap(find.text('Lanjutkan Pembayaran'));
      await tester.pump();
      expect(addedQuantity, 0);
    },
  );
}
