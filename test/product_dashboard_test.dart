import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tokokita/data/local_session_store.dart';
import 'package:tokokita/data/product_data.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tokokita/data/order_store.dart';
import 'package:tokokita/models/cart_line.dart';
import 'package:tokokita/screens/product_dashboard.dart';
import 'package:tokokita/screens/register_screen.dart';
import 'package:tokokita/screens/welcome_screen.dart';
import 'package:tokokita/main.dart' show TokoKitaApp;
import 'package:tokokita/theme/app_theme_controller.dart';
import 'package:tokokita/theme/app_colors.dart';
import 'package:tokokita/theme/app_radii.dart';
import 'package:tokokita/theme/app_spacing.dart';
import 'package:tokokita/theme/app_motion.dart';
import 'package:tokokita/theme/app_theme.dart';
import 'package:tokokita/widgets/product_card_grid.dart';
import 'package:tokokita/widgets/product_image_view.dart';
import 'package:tokokita/widgets/product_rating_summary.dart';
import 'package:tokokita/widgets/standard_tap_target.dart';
import 'package:tokokita/widgets/theme_stable_input.dart';

String _formatRupiahForTest(int value) {
  final valueString = value.toString();
  final formatted = valueString.replaceAllMapped(
    RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
    (match) => '${match[1]}.',
  );
  return 'Rp $formatted';
}

double _contrastRatio(Color foreground, Color background) {
  final foregroundLuminance = foreground.computeLuminance();
  final backgroundLuminance = background.computeLuminance();
  final lighter = foregroundLuminance > backgroundLuminance
      ? foregroundLuminance
      : backgroundLuminance;
  final darker = foregroundLuminance > backgroundLuminance
      ? backgroundLuminance
      : foregroundLuminance;
  return (lighter + 0.05) / (darker + 0.05);
}

Future<void> _ensureProductCardVisible(
  WidgetTester tester,
  String productId,
  String productName,
) async {
  final homeScrollable = find
      .descendant(
        of: find.byType(CustomScrollView).first,
        matching: find.byType(Scrollable),
      )
      .first;
  final card = find.byKey(ValueKey('product-card-$productId'));
  if (card.evaluate().isEmpty) {
    await tester.scrollUntilVisible(card, 240, scrollable: homeScrollable);
  }
  final productNameFinder = find.text(productName).first;
  final screenHeight =
      tester.view.physicalSize.height / tester.view.devicePixelRatio;
  const visibleTop = 72.0;
  final visibleBottom = screenHeight - 80;
  for (var attempt = 0; attempt < 12; attempt++) {
    final rect = tester.getRect(productNameFinder);
    if (rect.top >= visibleTop && rect.bottom <= visibleBottom) break;
    await tester.drag(
      homeScrollable,
      Offset(0, rect.top < visibleTop ? 240 : -240),
    );
    await tester.pumpAndSettle();
  }
  expect(
    tester.getRect(productNameFinder).bottom,
    lessThanOrEqualTo(visibleBottom),
  );
}

ProductCardGrid _firstDisplayedProductCard(WidgetTester tester) =>
    tester.widget<ProductCardGrid>(find.byType(ProductCardGrid).first);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await OrderStore.loadPersistedOrders(forceReload: true);
  });

  test('Catalog contains ten products per category', () {
    expect(products, hasLength(30));
    for (final category in ['Elektronik', 'Pakaian', 'Aksesori']) {
      expect(
        products.where((product) => product.category == category),
        hasLength(10),
      );
    }

    final pendingProducts = products
        .where((product) => product.hasPendingImage)
        .toList();
    expect(pendingProducts, isEmpty);
    expect(
      products.every((product) => File(product.imageAsset).existsSync()),
      isTrue,
    );
  });

  test('Clothing catalog uses the replacement products', () {
    final clothingNames = products
        .where((product) => product.category == 'Pakaian')
        .map((product) => product.name)
        .toSet();

    expect(
      clothingNames,
      containsAll([
        'Celana Jeans Straight Fit',
        'Rok Plisket Casual',
        'Set Piyama Katun Nyaman',
      ]),
    );
    expect(
      clothingNames.intersection({
        'Blus Tunik Rayon Daily',
        'Dress Midi Casual',
        'Set Pakaian Olahraga Quick Dry',
        'Baju Koko Modern Casual',
      }),
      isEmpty,
    );
  });

  testWidgets('Standard tap targets scale and ripple without orange overlays', (
    tester,
  ) async {
    var tapCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Center(
            child: StandardTapTarget(
              key: const ValueKey('standard-tap-target'),
              onTap: () => tapCount++,
              child: Ink(
                width: 120,
                height: 48,
                decoration: const BoxDecoration(color: Colors.white),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );

    final target = find.byKey(const ValueKey('standard-tap-target'));
    final press = await tester.press(target);
    await tester.pump(const Duration(milliseconds: 60));
    final inkWell = tester.widget<InkWell>(
      find.descendant(of: target, matching: find.byType(InkWell)),
    );
    final inkSurface = tester.widget<Ink>(
      find.descendant(of: target, matching: find.byType(Ink)),
    );
    final scale = tester.widget<AnimatedScale>(
      find.descendant(of: target, matching: find.byType(AnimatedScale)),
    );
    expect(inkWell.splashFactory, InkRipple.splashFactory);
    expect(
      inkWell.splashColor,
      Theme.of(tester.element(target)).colorScheme.onSurface
          .withValues(alpha: 0.08),
    );
    expect(scale.scale, lessThan(1));
    expect(scale.scale, greaterThanOrEqualTo(0.98));
    expect(inkSurface.decoration, const BoxDecoration(color: Colors.white));
    expect(inkWell.overlayColor, isNull);
    expect(Theme.of(tester.element(target)).highlightColor, Colors.transparent);
    await press.up();
    await tester.pumpAndSettle();
    expect(tapCount, 1);
    expect(
      tester
          .widget<AnimatedScale>(
            find.descendant(of: target, matching: find.byType(AnimatedScale)),
          )
          .scale,
      1,
    );
  });

  testWidgets('Standard tap targets honor reduced motion', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: Center(
              child: StandardTapTarget(
                key: const ValueKey('reduced-motion-target'),
                onTap: () {},
                child: const SizedBox(width: 120, height: 48),
              ),
            ),
          ),
        ),
      ),
    );

    final target = find.byKey(const ValueKey('reduced-motion-target'));
    final press = await tester.press(target);
    await tester.pump();
    expect(
      tester
          .widget<AnimatedScale>(
            find.descendant(of: target, matching: find.byType(AnimatedScale)),
          )
          .scale,
      1,
    );
    await press.up();
    await tester.pumpAndSettle();
  });

  testWidgets('Theme changes are immediate across screen animations', (
    tester,
  ) async {
    final dispatcher = tester.platformDispatcher;
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    addTearDown(() => AppThemeController.instance.initialize(false));
    AppThemeController.instance.initialize(false);

    dispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
    await tester.pumpWidget(
      const TokoKitaApp(
        isLoggedIn: false,
        savedUserName: 'Pengunjung',
        savedUserEmail: '',
      ),
    );
    expect(
      tester
          .widget<MaterialApp>(find.byType(MaterialApp))
          .themeAnimationDuration,
      Duration.zero,
    );

    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    await tester.pumpWidget(
      const TokoKitaApp(
        isLoggedIn: false,
        savedUserName: 'Pengunjung',
        savedUserEmail: '',
      ),
    );
    expect(
      tester
          .widget<MaterialApp>(find.byType(MaterialApp))
          .themeAnimationDuration,
      Duration.zero,
    );
    dispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
    await tester.pump();
    final searchField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.hintText == 'Cari produk',
    );
    final lightSearchDecorator = find.descendant(
      of: searchField,
      matching: find.byType(InputDecorator),
    );
    final lightSearchDecoratorElement = tester.element(lightSearchDecorator);

    final scaffold = find.byType(Scaffold).first;
    await AppThemeController.instance.setDarkMode(true);
    expect(
      AppMotion.duration(tester.element(scaffold), AppMotion.colorTransition),
      Duration.zero,
    );
    await tester.pump();
    expect(
      tester
          .widget<MaterialApp>(find.byType(MaterialApp))
          .darkTheme!
          .textButtonTheme
          .style
          ?.animationDuration,
      Duration.zero,
    );
    final darkSearchDecorator = find.descendant(
      of: searchField,
      matching: find.byType(InputDecorator),
    );
    expect(searchField, findsOneWidget);
    expect(
      identical(
        lightSearchDecoratorElement,
        tester.element(darkSearchDecorator),
      ),
      isFalse,
    );
    final darkSearchDecoration = tester
        .widget<TextField>(searchField)
        .decoration!;
    expect(
      (darkSearchDecoration.enabledBorder! as OutlineInputBorder)
          .borderSide
          .color,
      AppColors.darkBorder,
    );
    expect(
      AppMotion.duration(
        tester.element(find.byType(Scaffold).first),
        AppMotion.colorTransition,
      ),
      AppMotion.colorTransition,
    );
    await tester.pump();
    expect(
      tester
          .widget<MaterialApp>(find.byType(MaterialApp))
          .darkTheme!
          .textButtonTheme
          .style
          ?.animationDuration,
      isNull,
    );
  });

  testWidgets('Profile surfaces skip framework theme-change animations', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => AppThemeController.instance.initialize(false));
    AppThemeController.instance.initialize(false);

    await tester.pumpWidget(
      const TokoKitaApp(
        isLoggedIn: true,
        savedUserName: 'Pengguna',
        savedUserEmail: 'pengguna@example.com',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profil').last);
    await tester.pumpAndSettle();

    final identityCard = find.byKey(const ValueKey('profile-identity-card'));
    final avatar = find.descendant(
      of: identityCard,
      matching: find.byType(CircleAvatar),
    );
    final profileOption = find.ancestor(
      of: find.text('Alamat Pengiriman'),
      matching: find.byType(ListTile),
    );
    expect(avatar, findsOneWidget);
    expect(profileOption, findsOneWidget);
    final previousAvatar = tester.element(avatar);
    final previousProfileOption = tester.element(profileOption);
    final appBody = find.byKey(const ValueKey('dashboard-body-theme-surface'));

    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      Colors.transparent,
    );
    expect(tester.widget<ColoredBox>(appBody).color, AppColors.lightBackground);

    await AppThemeController.instance.setDarkMode(true);
    await tester.pump();

    expect(tester.widget<ColoredBox>(appBody).color, AppColors.darkBackground);
    expect(
      tester.widget<Material>(identityCard).animationDuration,
      Duration.zero,
    );
    final accountSection = find.byKey(const ValueKey('profile-section-Akun'));
    final sectionMaterial = find.descendant(
      of: accountSection,
      matching: find.byType(Material),
    );
    expect(
      tester.widget<Material>(sectionMaterial).animationDuration,
      Duration.zero,
    );
    expect(identical(previousAvatar, tester.element(avatar)), isFalse);
    expect(
      identical(previousProfileOption, tester.element(profileOption)),
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Login and registration forms switch theme immediately', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => AppThemeController.instance.initialize(false));

    Widget themedAuthApp(Widget home) {
      final themeController = AppThemeController.instance;
      return AnimatedBuilder(
        animation: themeController,
        builder: (context, _) => MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeController.themeMode,
          themeAnimationDuration: AppMotion.themeTransitionDuration,
          home: home,
        ),
      );
    }

    for (final home in [const WelcomeScreen(), const RegisterScreen()]) {
      AppThemeController.instance.initialize(false);
      await tester.pumpWidget(themedAuthApp(home));
      await tester.pumpAndSettle();

      final textField = find.byType(TextFormField).first;
      final controller = tester.widget<TextFormField>(textField).controller!;
      controller.text = 'tetap-terisi';
      await tester.pump();
      final decorator = find.descendant(
        of: textField,
        matching: find.byType(InputDecorator),
      );
      final previousDecorator = tester.element(decorator);
      final authCard = find.byKey(const ValueKey('auth-card'));
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        Colors.transparent,
      );

      await AppThemeController.instance.setDarkMode(true);
      await tester.pump();

      expect(
        tester
            .widget<ColoredBox>(
              find.byKey(const ValueKey('auth-theme-background')),
            )
            .color,
        AppColors.darkBackground,
      );
      expect(
        tester.widget<Material>(authCard).animationDuration,
        Duration.zero,
      );
      expect(identical(previousDecorator, tester.element(decorator)), isFalse);
      expect(
        tester.widget<TextFormField>(textField).controller!.text,
        'tetap-terisi',
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Favorite tab surfaces update without theme animation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => AppThemeController.instance.initialize(false));
    AppThemeController.instance.initialize(false);

    final product = products.first;
    SharedPreferences.setMockInitialValues({
      'favorite_product_ids_guest': [product.id],
    });
    await tester.pumpWidget(
      const TokoKitaApp(
        isLoggedIn: false,
        savedUserName: 'Pengunjung',
        savedUserEmail: '',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favorit').last);
    await tester.pumpAndSettle();

    final favoriteCard = find.byKey(ValueKey('favorite-item-${product.id}'));
    expect(favoriteCard, findsOneWidget);
    expect(
      (tester.widget<Ink>(favoriteCard).decoration! as BoxDecoration).color,
      AppColors.lightCardSurface,
    );

    await AppThemeController.instance.setDarkMode(true);
    await tester.pump();

    expect(
      tester
          .widget<ColoredBox>(
            find.byKey(const ValueKey('dashboard-body-theme-surface')),
          )
          .color,
      AppColors.darkBackground,
    );
    expect(
      (tester.widget<Ink>(favoriteCard).decoration! as BoxDecoration).color,
      AppColors.darkCardSurface,
    );
    final favoriteSwitchers = tester
        .widgetList<AnimatedSwitcher>(
          find.descendant(
            of: favoriteCard,
            matching: find.byType(AnimatedSwitcher),
          ),
        )
        .toList();
    expect(favoriteSwitchers, hasLength(2));
    expect(
      favoriteSwitchers.every((switcher) => switcher.duration == Duration.zero),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cart surfaces update without theme-change animation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => AppThemeController.instance.initialize(false));
    AppThemeController.instance.initialize(false);

    final product = products.first;
    SharedPreferences.setMockInitialValues({
      'guest_cart': '[{"id":"${product.id}","qty":1}]',
    });
    await tester.pumpWidget(
      const TokoKitaApp(
        isLoggedIn: false,
        savedUserName: 'Pengunjung',
        savedUserEmail: '',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.shopping_cart_outlined).first);
    await tester.pumpAndSettle();

    final guestCard = find.byKey(const ValueKey('cart-guest-sign-in-card'));
    final quantityControl = find.byKey(
      ValueKey('cart-quantity-control-${product.id}'),
    );
    expect(guestCard, findsOneWidget);
    expect(quantityControl, findsOneWidget);

    await AppThemeController.instance.setDarkMode(true);
    await tester.pump();

    expect(tester.widget<Material>(guestCard).color, AppColors.darkCardSurface);
    expect(tester.widget<Material>(guestCard).animationDuration, Duration.zero);
    expect(
      tester.widget<Material>(quantityControl).color,
      AppColors.darkInputSurface,
    );
    expect(
      tester.widget<Material>(quantityControl).animationDuration,
      Duration.zero,
    );
    expect(
      tester
          .widget<ColoredBox>(
            find.byKey(const ValueKey('dashboard-body-theme-surface')),
          )
          .color,
      AppColors.darkBackground,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home product layout tolerates a transient zero-width viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(0, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengunjung', isGuest: true),
      ),
    );
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(400, 900);
    await tester.pumpAndSettle();
    expect(find.byType(ProductCardGrid), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Product card dimensions adapt to the available screen width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();

    final product = tester
        .widgetList<ProductCardGrid>(find.byType(ProductCardGrid))
        .firstWhere((card) => card.product.reviewCount > 0)
        .product;
    await _ensureProductCardVisible(tester, product.id, product.name);
    final firstProductName = find.text(product.name).first;
    final narrowCardFinder = find
        .ancestor(of: firstProductName, matching: find.byType(ProductCardGrid))
        .first;
    final narrowCardSize = tester.getSize(narrowCardFinder);
    final narrowImageSize = tester.getSize(
      find.descendant(of: narrowCardFinder, matching: find.byType(Image)).first,
    );
    expect(narrowImageSize.width, closeTo(narrowImageSize.height, 0.1));

    tester.view.physicalSize = const Size(700, 1100);
    await tester.pumpAndSettle();

    await _ensureProductCardVisible(tester, product.id, product.name);
    final wideProductName = find.text(product.name).first;
    final wideCardFinder = find
        .ancestor(of: wideProductName, matching: find.byType(ProductCardGrid))
        .first;
    final wideCardSize = tester.getSize(wideCardFinder);

    expect(wideCardSize.width, greaterThan(narrowCardSize.width));
    expect(wideCardSize.height, greaterThan(narrowCardSize.height));
  });

  testWidgets('Home scrollables survive recurring countdown updates', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();

    for (var second = 0; second < 8; second++) {
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Product images decode near their physical display size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final product = products.first;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 100,
              height: 100,
              child: ProductImageView(
                imageAsset: product.imageAsset,
                semanticLabel: product.name,
              ),
            ),
          ),
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<ResizeImage>());
    expect((image.image as ResizeImage).width, 300);
    expect((image.image as ResizeImage).height, 300);
  });

  testWidgets('Product images accept remote storage URLs', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 120,
          height: 90,
          child: ProductImageView(
            imageAsset: 'https://rqvsmcxykcmwzepaumzu.firebase.co/storage/v1/object/public/product-images/seed/ak_001.jpg',
            semanticLabel: 'Remote product',
          ),
        ),
      ),
    );

    final images = tester.widgetList<Image>(find.byType(Image));
    expect(
      images.any(
        (image) =>
            image.image is ResizeImage &&
            (image.image as ResizeImage).imageProvider is NetworkImage,
      ),
      isTrue,
    );
    expect(
      images.any(
        (image) =>
            image.image is AssetImage &&
            (image.image as AssetImage).assetName == 'assets/images/ak_001.jpg',
      ),
      isTrue,
    );
  });

  testWidgets('App uses native overscroll with pull-to-refresh enabled', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    AppThemeController.instance.initialize(false);

    await tester.pumpWidget(
      const TokoKitaApp(
        isLoggedIn: false,
        savedUserName: 'Pengunjung',
        savedUserEmail: '',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(StretchingOverscrollIndicator), findsWidgets);
    expect(find.byType(GlowingOverscrollIndicator), findsNothing);
    final dashboardBodySurface = find.byKey(
      const ValueKey('dashboard-body-theme-surface'),
    );
    expect(
      tester.widget<ColoredBox>(dashboardBodySurface).color,
      AppColors.lightBackground,
    );
    final scrollContext = tester.element(find.byType(CustomScrollView).first);
    final lightTheme = Theme.of(scrollContext);
    expect(lightTheme.splashFactory, InkRipple.splashFactory);
    expect(
      lightTheme.splashColor,
      lightTheme.colorScheme.onSurface.withValues(alpha: 0.08),
    );
    expect(lightTheme.highlightColor, Colors.transparent);
    expect(lightTheme.hoverColor, Colors.transparent);
    expect(lightTheme.focusColor, Colors.transparent);
    expect(lightTheme.listTileTheme.shape, isA<RoundedRectangleBorder>());
    final appScrollPhysics = ScrollConfiguration.of(scrollContext)
        .getScrollPhysics(scrollContext);
    expect(appScrollPhysics, isA<ClampingScrollPhysics>());
    expect(
      tester
          .widget<CustomScrollView>(find.byType(CustomScrollView).first)
          .physics,
      isA<AlwaysScrollableScrollPhysics>(),
    );

    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -800),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beranda').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await AppThemeController.instance.setDarkMode(true);
    await tester.pumpAndSettle();
    final darkScrollContext = tester.element(
      find.byType(CustomScrollView).first,
    );
    final darkTheme = Theme.of(darkScrollContext);
    final darkScaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(darkScaffold.backgroundColor, Colors.transparent);
    expect(
      tester.widget<ColoredBox>(dashboardBodySurface).color,
      AppColors.darkBackground,
    );
    expect(darkTheme.splashFactory, InkRipple.splashFactory);
    expect(
      darkTheme.splashColor,
      darkTheme.colorScheme.onSurface.withValues(alpha: 0.08),
    );
    expect(darkTheme.highlightColor, Colors.transparent);
    expect(darkTheme.hoverColor, Colors.transparent);
    expect(darkTheme.focusColor, Colors.transparent);
    expect(tester.takeException(), isNull);

    await AppThemeController.instance.setDarkMode(false);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Theme toggle is on home for guests and profile for users', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengunjung', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Gunakan mode gelap'), findsOneWidget);
    expect(find.byTooltip('Notifikasi'), findsOneWidget);
    expect(find.byTooltip('Buka keranjang'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Gunakan mode gelap'), findsNothing);

    await tester.tap(find.text('Profil').last);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Gunakan mode gelap'), findsOneWidget);
  });

  testWidgets('Bottom navigation switches tabs without transitions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => AppColors.setDarkMode(false));
    AppColors.setDarkMode(false);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengunjung', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Favorit').last);
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Favorit'), findsOneWidget);

    final homeFade = tester.widget<Opacity>(
      find.byKey(const ValueKey('dashboard-tab-0')),
    );
    final favoritesFade = tester.widget<Opacity>(
      find.byKey(const ValueKey('dashboard-tab-1')),
    );
    expect(homeFade.opacity, 0);
    expect(favoritesFade.opacity, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Dashboard tabs stay centered within the wide-screen content cap',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: ProductDashboard(userName: 'Pengguna', isGuest: true),
        ),
      );
      await tester.pumpAndSettle();

      for (final (label, index) in [
        ('Favorit', 1),
        ('Keranjang', 2),
        ('Profil', 3),
      ]) {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();

        final tabLayer = find.byKey(ValueKey('dashboard-tab-$index'));
        final constraints = tester
            .widgetList<ConstrainedBox>(
              find.descendant(
                of: tabLayer,
                matching: find.byType(ConstrainedBox),
              ),
            )
            .map((box) => box.constraints)
            .toList();
        expect(
          constraints.any((constraint) => constraint.maxWidth == 960),
          isTrue,
          reason: '$label tab should use the shared wide-screen content cap',
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('Dashboard tabs remain usable in short landscape layouts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    for (final label in ['Favorit', 'Keranjang', 'Profil', 'Beranda']) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$label tab');
    }
  });

  testWidgets('Favorites and recently viewed products persist locally', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const dashboard = MaterialApp(
      home: ProductDashboard(userName: 'Pengguna', isGuest: true),
    );
    await tester.pumpWidget(dashboard);
    await tester.pumpAndSettle();

    final product = tester
        .widgetList<ProductCardGrid>(find.byType(ProductCardGrid))
        .firstWhere((card) => card.product.reviewCount > 0)
        .product;
    await _ensureProductCardVisible(tester, product.id, product.name);
    final productName = find.text(product.name).first;
    final productCard = find
        .ancestor(of: productName, matching: find.byType(ProductCardGrid))
        .first;
    expect(
      find.bySemanticsLabel(
        '${product.name}, ${product.formattedPrice}, rating ${product.rating}',
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('Tambah ${product.name} ke keranjang'), findsNothing);
    expect(find.byIcon(Icons.add_shopping_cart_rounded), findsNothing);
    expect(find.text(product.category.toUpperCase()), findsNothing);
    final price = find.descendant(
      of: productCard,
      matching: find.text(product.formattedPrice),
    );
    final priceRow = find
        .ancestor(of: price, matching: find.byType(Wrap))
        .first;
    final shippingLabel = find.descendant(
      of: productCard,
      matching: find.text('Bebas ongkir'),
    );
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: productCard,
              matching: find.byIcon(Icons.local_shipping_outlined),
            ),
          )
          .color,
      AppColors.freeShippingIcon,
    );
    final shippingLabelWidget = tester.widget<Text>(shippingLabel);
    expect(shippingLabelWidget.style?.color, AppColors.successText);
    final shippingBadge = find.byKey(
      ValueKey('product-shipping-badge-${product.id}'),
    );
    final shippingIcon = find.descendant(
      of: shippingBadge,
      matching: find.byIcon(Icons.local_shipping_outlined),
    );
    expect(
      tester.getCenter(shippingIcon).dy,
      closeTo(tester.getCenter(shippingLabel).dy, 0.1),
    );
    expect(tester.getSize(shippingBadge).height, lessThanOrEqualTo(16));
    expect(tester.getSize(shippingBadge).width, lessThan(100));
    expect(
      tester.getRect(priceRow).top - tester.getRect(productName).bottom,
      closeTo(2, 0.1),
    );
    final ratingText = find.descendant(
      of: productCard,
      matching: find.text('${product.rating}'),
    );
    final ratingStar = tester.widget<Icon>(
      find.descendant(
        of: productCard,
        matching: find.byIcon(Icons.star_rounded),
      ),
    );
    expect(ratingStar.size, 16);
    expect(
      tester.getCenter(ratingText).dy,
      closeTo(
        tester
            .getCenter(
              find.descendant(
                of: productCard,
                matching: find.byIcon(Icons.star_rounded),
              ),
            )
            .dy,
        0.1,
      ),
    );

    await tester.ensureVisible(productName);
    await tester.pumpAndSettle();
    await tester.tap(productName);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Simpan ke Favorit'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getStringList('favorite_product_ids_guest'),
      contains(product.id),
    );
    expect(
      prefs.getStringList('recent_product_ids_guest'),
      contains(product.id),
    );

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    await tester.ensureVisible(productName);
    expect(
      find.descendant(of: productCard, matching: find.text('Baru dilihat')),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(dashboard);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favorit').last);
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(ValueKey('favorite-item-${product.id}')),
        matching: find.text(product.name),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'Home product card metadata and rating colors stay readable in both themes',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => AppColors.setDarkMode(false));

      final product = products.firstWhere(
        (product) =>
            product.originalPrice != null &&
            product.originalPrice! > product.price,
      );
      for (final brightness in [Brightness.light, Brightness.dark]) {
        AppColors.setDarkMode(brightness == Brightness.dark);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 170,
                  child: ProductCardGrid(
                    product: product,
                    onTap: () {},
                    onAddToCart: () => true,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final card = find.byKey(ValueKey('product-card-${product.id}'));
        for (final label in [
          '(${product.reviewCount} ulasan)',
          '1,5 rb terjual',
          product.formattedOriginalPrice!,
        ]) {
          expect(
            tester
                .widget<Text>(
                  find.descendant(of: card, matching: find.text(label)),
                )
                .style
                ?.color,
            AppColors.textSecondaryHighContrast,
          );
          expect(
            tester
                .widget<Text>(
                  find.descendant(
                    of: card,
                    matching: find.text('Bebas ongkir'),
                  ),
                )
                .style
                ?.color,
            AppColors.successText,
          );
        }
        expect(
          tester
              .widget<Icon>(
                find.descendant(
                  of: card,
                  matching: find.byIcon(Icons.star_rounded),
                ),
              )
              .color,
          AppColors.ratingStar,
        );
        final summary = find.descendant(
          of: card,
          matching: find.byType(ProductRatingSummary),
        );
        final summaryCenterY = tester.getCenter(summary).dy;
        for (final item in [
          find.byIcon(Icons.star_rounded),
          find.text('${product.rating}'),
          find.text('(${product.reviewCount} ulasan)'),
          find.text('1,5 rb terjual'),
        ]) {
          expect(
            tester.getCenter(find.descendant(of: card, matching: item)).dy,
            closeTo(summaryCenterY, 1),
          );
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('Home product cards omit sales text for zero-sales products', (
    tester,
  ) async {
    final product = products.firstWhere((product) => product.soldCount == 0);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 170,
              child: ProductCardGrid(
                product: product,
                onTap: () {},
                onAddToCart: () => true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Belum ada ulasan'), findsOneWidget);
    expect(find.textContaining('terjual'), findsNothing);
    expect(find.byIcon(Icons.star_rounded), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Favorite cards stay flat and action icons align in both themes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => AppColors.setDarkMode(false));

      final product = products.first;
      for (final brightness in [Brightness.light, Brightness.dark]) {
        SharedPreferences.setMockInitialValues({
          'favorite_product_ids_guest': [product.id],
        });
        AppColors.setDarkMode(brightness == Brightness.dark);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: const ProductDashboard(userName: 'Pengguna', isGuest: true),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Favorit').last);
        await tester.pumpAndSettle();

        final card = tester.widget<Ink>(
          find.byKey(ValueKey('favorite-item-${product.id}')),
        );
        final decoration = card.decoration! as BoxDecoration;
        expect(decoration.color, AppColors.cardSurface);
        expect(decoration.borderRadius, BorderRadius.circular(AppRadii.card));
        expect(decoration.border, isNull);
        expect(decoration.boxShadow, isNull);
        final categoryText = tester.widget<Text>(
          find.descendant(
            of: find.byKey(ValueKey('favorite-item-${product.id}')),
            matching: find.text(product.category.toUpperCase()),
          ),
        );
        expect(categoryText.style?.color, AppColors.textSecondaryHighContrast);
        final soldCountText = tester.widget<Text>(
          find.descendant(
            of: find.byKey(ValueKey('favorite-item-${product.id}')),
            matching: find.text('1,5 rb terjual'),
          ),
        );
        expect(soldCountText.style?.color, AppColors.textSecondaryHighContrast);
        expect(
          find.descendant(
            of: find.byKey(ValueKey('favorite-item-${product.id}')),
            matching: find.text('(${product.reviewCount} ulasan)'),
          ),
          findsOneWidget,
        );
        final ratingStar = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(ValueKey('favorite-item-${product.id}')),
            matching: find.byIcon(Icons.star_rounded),
          ),
        );
        expect(ratingStar.color, AppColors.ratingStar);
        final favoriteButton = find.byTooltip('Hapus dari Favorit');
        final cartButton = find.byTooltip('Tambah ke Keranjang');
        expect(tester.getSize(favoriteButton), const Size(48, 48));
        expect(tester.getSize(cartButton), const Size(48, 48));
        expect(
          tester.getCenter(favoriteButton).dx,
          tester.getCenter(cartButton).dx,
        );
        expect(find.byTooltip('Buka keranjang'), findsOneWidget);
        await tester.tap(find.text('Keranjang').last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('Empty favorite and cart states have no CTA', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => AppColors.setDarkMode(false));

    for (final brightness in [Brightness.light, Brightness.dark]) {
      SharedPreferences.setMockInitialValues({});
      AppColors.setDarkMode(brightness == Brightness.dark);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: const ProductDashboard(userName: 'Pengguna', isGuest: true),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Favorit').last);
      await tester.pumpAndSettle();

      expect(find.text('Belum ada produk favorit'), findsOneWidget);
      expect(find.byKey(const ValueKey('empty-state-action')), findsNothing);
      final favoriteTab = find.byKey(const ValueKey('dashboard-tab-1'));
      expect(
        find.descendant(
          of: favoriteTab,
          matching: find.byKey(const ValueKey('empty-state-icon')),
        ),
        findsNothing,
      );

      await tester.tap(find.text('Keranjang').last);
      await tester.pumpAndSettle();
      expect(find.text('Keranjang Anda masih kosong'), findsOneWidget);
      expect(find.byKey(const ValueKey('empty-state-action')), findsNothing);
      final cartTab = find.byKey(const ValueKey('dashboard-tab-2'));
      expect(
        find.descendant(
          of: cartTab,
          matching: find.byKey(const ValueKey('empty-state-icon')),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'Profile stays one screen and gives elastic feedback on a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: ProductDashboard(
            userName: 'Pengguna',
            userEmail: 'pengguna@example.com',
            isGuest: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profil').last);
      await tester.pumpAndSettle();

      expect(find.text('Pesanan saya'), findsOneWidget);
      expect(find.text('Pelanggan Setia TokoKita'), findsNothing);
      expect(find.text('Beri Ulasan'), findsNothing);
      final profileLayer = find.byKey(const ValueKey('dashboard-tab-3'));
      final profileScrollable = find.descendant(
        of: profileLayer,
        matching: find.byType(Scrollable),
      );
      expect(profileScrollable, findsOneWidget);
      expect(
        find.descendant(
          of: profileLayer,
          matching: find.byType(StretchingOverscrollIndicator),
        ),
        findsNothing,
      );
      final profilePosition = tester
          .state<ScrollableState>(profileScrollable)
          .position;
      expect(profilePosition.maxScrollExtent, 0);
      expect(profilePosition.physics, isA<BouncingScrollPhysics>());
      expect(find.text('Pusat Bantuan'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('profile-logout-button')),
        findsOneWidget,
      );
      expect(
        tester.getRect(find.text('Pusat Bantuan')).bottom,
        lessThanOrEqualTo(tester.getRect(profileLayer).bottom),
      );
      expect(
        tester
            .getRect(find.byKey(const ValueKey('profile-logout-button')))
            .bottom,
        lessThanOrEqualTo(tester.getRect(profileLayer).bottom),
      );
      await tester.drag(profileLayer, const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(profilePosition.pixels, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Only one category is selected in either theme', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => AppColors.setDarkMode(false));

    const categories = ['Semua', 'Elektronik', 'Pakaian', 'Aksesori'];
    for (final brightness in [Brightness.light, Brightness.dark]) {
      AppColors.setDarkMode(brightness == Brightness.dark);
      await tester.pumpWidget(
        MaterialApp(
          theme: brightness == Brightness.dark
              ? AppTheme.darkTheme
              : AppTheme.lightTheme,
          home: const ProductDashboard(userName: 'Pengguna', isGuest: true),
        ),
      );
      await tester.pumpAndSettle();

      for (final selectedCategory in categories) {
        await tester.tap(
          find.byKey(ValueKey('category-chip-$selectedCategory')),
        );
        await tester.pump();

        final selectedCategories = <String>[];
        for (final category in categories) {
          final categoryFinder = find.byKey(
            ValueKey('category-chip-$category'),
          );
          final chip = tester.widget<Container>(categoryFinder);
          final background = (chip.decoration! as BoxDecoration).color;
          final categorySemantics = tester.getSemantics(categoryFinder);
          final isSelected =
              categorySemantics.flagsCollection.isSelected == Tristate.isTrue;

          expect(categorySemantics.label, category);
          expect(categorySemantics.flagsCollection.isButton, isTrue);
          expect(isSelected, category == selectedCategory);
          if (isSelected) selectedCategories.add(category);

          final expectedBackground = category != selectedCategory
              ? Colors.transparent
              : category == 'Semua'
              ? AppColors.selectedCategorySurface
              : AppColors.categorySurface(category);
          expect(background, expectedBackground);

          final categoryInkWell = tester.widget<InkWell>(
            find.descendant(of: categoryFinder, matching: find.byType(InkWell)),
          );
          expect(categoryInkWell.onTap, isNotNull);
          expect(
            categoryInkWell.borderRadius,
            BorderRadius.circular(AppRadii.control),
          );
        }
        expect(selectedCategories, [selectedCategory]);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('Profile layout uses a clear hierarchy within one screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => AppColors.setDarkMode(false));

    for (final brightness in [Brightness.light, Brightness.dark]) {
      AppColors.setDarkMode(brightness == Brightness.dark);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: ProductDashboard(
            key: ValueKey('member-$brightness'),
            userName: 'Pengguna',
            userEmail: 'pengguna@example.com',
            isGuest: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profil').last);
      await tester.pumpAndSettle();

      final identityCard = tester.widget<Material>(
        find.byKey(const ValueKey('profile-identity-card')),
      );
      expect(identityCard.color, AppColors.cardSurface);
      expect(identityCard.elevation, 0);
      final identityShape = identityCard.shape! as RoundedRectangleBorder;
      expect(identityShape.borderRadius, BorderRadius.circular(AppRadii.card));
      expect(identityShape.side, BorderSide.none);
      expect(identityCard.clipBehavior, Clip.antiAlias);
      final profilePhoto = find.byTooltip('Ubah foto profil');
      final photoInkWell = tester.widget<InkWell>(
        find.descendant(of: profilePhoto, matching: find.byType(InkWell)),
      );
      expect(photoInkWell.customBorder, isA<CircleBorder>());
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const ValueKey('profile-identity-card')),
                matching: find.text('pengguna@example.com'),
              ),
            )
            .style
            ?.color,
        AppColors.textSecondaryHighContrast,
      );
      final orderSection = tester.widget<Container>(
        find.byKey(const ValueKey('profile-section-Pesanan saya')),
      );
      final orderDecoration = orderSection.decoration! as BoxDecoration;
      expect(orderDecoration.color, AppColors.cardSurface);
      expect(
        orderDecoration.borderRadius,
        BorderRadius.circular(AppRadii.card),
      );
      expect(orderDecoration.border, isNull);
      expect(orderDecoration.boxShadow, isNull);
      final orderDividers = tester
          .widgetList<Divider>(
            find.descendant(
              of: find.byKey(const ValueKey('profile-section-Pesanan saya')),
              matching: find.byType(Divider),
            ),
          )
          .toList();
      expect(orderDividers, isEmpty);
      for (final sectionTitle in ['Akun', 'Bantuan']) {
        final section = tester.widget<Container>(
          find.byKey(ValueKey('profile-section-$sectionTitle')),
        );
        final decoration = section.decoration! as BoxDecoration;
        expect(decoration.color, AppColors.cardSurface);
        expect(decoration.borderRadius, BorderRadius.circular(AppRadii.card));
        expect(decoration.border, isNull);
        expect(decoration.boxShadow, isNull);
        final dividers = tester
            .widgetList<Divider>(
              find.descendant(
                of: find.byKey(ValueKey('profile-section-$sectionTitle')),
                matching: find.byType(Divider),
              ),
            )
            .toList();
        expect(dividers, hasLength(1));
        expect(dividers.single.indent, 56);
        expect(dividers.single.endIndent, 16);
        expect(dividers.single.color, AppColors.border);
      }
      final identityRect = tester.getRect(
        find.byKey(const ValueKey('profile-identity-card')),
      );
      final orderRect = tester.getRect(
        find.byKey(const ValueKey('profile-section-Pesanan saya')),
      );
      final accountRect = tester.getRect(
        find.byKey(const ValueKey('profile-section-Akun')),
      );
      final helpRect = tester.getRect(
        find.byKey(const ValueKey('profile-section-Bantuan')),
      );
      expect(orderRect.top - identityRect.bottom, closeTo(12, 0.1));
      expect(accountRect.top - orderRect.bottom, closeTo(12, 0.1));
      expect(helpRect.top - accountRect.bottom, closeTo(12, 0.1));
      for (final label in [
        'Alamat Pengiriman',
        'Metode Pembayaran',
        'Notifikasi',
        'Pusat Bantuan',
      ]) {
        expect(find.text(label), findsOneWidget);
      }

      expect(
        tester.getSize(find.byTooltip('Pengaturan akun')),
        const Size(48, 48),
      );
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      final historyButton = find.ancestor(
        of: find.text('Riwayat').first,
        matching: find.byType(TextButton),
      );
      expect(tester.getSize(historyButton).height, 48);
      final logoutButton = find.byKey(const ValueKey('profile-logout-button'));
      final logoutWidget = tester.widget<TextButton>(logoutButton);
      expect(tester.getSize(logoutButton).height, 48);
      expect(logoutWidget.style!.backgroundColor, isNull);
      expect(
        logoutWidget.style!.foregroundColor!.resolve({}),
        AppColors.logoutText,
      );
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: logoutButton,
                matching: find.text('Keluar Akun'),
              ),
            )
            .style
            ?.color,
        AppColors.logoutText,
      );
      expect(
        tester
            .widget<Icon>(
              find.descendant(
                of: logoutButton,
                matching: find.byIcon(Icons.logout_rounded),
              ),
            )
            .color,
        AppColors.logoutText,
      );
      final logoutOverlay = logoutWidget.style!.overlayColor!.resolve({
        WidgetState.pressed,
      })!;
      expect(logoutOverlay.a, greaterThan(0));
      expect(logoutOverlay.a, lessThanOrEqualTo(0.11));
      expect(
        logoutOverlay.withValues(alpha: 1),
        AppColors.textPrimary.withValues(alpha: 1),
      );
      expect(
        tester.getCenter(logoutButton).dx,
        closeTo(
          tester.getCenter(find.byKey(const ValueKey('dashboard-tab-3'))).dx,
          0.1,
        ),
      );
      expect(
        tester.getRect(logoutButton).top - helpRect.bottom,
        closeTo(8, 0.1),
      );
      expect(
        find.byKey(const ValueKey('profile-logout-button')),
        findsOneWidget,
      );

      await tester.tap(logoutButton);
      await tester.pumpAndSettle();
      final logoutDialog = tester.widget<AlertDialog>(
        find.byType(AlertDialog).last,
      );
      expect(logoutDialog.elevation, 0);
      expect(
        (logoutDialog.shape! as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(AppRadii.modal),
      );
      final cancelButton = find.widgetWithText(TextButton, 'Batal');
      final confirmButton = find.widgetWithText(ElevatedButton, 'Keluar');
      expect(tester.getSize(cancelButton).height, 48);
      expect(tester.getSize(confirmButton).height, 48);
      expect(
        tester
            .widget<ElevatedButton>(confirmButton)
            .style!
            .backgroundColor!
            .resolve({}),
        AppColors.logoutRed,
      );
      expect(
        tester
            .widget<ElevatedButton>(confirmButton)
            .style!
            .foregroundColor!
            .resolve({}),
        AppColors.logoutForeground,
      );
      expect(
        tester
            .widget<Text>(find.text('Anda yakin ingin keluar dari akun?'))
            .style
            ?.color,
        AppColors.textSecondaryHighContrast,
      );
      expect(
        tester.widget<Text>(find.text('Batal')).style?.color,
        AppColors.textSecondaryHighContrast,
      );
      await tester.tap(cancelButton);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Unauthenticated profile photo edits do not use local storage', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const pickerChannel = MethodChannel('plugins.flutter.io/image_picker');
    const cropperChannel = MethodChannel('plugins.hunghd.vn/image_cropper');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var pickerInvoked = false;
    var cropperInvoked = false;

    messenger.setMockMethodCallHandler(pickerChannel, (call) async {
      pickerInvoked = true;
      return 'assets/images/ak_001.jpg';
    });
    messenger.setMockMethodCallHandler(cropperChannel, (call) async {
      cropperInvoked = true;
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(pickerChannel, null);
      messenger.setMockMethodCallHandler(cropperChannel, null);
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(
          userName: 'Pengguna',
          userEmail: 'crop-test@example.com',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profil').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ubah foto profil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilih dari Galeri'));
    await tester.pumpAndSettle();

    expect(pickerInvoked, isFalse);
    expect(cropperInvoked, isFalse);
    expect(
      find.text('Masuk ke akun Firebase untuk memperbarui foto profil.'),
      findsOneWidget,
    );
    final preferences = await SharedPreferences.getInstance();
    final profileImageKey = LocalSessionStore.profileImageKey(
      'crop-test@example.com',
    );
    expect(preferences.getString(profileImageKey), isNull);

    expect(tester.takeException(), isNull);
    expect(preferences.getString(profileImageKey), isNull);
    expect(find.text('Foto profil berhasil diperbarui.'), findsNothing);
  });

  testWidgets('Home shortcut icons follow semantic theme colors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => AppColors.setDarkMode(false));

    final fireGradients = <List<Color>>[];
    for (final isDark in [false, true]) {
      AppColors.setDarkMode(isDark);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            brightness: isDark ? Brightness.dark : Brightness.light,
          ),
          home: const ProductDashboard(userName: 'Pengguna', isGuest: true),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Chat Admin'));

      final logo = tester.widget<Image>(
        find.byKey(const ValueKey('home-brand-logo')),
      );
      expect(logo.color, AppColors.appBarForeground);
      expect(logo.colorBlendMode, BlendMode.srcIn);
      expect(
        tester
            .widget<Icon>(
              find.descendant(
                of: find.byTooltip('Notifikasi'),
                matching: find.byIcon(Icons.notifications_outlined),
              ),
            )
            .color,
        AppColors.appBarForeground,
      );
      expect(
        tester
            .widget<Icon>(
              find.descendant(
                of: find.byTooltip('Buka keranjang'),
                matching: find.byIcon(Icons.shopping_cart_outlined),
              ),
            )
            .color,
        AppColors.appBarForeground,
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.new_releases_rounded)).color,
        AppColors.newCatalogIcon,
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.local_shipping_rounded)).color,
        AppColors.freeShippingIcon,
      );
      expect(
        tester
            .widgetList<Icon>(find.byIcon(Icons.confirmation_number_rounded))
            .singleWhere((icon) => icon.color == AppColors.storeVoucherIcon)
            .color,
        AppColors.storeVoucherIcon,
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.support_agent_rounded)).color,
        AppColors.adminChatIcon,
      );
      final fireGradient = AppColors.bestSellingFireGradient;
      fireGradients.add(fireGradient.colors);
      expect(fireGradient.begin, Alignment.bottomCenter);
      expect(fireGradient.end, Alignment.topCenter);
      for (final iconColor in [
        AppColors.newCatalogIcon,
        ...fireGradient.colors,
        AppColors.freeShippingIcon,
        AppColors.storeVoucherIcon,
        AppColors.adminChatIcon,
      ]) {
        expect(
          _contrastRatio(iconColor, AppColors.sectionSurface),
          greaterThanOrEqualTo(3),
        );
      }
      final fireShortcut = find.byKey(const ValueKey('home-shortcut-1'));
      expect(
        find.descendant(
          of: fireShortcut,
          matching: find.ancestor(
            of: find.byIcon(Icons.local_fire_department_rounded),
            matching: find.byType(ShaderMask),
          ),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Icon>(
              find.descendant(
                of: fireShortcut,
                matching: find.byIcon(Icons.local_fire_department_rounded),
              ),
            )
            .color,
        Colors.white,
      );
      for (var index = 0; index < 5; index++) {
        final shortcut = tester.widget<StandardTapTarget>(
          find.byKey(ValueKey('home-shortcut-$index')),
        );
        expect(shortcut.onTap, isNotNull);
      }
    }
    expect(fireGradients[0], isNot(equals(fireGradients[1])));
  });

  testWidgets('Terlaris shortcut sorts products by sold count', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Terlaris').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terlaris').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(ProductCardGrid).first);
    await tester.pumpAndSettle();

    final visibleProducts = tester
        .widgetList<ProductCardGrid>(find.byType(ProductCardGrid))
        .toList();
    expect(visibleProducts, isNotEmpty);
    expect(visibleProducts.first.product.name, 'Kaos Basic Heavyweight Cotton');
  });

  testWidgets('Urutkan control matches the filter toolbar in either theme', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => AppColors.setDarkMode(false));

    for (final brightness in [Brightness.light, Brightness.dark]) {
      AppColors.setDarkMode(brightness == Brightness.dark);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: const ProductDashboard(userName: 'Pengguna', isGuest: true),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Urutkan produk'));

      expect(
        tester.widget<Text>(find.text('Urutkan')).style?.color,
        AppColors.textPrimary,
      );
      final filterButton = find.byKey(const ValueKey('home-filter-button'));
      expect(tester.getSize(filterButton).height, AppSpacing.ctaHeight);
      final filterButtonWidget = tester.widget<TextButton>(filterButton);
      expect(filterButtonWidget.style?.side, isNull);
      expect(filterButtonWidget.style?.animationDuration, Duration.zero);
      final sortButton = find.byKey(const ValueKey('home-sort-button'));
      expect(tester.getSize(sortButton).height, AppSpacing.ctaHeight);
      final sortSurface = tester.widget<Container>(
        find.byKey(const ValueKey('home-sort-button-surface')),
      );
      expect(sortSurface.decoration, isNull);
      final heading = find.byKey(const ValueKey('home-product-heading'));
      expect(
        tester.getTopLeft(heading).dy,
        closeTo(tester.getTopLeft(filterButton).dy, 0.01),
      );
      expect(
        tester.getTopLeft(heading).dy,
        closeTo(tester.getTopLeft(sortButton).dy, 0.01),
      );
      final title = tester.getRect(
        find.byKey(const ValueKey('home-products-title')),
      );
      expect(
        title.center.dy,
        closeTo(tester.getRect(filterButton).center.dy, 2),
      );
      expect(title.center.dy, closeTo(tester.getRect(sortButton).center.dy, 2));
      final countLabel = find.text('30 produk • Rekomendasi');
      final countRect = tester.getRect(countLabel);
      expect(countRect.top - title.bottom, inInclusiveRange(-3, 4));
      expect(
        countRect.right,
        lessThanOrEqualTo(tester.getRect(filterButton).left),
      );
      expect(
        find.ancestor(
          of: find.byTooltip('Urutkan produk'),
          matching: find.byType(Card),
        ),
        findsNothing,
      );
    }

    tester.view.physicalSize = const Size(320, 1000);
    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home search and promo artwork follow shared dimensions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => AppColors.setDarkMode(false));

    for (final brightness in [Brightness.light, Brightness.dark]) {
      AppColors.setDarkMode(brightness == Brightness.dark);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: const ProductDashboard(userName: 'Pengguna', isGuest: true),
        ),
      );
      await tester.pumpAndSettle();

      final searchField = tester.widget<TextField>(
        find.byType(TextField).first,
      );
      final searchBorder =
          searchField.decoration!.enabledBorder! as OutlineInputBorder;
      expect(
        searchBorder.borderRadius,
        BorderRadius.circular(AppRadii.control),
      );
      expect(
        searchField.decoration!.hintStyle!.color,
        AppColors.textSecondaryHighContrast,
      );
      expect(
        tester.widget<Text>(find.text('Populer:')).style?.color,
        AppColors.textSecondaryHighContrast,
      );
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const ValueKey('category-chip-Elektronik')),
                matching: find.text('Elektronik'),
              ),
            )
            .style
            ?.color,
        AppColors.textSecondaryHighContrast,
      );

      final selectedCategory = tester.widget<Container>(
        find.byKey(const ValueKey('category-chip-Semua')),
      );
      final selectedCategoryColor =
          (selectedCategory.decoration! as BoxDecoration).color;
      expect(
        selectedCategoryColor,
        brightness == Brightness.dark
            ? AppColors.darkInputSurface
            : AppColors.lightBackground,
      );

      final banner = tester.getSize(find.byType(PageView).first);
      expect(banner.width, closeTo(320 - 2 * 16, 0.01));
      expect(banner.width / banner.height, closeTo(1119 / 488, 0.01));
      expect(tester.takeException(), isNull);
    }

    await tester.tap(find.byKey(const ValueKey('promo-image-0')));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const ValueKey('promo-copy-cta'))).height,
      40,
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('promo-primary-cta'))).height,
      48,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Promo artwork preserves its aspect ratio across screen widths', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();

    final narrowBannerSize = tester.getSize(find.byType(PageView).first);
    expect(
      narrowBannerSize.width / narrowBannerSize.height,
      closeTo(1119 / 488, 0.01),
    );

    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();

    final wideBannerSize = tester.getSize(find.byType(PageView).first);
    expect(
      wideBannerSize.width / wideBannerSize.height,
      closeTo(1119 / 488, 0.01),
    );
    expect(wideBannerSize.width, greaterThan(narrowBannerSize.width));
    expect(wideBannerSize.height, greaterThan(narrowBannerSize.height));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home content is centered and width-limited on large screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();

    final bannerRect = tester.getRect(find.byType(PageView).first);
    expect(bannerRect.width, closeTo(800, 0.01));
    expect(bannerRect.left, closeTo((1280 - 800) / 2, 0.01));
    expect(bannerRect.height, closeTo(800 / (1119 / 488), 0.01));
    expect(bannerRect.width / bannerRect.height, closeTo(1119 / 488, 0.01));

    final firstCategoryRect = tester.getRect(
      find.byKey(const ValueKey('category-chip-Semua')),
    );
    final lastCategoryRect = tester.getRect(
      find.byKey(const ValueKey('category-chip-Aksesori')),
    );
    expect(firstCategoryRect.left, greaterThanOrEqualTo((1280 - 960) / 2));
    expect(lastCategoryRect.right, lessThanOrEqualTo((1280 + 960) / 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Promo artwork is not altered by the app theme', (tester) async {
    addTearDown(() => AppColors.setDarkMode(false));
    String? lightArtwork;
    String? darkArtwork;

    for (final isDark in [false, true]) {
      AppColors.setDarkMode(isDark);
      await tester.pumpWidget(
        MaterialApp(
          theme: isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: const ProductDashboard(userName: 'Pengguna', isGuest: true),
        ),
      );
      await tester.pumpAndSettle();

      final artwork = tester.widget<SvgPicture>(
        find.byKey(const ValueKey('promo-image-0')),
      );
      final artworkPath = (artwork.bytesLoader as SvgAssetLoader).assetName;
      expect(artworkPath, 'assets/images/1212-elektronik.svg');
      expect(artwork.fit, BoxFit.cover);
      expect(artwork.alignment, Alignment.center);
      expect(find.byKey(const ValueKey('promo-headline-0')), findsNothing);
      if (isDark) {
        darkArtwork = artworkPath;
      } else {
        lightArtwork = artworkPath;
      }

      await tester.pumpWidget(const SizedBox.shrink());
    }

    expect(lightArtwork, darkArtwork);
  });

  testWidgets('Promo artwork opens palette-aware voucher details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => AppColors.setDarkMode(false));

    for (final isDark in [false, true]) {
      AppColors.setDarkMode(isDark);
      await tester.pumpWidget(
        MaterialApp(
          theme: isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: const ProductDashboard(userName: 'Pengguna', isGuest: true),
        ),
      );
      await tester.pumpAndSettle();

      final bannerImage = find.byKey(const ValueKey('promo-image-0'));
      expect(bannerImage, findsOneWidget);
      await tester.tap(bannerImage);
      await tester.pumpAndSettle();

      expect(find.text('Kode Voucher Promo'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('Hemat Rp25.000').first).style!.color,
        AppColors.primaryForeground,
      );
      expect(
        tester.widget<Text>(find.text('Hemat Rp25rb').first).style!.color,
        AppColors.primaryText,
      );
      expect(find.text('TOKOFLASH70'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('promo-copy-cta')));
      await tester.tap(find.byKey(const ValueKey('promo-copy-cta')));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Every promo voucher keeps readable colors in both themes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => AppColors.setDarkMode(false));

    for (final isDark in [false, true]) {
      AppColors.setDarkMode(isDark);
      await tester.pumpWidget(
        MaterialApp(
          theme: isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: const ProductDashboard(userName: 'Pengguna', isGuest: true),
        ),
      );
      await tester.pumpAndSettle();

      final pageController = tester
          .widget<PageView>(find.byType(PageView).first)
          .controller!;

      for (var index = 0; index < 5; index++) {
        pageController.jumpToPage(index);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('promo-image-$index')));
        await tester.pumpAndSettle();

        final banner = tester.widget<Container>(
          find.byKey(const ValueKey('promo-voucher-banner')),
        );
        final gradient =
            (banner.decoration! as BoxDecoration).gradient! as LinearGradient;
        expect(gradient.colors, AppColors.promoGradientColors);

        final tag = tester.widget<Container>(
          find.byKey(const ValueKey('promo-voucher-tag')),
        );
        expect(
          (tag.decoration! as BoxDecoration).color,
          AppColors.primaryForeground,
        );
        final tagText = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('promo-voucher-tag')),
            matching: find.byType(Text),
          ),
        );
        expect(
          _contrastRatio(tagText.style!.color!, AppColors.primaryForeground),
          greaterThanOrEqualTo(4.5),
        );

        for (final key in [
          const ValueKey('promo-voucher-headline'),
          const ValueKey('promo-voucher-subtitle'),
        ]) {
          final text = tester.widget<Text>(find.byKey(key));
          for (final background in gradient.colors) {
            expect(
              _contrastRatio(text.style!.color!, background),
              greaterThanOrEqualTo(4.5),
            );
          }
        }

        final badge = tester.widget<Container>(
          find.byKey(const ValueKey('promo-voucher-badge')),
        );
        final badgeText = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('promo-voucher-badge')),
            matching: find.byType(Text),
          ),
        );
        expect(
          _contrastRatio(
            badgeText.style!.color!,
            (badge.decoration! as BoxDecoration).color!,
          ),
          greaterThanOrEqualTo(4.5),
        );

        final code = tester.widget<Text>(
          find.byKey(const ValueKey('promo-voucher-code')),
        );
        expect(
          _contrastRatio(code.style!.color!, AppColors.background),
          greaterThanOrEqualTo(4.5),
        );
        final terms = tester.widget<Text>(
          find.byKey(const ValueKey('promo-voucher-terms')),
        );
        expect(
          _contrastRatio(terms.style!.color!, AppColors.cardSurface),
          greaterThanOrEqualTo(4.5),
        );

        final copyLabel = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('promo-copy-cta')),
            matching: find.text('Salin Kode'),
          ),
        );
        expect(
          _contrastRatio(
            copyLabel.style!.color!,
            AppColors.primaryActionSurface,
          ),
          greaterThanOrEqualTo(4.5),
        );
        final claimLabel = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('promo-primary-cta')),
            matching: find.text('Klaim & Gunakan Voucher'),
          ),
        );
        expect(
          _contrastRatio(
            claimLabel.style!.color!,
            AppColors.primaryActionSurface,
          ),
          greaterThanOrEqualTo(4.5),
        );

        Navigator.of(
          tester.element(find.byKey(const ValueKey('promo-voucher-banner'))),
        ).pop();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('Promo voucher layout fits narrow and wide screens', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final screenWidth in [320.0, 400.0]) {
      tester.view.physicalSize = Size(screenWidth, 760);
      await tester.pumpWidget(
        const MaterialApp(
          home: ProductDashboard(userName: 'Pengguna', isGuest: true),
        ),
      );
      await tester.pumpAndSettle();

      final pageController = tester
          .widget<PageView>(find.byType(PageView).first)
          .controller!;
      for (final index in [0, 4]) {
        pageController.jumpToPage(index);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('promo-image-$index')));
        await tester.pumpAndSettle();

        final codeFinder = find.byKey(const ValueKey('promo-voucher-code'));
        final codeParagraph = tester.renderObject<RenderParagraph>(codeFinder);
        expect(
          codeParagraph.didExceedMaxLines,
          isFalse,
          reason:
              '$screenWidth px, promo index $index, '
              '${codeParagraph.size.width}px allocated to the code',
        );

        final codeRect = tester.getRect(codeFinder);
        final copyButtonRect = tester.getRect(
          find.byKey(const ValueKey('promo-copy-cta')),
        );
        expect(
          codeRect.right <= copyButtonRect.left ||
              codeRect.bottom <= copyButtonRect.top,
          isTrue,
        );
        expect(copyButtonRect.height, 40);

        final bannerWidth = tester
            .getSize(find.byKey(const ValueKey('promo-voucher-banner')))
            .width;
        expect(
          tester
              .getSize(find.byKey(const ValueKey('promo-voucher-code-surface')))
              .width,
          closeTo(bannerWidth, 0.01),
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('promo-primary-cta'))).width,
          closeTo(bannerWidth, 0.01),
        );
        expect(tester.takeException(), isNull);

        Navigator.of(
          tester.element(find.byKey(const ValueKey('promo-voucher-banner'))),
        ).pop();
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('Adding a product shows confirmation feedback', (tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();
    final product = _firstDisplayedProductCard(tester).product;
    await _ensureProductCardVisible(tester, product.id, product.name);
    await tester.pumpAndSettle();

    await tester.tap(find.text(product.name).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Keranjang'));
    await tester.pump();

    expect(find.textContaining('ditambahkan ke keranjang'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    Navigator.of(tester.element(find.text('Rincian Produk'))).pop();
    await tester.pumpAndSettle();
    final cartBadge = find.byKey(const ValueKey('cart-badge-1'));
    expect(cartBadge, findsOneWidget);
    final badgeRect = tester.getRect(cartBadge);
    final cartIconRect = tester.getRect(
      find.byIcon(Icons.shopping_cart_outlined).first,
    );
    expect(badgeRect.center.dx, greaterThan(cartIconRect.center.dx));
    expect(badgeRect.center.dy, lessThan(cartIconRect.center.dy));
    expect(badgeRect.height, 16);
    expect(badgeRect.width, greaterThanOrEqualTo(22));
    final cartBadgeDecoration =
        tester.widget<Container>(cartBadge).decoration! as BoxDecoration;
    expect(cartBadgeDecoration.color, AppColors.alertBadgeRed);
    expect(
      cartBadgeDecoration.borderRadius,
      BorderRadius.circular(AppRadii.badge),
    );
    expect(cartBadgeDecoration.border, isNull);
    expect(
      find.descendant(of: cartBadge, matching: find.text('1')),
      findsOneWidget,
    );
    final badgeSwitcher = tester.widget<AnimatedSwitcher>(
      find
          .ancestor(of: cartBadge, matching: find.byType(AnimatedSwitcher))
          .first,
    );
    expect(badgeSwitcher.duration, AppMotion.cartFeedback);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('Cart badge caps large counts at 99+', (tester) async {
    final product = products.first;
    SharedPreferences.setMockInitialValues({
      'guest_cart': '[{"id":"${product.id}","qty":100}]',
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();

    final cartBadge = find.byKey(const ValueKey('cart-badge-99+'));
    expect(cartBadge, findsOneWidget);
    expect(
      find.descendant(of: cartBadge, matching: find.text('99+')),
      findsOneWidget,
    );
    expect(find.byTooltip('Buka keranjang, 100 barang'), findsOneWidget);
  });

  testWidgets('Product image Hero connects the home card to detail', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();

    final product = _firstDisplayedProductCard(tester).product;
    await _ensureProductCardVisible(tester, product.id, product.name);
    await tester.tap(find.text(product.name).first);
    await tester.pumpAndSettle();

    expect(find.text('Rincian Produk'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Cart surfaces and checkout selection stay subtle in both themes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => AppColors.setDarkMode(false));

      final product = products.first;
      for (final brightness in [Brightness.light, Brightness.dark]) {
        SharedPreferences.setMockInitialValues({
          'guest_cart': '[{"id":"${product.id}","qty":1}]',
          'shipping_addresses_v1_ravel%40tokokita.id': '[{"label":"Rumah","name":"Pengguna","phone":"08123456789","address":"Jl. Demo No. 1","isPrimary":true}]',
          'primary_shipping_address_ravel%40tokokita.id': 'Jl. Demo No. 1',
        });
        AppColors.setDarkMode(brightness == Brightness.dark);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: ProductDashboard(
              key: ValueKey(brightness),
              userName: 'Pengguna',
              isGuest: false,
            ),
          ),
        );

        await tester.pumpAndSettle();
        await tester.tap(find.text('Keranjang').last);
        await tester.pumpAndSettle();

        final cartCard = tester.widget<Container>(
          find.byKey(ValueKey('cart-item-${product.id}')),
        );
        final cartDecoration = cartCard.decoration! as BoxDecoration;
        expect(cartDecoration.color, AppColors.cardSurface);
        expect(
          cartDecoration.borderRadius,
          BorderRadius.circular(AppRadii.card),
        );
        expect(cartDecoration.border, isNull);
        expect(cartDecoration.boxShadow, isNull);
        final cartCheckoutButton = tester.widget<ElevatedButton>(
          find.byKey(const ValueKey('cart-checkout-button')),
        );
        expect(
          tester
              .getSize(find.byKey(const ValueKey('cart-checkout-button')))
              .height,
          48,
        );
        expect(
          (cartCheckoutButton.style!.shape!.resolve(
            {},
          ) as RoundedRectangleBorder).borderRadius,
          BorderRadius.circular(AppRadii.control),
        );

        await tester.tap(find.text('Checkout (1)'));
        await tester.pumpAndSettle();
        const selectedOptionKey = ValueKey(
          'checkout-payment-option-GoPay / QRIS',
        );
        const unselectedOptionKey = ValueKey(
          'checkout-payment-option-Transfer Bank BCA',
        );
        final unselectedDecoration =
            tester.widget<Ink>(find.byKey(unselectedOptionKey)).decoration!
                as BoxDecoration;
        expect(unselectedDecoration.color, AppColors.background);
        expect(
          unselectedDecoration.borderRadius,
          BorderRadius.circular(AppRadii.card),
        );
        expect(unselectedDecoration.border, isNull);

        final initialSelectedDecoration =
            tester.widget<Ink>(find.byKey(selectedOptionKey)).decoration!
                as BoxDecoration;
        expect(initialSelectedDecoration.color, AppColors.accentSoft);
        expect(initialSelectedDecoration.border, isNotNull);
        final voucherField = find.byType(DropdownButtonFormField<String>);
        expect(voucherField, findsOneWidget);
        expect(
          find.ancestor(
            of: voucherField,
            matching: find.byType(ThemeStableInput),
          ),
          findsOneWidget,
        );
        final voucherDecorator = find.descendant(
          of: voucherField,
          matching: find.byType(InputDecorator),
        );
        final previousVoucherDecorator = tester.element(voucherDecorator);
        final switchedBrightness = brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark;
        AppColors.setDarkMode(switchedBrightness == Brightness.dark);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: switchedBrightness),
            themeAnimationDuration: Duration.zero,
            home: ProductDashboard(
              key: ValueKey(brightness),
              userName: 'Pengguna',
              isGuest: false,
            ),
          ),
        );
        await tester.pump();
        final updatedVoucherDecorator = find.descendant(
          of: find.byType(DropdownButtonFormField<String>),
          matching: find.byType(InputDecorator),
        );
        expect(
          identical(
            previousVoucherDecorator,
            tester.element(updatedVoucherDecorator),
          ),
          isFalse,
        );
        expect(find.text('Tanpa voucher'), findsOneWidget);

        await tester.tap(find.text('Transfer Bank BCA').last);
        await tester.pump();
        final selectedDecoration =
            tester.widget<Ink>(find.byKey(unselectedOptionKey)).decoration!
                as BoxDecoration;
        final selectedBorder = selectedDecoration.border! as Border;
        expect(selectedDecoration.color, AppColors.accentSoft);
        expect(selectedBorder.top.color, AppColors.borderFocused);
        expect(selectedBorder.top.width, 1);

        final continueButton = find.widgetWithText(
          ElevatedButton,
          'Lanjutkan pembayaran',
        );
        expect(tester.getSize(continueButton).height, 48);
        expect(
          (tester
                      .widget<ElevatedButton>(continueButton)
                      .style!
                      .shape!
                      .resolve({})
                  as RoundedRectangleBorder)
              .borderRadius,
          BorderRadius.circular(AppRadii.control),
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Tutup checkout'));
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets('Guest checkout always requires sign-in', (tester) async {
    SharedPreferences.setMockInitialValues({
      'guest_cart': '[{"id":"EL-001","qty":1}]',
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengunjung', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keranjang').last);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('cart-guest-sign-in-card')),
      findsOneWidget,
    );
    final checkoutButton = tester.widget<ElevatedButton>(
      find.byKey(const ValueKey('cart-checkout-button')),
    );
    expect(checkoutButton.onPressed, isNull);
  });

  testWidgets(
    'Cart updates subtotal, retains abandoned checkout, and clears on confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final product = products.first;
      SharedPreferences.setMockInitialValues({
        'guest_cart': '[{"id":"${product.id}","qty":1}]',
        'shipping_addresses_v1_ravel%40tokokita.id': '[{"label":"Rumah","name":"Pengguna","phone":"08123456789","address":"Jl. Demo No. 1","isPrimary":true}]',
        'primary_shipping_address_ravel%40tokokita.id': 'Jl. Demo No. 1',
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: ProductDashboard(userName: 'Pengguna', isGuest: false),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keranjang').last);
      await tester.pumpAndSettle();

      final cartItem = find.byKey(ValueKey('cart-item-${product.id}'));
      expect(
        tester.getRect(cartItem).top,
        closeTo(
          tester.getRect(find.byKey(const ValueKey('cart-items-list'))).top,
          0.1,
        ),
      );
      expect(
        find.descendant(of: cartItem, matching: find.text(product.name)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cartItem, matching: find.text('TokoKita')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: cartItem,
          matching: find.byIcon(Icons.storefront_outlined),
        ),
        findsNothing,
      );
      expect(
        find.byKey(ValueKey('cart-item-remove-${product.id}')),
        findsNothing,
      );
      expect(tester.widget<Text>(find.text('Pilih semua')).style?.fontSize, 14);
      expect(
        tester
            .widget<Text>(find.byKey(ValueKey('cart-stock-${product.id}')))
            .style
            ?.color,
        AppColors.textSecondaryHighContrast,
      );
      final increaseButton = find.byKey(
        ValueKey('cart-item-increase-${product.id}'),
      );
      final decreaseButton = find.byKey(
        ValueKey('cart-item-decrease-${product.id}'),
      );
      const quantityTargetSize = Size(
        AppSpacing.compactTapTarget,
        AppSpacing.compactTapTarget,
      );
      expect(tester.getSize(decreaseButton), quantityTargetSize);
      expect(tester.getSize(increaseButton), quantityTargetSize);
      final quantityControl = tester.widget<Material>(
        find.byKey(ValueKey('cart-quantity-control-${product.id}')),
      );
      expect(quantityControl.color, AppColors.inputSurface);
      expect(
        quantityControl.borderRadius,
        BorderRadius.circular(AppRadii.pill),
      );
      final cartCheckbox = find.byKey(
        ValueKey('cart-item-checkbox-${product.id}'),
      );
      expect(tester.getSize(cartCheckbox), quantityTargetSize);
      expect(
        tester
            .widget<Semantics>(
              find.byKey(
                ValueKey('cart-item-checkbox-semantics-${product.id}'),
              ),
            )
            .properties
            .label,
        contains('Pilih ${product.name}'),
      );
      await tester.tap(increaseButton);
      await tester.pump();
      final quantityText = find.byKey(
        ValueKey('cart-quantity-${product.id}-2'),
      );
      expect(quantityText, findsOneWidget);
      final quantitySwitcher = tester.widget<AnimatedSwitcher>(
        find
            .ancestor(of: quantityText, matching: find.byType(AnimatedSwitcher))
            .first,
      );
      expect(quantitySwitcher.duration, AppMotion.iconInteraction);
      final expectedSubtotal = _formatRupiahForTest(product.price * 2);
      expect(find.text(expectedSubtotal), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('cart-subtotal-price')))
            .data,
        expectedSubtotal,
      );

      await tester.tap(
        find.byKey(ValueKey('cart-item-checkbox-${product.id}')),
      );
      await tester.pump();
      expect(find.text('Rp 0'), findsOneWidget);
      expect(
        tester
            .widget<ElevatedButton>(
              find.byKey(const ValueKey('cart-checkout-button')),
            )
            .onPressed,
        isNull,
      );

      final selectAll = find.byKey(const ValueKey('cart-checkout-select-all'));
      expect(
        tester.getSize(
          find.byKey(const ValueKey('cart-checkout-select-all-control')),
        ),
        const Size(40, 40),
      );
      expect(
        tester
            .widget<Semantics>(
              find.byKey(const ValueKey('cart-checkout-select-all-semantics')),
            )
            .properties
            .label,
        contains('Pilih semua produk'),
      );
      final cartImage = find.descendant(
        of: cartItem,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.semanticLabel == '${product.name}, foto produk',
        ),
      );
      expect(
        tester.getRect(selectAll).left,
        closeTo(tester.getRect(cartImage).left - 12, 0.1),
      );
      await tester.tap(selectAll);
      await tester.pump();
      await tester.tap(find.text('Checkout (1)'));
      await tester.pumpAndSettle();

      expect(find.text('Jl. Demo No. 1').first, findsOneWidget);
      expect(
        find.text('Ongkir simulasi Rp10.000 per pesanan.'),
        findsOneWidget,
      );
      expect(find.textContaining('Saldo: Rp 1.250.000'), findsNothing);

      final continueToPayment = find.text('Lanjutkan pembayaran');
      await tester.ensureVisible(continueToPayment);
      await tester.tap(continueToPayment);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('Mode simulasi:'), findsOneWidget);
      Navigator.of(tester.element(find.textContaining('Mode simulasi:'))).pop();
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: cartItem, matching: find.text(product.name)),
        findsOneWidget,
      );

      await tester.tap(find.text('Checkout (1)'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(continueToPayment);
      await tester.tap(continueToPayment);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump(const Duration(milliseconds: 500));

      final confirmSimulation = find.text('Tandai pembayaran berhasil (demo)');
      await tester.ensureVisible(confirmSimulation);
      await tester.tap(confirmSimulation);
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Pesanan demo berhasil dibuat'), findsOneWidget);
      final savedOrder = OrderStore.orders.firstWhere(
        (order) => order['isLocalOrder'] == true,
      );
      expect(savedOrder['productName'], contains(product.name));
      expect(savedOrder['qty'], 2);
      expect((savedOrder['items'] as List).single['quantity'], 2);
      expect(
        OrderStore.stockFor(product.id, initialStock: product.initialStock),
        product.initialStock - 2,
      );

      await tester.tap(find.text('Kembali ke Beranda'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keranjang').last);
      await tester.pumpAndSettle();
      expect(find.text('Keranjang Anda masih kosong'), findsOneWidget);
    },
  );

  testWidgets('Cart keeps product size and color as separate lines', (
    tester,
  ) async {
    final product = products.firstWhere((product) => product.id == 'PK-010');
    SharedPreferences.setMockInitialValues({
      'guest_cart': jsonEncode([
        {'productId': product.id, 'size': 'S', 'color': 'Hitam', 'qty': 1},
        {'productId': product.id, 'size': 'M', 'color': 'Navy', 'qty': 2},
      ]),
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pembeli', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keranjang').last);
    await tester.pumpAndSettle();

    final firstLine = CartLine(
      productId: product.id,
      size: 'S',
      color: 'Hitam',
    );
    final secondLine = CartLine(
      productId: product.id,
      size: 'M',
      color: 'Navy',
    );
    expect(
      find.byKey(ValueKey('cart-item-${firstLine.displayKey}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('cart-item-${secondLine.displayKey}')),
      findsOneWidget,
    );
    expect(find.text('Ukuran S • Warna Hitam'), findsOneWidget);
    expect(find.text('Ukuran M • Warna Navy'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    final savedCart = jsonDecode(prefs.getString('guest_cart')!);
    expect(savedCart, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Favorite add-to-cart asks for the product variant', (
    tester,
  ) async {
    final product = products.firstWhere((product) => product.id == 'PK-010');
    SharedPreferences.setMockInitialValues({
      'favorite_product_ids_guest': [product.id],
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pembeli', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favorit').last);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('favorite-add-to-cart-${product.id}')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('variant-size-S')));
    await tester.tap(find.byKey(const ValueKey('variant-color-Navy')));
    await tester.tap(find.text('Gunakan varian ini'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.tap(find.text('Keranjang').last);
    await tester.pumpAndSettle();

    final selectedLine = CartLine(
      productId: product.id,
      size: 'S',
      color: 'Navy',
    );
    expect(
      find.byKey(ValueKey('cart-item-${selectedLine.displayKey}')),
      findsOneWidget,
    );
    expect(find.text('Ukuran S • Warna Navy'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cart variant can be changed and persisted', (tester) async {
    final product = products.firstWhere((product) => product.id == 'PK-010');
    final initialLine = CartLine(
      productId: product.id,
      size: 'S',
      color: 'Hitam',
    );
    SharedPreferences.setMockInitialValues({
      'guest_cart': jsonEncode([initialLine.toJson(2)]),
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pembeli', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keranjang').last);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(ValueKey('cart-variant-selector-${initialLine.displayKey}')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('variant-size-M')));
    await tester.tap(find.byKey(const ValueKey('variant-color-Navy')));
    await tester.tap(find.text('Gunakan varian ini'));
    await tester.pumpAndSettle();

    final updatedLine = CartLine(
      productId: product.id,
      size: 'M',
      color: 'Navy',
    );
    expect(
      find.byKey(ValueKey('cart-item-${initialLine.displayKey}')),
      findsNothing,
    );
    expect(
      find.byKey(ValueKey('cart-item-${updatedLine.displayKey}')),
      findsOneWidget,
    );
    expect(find.text('Ukuran M • Warna Navy'), findsOneWidget);
    expect(
      tester
          .widget<Checkbox>(
            find.byKey(
              ValueKey('cart-item-checkbox-${updatedLine.displayKey}'),
            ),
          )
          .value,
      isTrue,
    );

    final prefs = await SharedPreferences.getInstance();
    final savedCart = jsonDecode(prefs.getString('guest_cart')!) as List;
    expect(savedCart, hasLength(1));
    expect(savedCart.single['size'], 'M');
    expect(savedCart.single['color'], 'Navy');
    expect(savedCart.single['qty'], 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Checkout persists each selected variant into the order', (
    tester,
  ) async {
    final product = products.firstWhere((product) => product.id == 'PK-010');
    SharedPreferences.setMockInitialValues({
      'cart_v1_buyer%40example.test': jsonEncode([
        {'productId': product.id, 'size': 'S', 'color': 'Hitam', 'qty': 1},
      ]),
      'guest_cart': jsonEncode([
        {'productId': product.id, 'size': 'M', 'color': 'Navy', 'qty': 2},
      ]),
      'shipping_addresses_v1_buyer%40example.test': jsonEncode([
        {
          'label': 'Rumah',
          'name': 'Pembeli',
          'phone': '08123456789',
          'address': 'Jl. Demo No. 1',
          'isPrimary': true,
        },
      ]),
      'primary_shipping_address_buyer%40example.test': 'Jl. Demo No. 1',
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(
          userName: 'Pembeli',
          userEmail: 'buyer@example.test',
          isGuest: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('guest_cart'), isNull);
    expect(
      jsonDecode(prefs.getString('cart_v1_buyer%40example.test')!),
      hasLength(2),
    );
    await tester.tap(find.text('Keranjang').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Checkout (2)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lanjutkan pembayaran'));
    await tester.tap(find.text('Lanjutkan pembayaran'));
    await tester.pumpAndSettle();

    final order = OrderStore.orders.single;
    final items = order['items'] as List;
    expect(items, hasLength(2));
    expect(items.map((item) => '${item['size']}/${item['color']}'), [
      'S/Hitam',
      'M/Navy',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cart select-all and sign-in have no orange press overlay', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final product = products.first;
    SharedPreferences.setMockInitialValues({
      'guest_cart': '[{"id":"${product.id}","qty":1}]',
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keranjang').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cart-edit-toggle')));
    await tester.pumpAndSettle();

    final guestCartCard = tester.widget<Material>(
      find.byKey(const ValueKey('cart-guest-sign-in-card')),
    );
    expect(guestCartCard.color, AppColors.cardSurface);
    expect(guestCartCard.borderRadius, BorderRadius.circular(AppRadii.card));
    expect(
      tester
          .widget<Semantics>(
            find.byKey(ValueKey('cart-item-checkbox-semantics-${product.id}')),
          )
          .properties
          .label,
      contains('Pilih ${product.name}'),
    );
    expect(
      tester
          .widget<Semantics>(
            find.byKey(const ValueKey('cart-select-all-semantics')),
          )
          .properties
          .label,
      contains('Pilih semua produk'),
    );

    for (final checkboxKey in [
      const ValueKey('cart-select-all'),
      ValueKey('cart-item-checkbox-${product.id}'),
    ]) {
      final checkbox = tester.widget<Checkbox>(find.byKey(checkboxKey));
      expect(checkbox.activeColor, AppColors.primary);
      expect(
        checkbox.fillColor!.resolve({WidgetState.selected}),
        AppColors.primary,
      );
      expect(checkbox.checkColor, AppColors.primaryForeground);
      expect(
        checkbox.overlayColor?.resolve({WidgetState.pressed}),
        AppColors.textPrimary.withValues(alpha: 0.06),
      );
    }

    final selectAll = find.byKey(const ValueKey('cart-select-all'));
    if (tester.widget<Checkbox>(selectAll).value != true) {
      await tester.tap(selectAll);
      await tester.pump();
    }
    final selectionToolbarRect = tester.getRect(
      find.byKey(const ValueKey('cart-selection-toolbar')),
    );
    final expectedControlCenterY = selectionToolbarRect.center.dy;
    expect(
      tester.getCenter(selectAll).dy,
      closeTo(expectedControlCenterY, 0.1),
    );
    expect(
      tester.getCenter(find.text('1 produk dipilih')).dy,
      closeTo(expectedControlCenterY, 0.1),
    );
    expect(
      tester.getCenter(find.byKey(const ValueKey('cart-delete-selected'))).dy,
      closeTo(expectedControlCenterY, 0.1),
    );

    final signIn = find.widgetWithText(TextButton, 'Masuk');
    final signInOverlay = tester
        .widget<TextButton>(signIn)
        .style
        ?.overlayColor
        ?.resolve({WidgetState.pressed});
    expect(signInOverlay?.a, greaterThan(0));
    expect(signInOverlay?.a, lessThanOrEqualTo(0.11));
    expect(
      signInOverlay?.withValues(alpha: 1),
      AppColors.textPrimary.withValues(alpha: 1),
    );
    await tester.tap(signIn);
    await tester.pumpAndSettle();
    final signInCta = tester.widget<ElevatedButton>(
      find.byKey(const ValueKey('auth-gate-primary-cta')),
    );
    final ctaOverlay = signInCta.style?.overlayColor?.resolve({
      WidgetState.pressed,
    });
    expect(ctaOverlay?.a, greaterThan(0));
    expect(ctaOverlay?.a, lessThanOrEqualTo(0.11));
    expect(
      ctaOverlay?.withValues(alpha: 1),
      AppColors.textPrimary.withValues(alpha: 1),
    );
  });

  testWidgets('Empty search results can reset the home filters', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();

    final searchField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.hintText == 'Cari produk',
    );
    await tester.enterText(searchField, 'tidak-ada-123');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Produk tidak ditemukan'));

    expect(find.text('Produk tidak ditemukan'), findsOneWidget);
    await tester.tap(find.text('Hapus filter'));
    await tester.pumpAndSettle();

    expect(find.text('Produk tidak ditemukan'), findsNothing);
  });

  testWidgets('Home filters by minimum rating and can reset', (tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();

    final electronicsCategory = find.byKey(
      const ValueKey('category-chip-Elektronik'),
    );
    await tester.ensureVisible(electronicsCategory);
    await tester.tap(electronicsCategory);
    await tester.pumpAndSettle();

    final filterButton = find.byKey(const ValueKey('home-filter-button'));
    expect(tester.getSize(filterButton).height, AppSpacing.ctaHeight);
    expect(tester.getSize(filterButton).width, greaterThan(70));
    expect(find.text('Filter'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('home-sort-button'))).height,
      AppSpacing.ctaHeight,
    );
    await tester.tap(filterButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-rating-filter-4.9')));
    await tester.tap(find.text('Terapkan filter'));
    await tester.pumpAndSettle();

    final countLabel = find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          (widget.data?.endsWith(' produk • Rekomendasi') ?? false),
    );
    final filteredCount = tester.widget<Text>(countLabel).data!;
    final expectedCount = products
        .where(
          (product) =>
              product.category == 'Elektronik' &&
              OrderStore.averageRatingForProduct(
                    product.id,
                    catalogRating: product.rating,
                    catalogReviewCount: product.reviewCount,
                  ) >=
                  4.9,
        )
        .length;
    expect(expectedCount, greaterThan(0));
    expect(expectedCount, lessThan(products.length));
    expect(filteredCount, startsWith('$expectedCount produk'));

    await tester.tap(find.byKey(const ValueKey('home-filter-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Atur ulang'));
    await tester.tap(find.text('Terapkan filter'));
    await tester.pumpAndSettle();

    expect(find.text('Filter produk'), findsNothing);
    expect(tester.widget<Text>(countLabel).data, '30 produk • Rekomendasi');
    final allCategoriesChip = find.byKey(const ValueKey('category-chip-Semua'));
    expect(
      tester.getSemantics(allCategoriesChip).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Promo artwork fills its responsive frame without overlays', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();

    final controller = tester
        .widget<PageView>(find.byType(PageView).first)
        .controller!;
    final bannerSize = tester.getSize(find.byType(PageView).first);
    expect(bannerSize.width, closeTo(320 - 32, 0.01));
    expect(bannerSize.width / bannerSize.height, closeTo(1119 / 488, 0.01));

    const expectedImages = [
      'assets/images/1212-elektronik.svg',
      'assets/images/natal-hadiah.svg',
      'assets/images/natal-aksesoris.svg',
      'assets/images/tahun-baru.svg',
      'assets/images/1212-pakaian.svg',
    ];
    for (var index = 0; index < 5; index++) {
      controller.jumpToPage(index);
      await tester.pumpAndSettle();
      final image = tester.widget<SvgPicture>(
        find.byKey(ValueKey('promo-image-$index')),
      );
      expect(
        (image.bytesLoader as SvgAssetLoader).assetName,
        expectedImages[index],
      );
      expect(image.alignment, Alignment.center);
      expect(image.fit, BoxFit.cover);
      expect(find.byKey(ValueKey('promo-headline-$index')), findsNothing);
      expect(find.byKey(ValueKey('promo-gradient-$index')), findsNothing);
      expect(find.byKey(ValueKey('promo-cta-$index')), findsNothing);
    }
  });

  testWidgets('Fifth promo artwork opens its matching voucher detail', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();

    final controller = tester
        .widget<PageView>(find.byType(PageView).first)
        .controller!;
    controller.jumpToPage(4);
    await tester.pumpAndSettle();

    final image = tester.widget<SvgPicture>(
      find.byKey(const ValueKey('promo-image-4')),
    );
    expect(
      (image.bytesLoader as SvgAssetLoader).assetName,
      'assets/images/1212-pakaian.svg',
    );
    await tester.tap(find.byKey(const ValueKey('promo-image-4')));
    await tester.pumpAndSettle();
    expect(find.text('SUPERBRANDDEAL'), findsOneWidget);
  });

  testWidgets('Promo banners use the replacement artwork without overlays', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();

    final controller = tester
        .widget<PageView>(find.byType(PageView).first)
        .controller!;
    const expectedImages = [
      'assets/images/1212-elektronik.svg',
      'assets/images/natal-hadiah.svg',
      'assets/images/natal-aksesoris.svg',
      'assets/images/tahun-baru.svg',
      'assets/images/1212-pakaian.svg',
    ];

    for (var index = 0; index < expectedImages.length; index++) {
      controller.jumpToPage(index);
      await tester.pumpAndSettle();

      final image = tester.widget<SvgPicture>(
        find.byKey(ValueKey('promo-image-$index')),
      );
      expect(
        (image.bytesLoader as SvgAssetLoader).assetName,
        expectedImages[index],
      );
      expect(image.alignment, Alignment.center);
      expect(image.fit, BoxFit.cover);
      expect(image.semanticsLabel, isNotEmpty);
      expect(find.byKey(ValueKey('promo-headline-$index')), findsNothing);
      expect(find.byKey(ValueKey('promo-gradient-$index')), findsNothing);
      expect(find.byKey(ValueKey('promo-cta-$index')), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Promo carousel advances automatically and supports swiping', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();

    final controller = tester
        .widget<PageView>(find.byType(PageView).first)
        .controller!;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(controller.page, closeTo(1, 0.01));

    await tester.drag(find.byType(PageView).first, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(controller.page, closeTo(2, 0.01));
  });

  testWidgets('Promo autoplay pauses when reduced motion is enabled', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: ProductDashboard(userName: 'Pengguna', isGuest: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final controller = tester
        .widget<PageView>(find.byType(PageView).first)
        .controller!;

    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    expect(controller.page, closeTo(0, 0.01));
  });

  testWidgets('Promo autoplay pauses while its route is covered', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ProductDashboard(userName: 'Pengguna', isGuest: true),
      ),
    );
    await tester.pumpAndSettle();
    final controller = tester
        .widget<PageView>(find.byType(PageView).first)
        .controller!;

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Route di atas dashboard')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));

    navigator.pop();
    await tester.pumpAndSettle();

    expect(controller.page, closeTo(0, 0.01));
  });

  testWidgets(
    'Discount labels and crossed-out prices stay legible in both themes',
    (tester) async {
      final discountedProduct = products.firstWhere(
        (product) => product.id == 'PK-002',
      );
      tester.view.physicalSize = const Size(400, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => AppColors.setDarkMode(false));

      for (final brightness in [Brightness.light, Brightness.dark]) {
        AppColors.setDarkMode(brightness == Brightness.dark);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 180,
                  child: ProductCardGrid(
                    product: discountedProduct,
                    onTap: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final card = tester.widget<Ink>(
          find.byKey(ValueKey('product-card-${discountedProduct.id}')),
        );
        final decoration = card.decoration! as BoxDecoration;
        expect(decoration.color, AppColors.cardSurface);
        expect(decoration.borderRadius, BorderRadius.circular(AppRadii.card));
        expect(decoration.border, isNull);
        expect(decoration.boxShadow, isNull);

        final discountLabel = tester.widget<Text>(
          find.text('Hemat ${discountedProduct.discountPercentage}%'),
        );
        expect(discountLabel.style?.color, Colors.white);
        final discountBadge = tester.widget<Container>(
          find
              .ancestor(
                of: find.text('Hemat ${discountedProduct.discountPercentage}%'),
                matching: find.byType(Container),
              )
              .first,
        );
        final discountBadgeDecoration =
            discountBadge.decoration! as BoxDecoration;
        expect(
          discountBadgeDecoration.borderRadius,
          BorderRadius.circular(AppRadii.badge),
        );
        final originalPrice = tester.widget<Text>(
          find.descendant(
            of: find.byKey(ValueKey('product-card-${discountedProduct.id}')),
            matching: find.text(discountedProduct.formattedOriginalPrice!),
          ),
        );
        expect(originalPrice.style?.decoration, TextDecoration.lineThrough);
        expect(
          originalPrice.style?.decorationColor,
          AppColors.textSecondaryHighContrast,
        );
        expect(originalPrice.style?.decorationThickness, 0.6);
        expect(originalPrice.style?.fontSize, 11);
        final coupon = find.byKey(
          ValueKey('product-discount-coupon-${discountedProduct.id}'),
        );
        expect(
          find.descendant(
            of: coupon,
            matching: find.byIcon(Icons.confirmation_number_rounded),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: coupon,
            matching: find.byIcon(Icons.check_rounded),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );
}
