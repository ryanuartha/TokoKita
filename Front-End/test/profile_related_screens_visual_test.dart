import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tokokita/screens/account_settings_screen.dart';
import 'package:tokokita/screens/address_management_screen.dart';
import 'package:tokokita/screens/help_center_screen.dart';
import 'package:tokokita/screens/notification_screen.dart';
import 'package:tokokita/screens/order_history_screen.dart';
import 'package:tokokita/screens/order_tracking_screen.dart';
import 'package:tokokita/screens/payment_methods_screen.dart';
import 'package:tokokita/screens/product_dashboard.dart';
import 'package:tokokita/screens/register_screen.dart';
import 'package:tokokita/screens/welcome_screen.dart';
import 'package:tokokita/theme/app_colors.dart';
import 'package:tokokita/theme/app_radii.dart';
import 'package:tokokita/theme/app_spacing.dart';
import 'package:tokokita/theme/app_theme.dart';
import 'package:tokokita/widgets/app_back_button.dart';
import 'package:tokokita/widgets/auth_background.dart';

void main() {
  testWidgets('Brand logos follow the app palette in both themes', (
    tester,
  ) async {
    _setSmallScreen(tester);
    addTearDown(() => AppColors.setDarkMode(false));

    for (final brightness in [Brightness.light, Brightness.dark]) {
      SharedPreferences.setMockInitialValues({});
      AppColors.setDarkMode(brightness == Brightness.dark);
      await _pumpInTheme(tester, brightness, const WelcomeScreen());
      _expectAuthLogosUsePrimary(tester);

      await _pumpInTheme(tester, brightness, const RegisterScreen());
      _expectAuthLogosUsePrimary(tester);

      await _pumpInTheme(
        tester,
        brightness,
        const ProductDashboard(userName: 'Pengguna', isGuest: true),
      );
      final homeLogo = tester.widget<Image>(
        find.byKey(const ValueKey('home-brand-logo')),
      );
      expect(homeLogo.color, AppColors.appBarForeground);
      expect(homeLogo.colorBlendMode, BlendMode.srcIn);
    }
  });

  testWidgets('Guest access sheet follows shared card and CTA tokens', (
    tester,
  ) async {
    _setSmallScreen(tester);
    addTearDown(() => AppColors.setDarkMode(false));

    for (final brightness in [Brightness.light, Brightness.dark]) {
      SharedPreferences.setMockInitialValues({});
      await _pumpInTheme(
        tester,
        brightness,
        const ProductDashboard(userName: 'Pengguna', isGuest: true),
      );
      final guestProfileCard = tester.widget<Container>(
        find.byKey(const ValueKey('profile-guest-card')),
      );
      final guestProfileDecoration =
          guestProfileCard.decoration! as BoxDecoration;
      expect(guestProfileDecoration.color, AppColors.cardSurface);
      expect(
        guestProfileDecoration.borderRadius,
        BorderRadius.circular(AppRadii.featuredCard),
      );
      expect(guestProfileDecoration.border, isNull);
      expect(guestProfileDecoration.boxShadow, isNull);
      await tester.tap(find.text('Profil').last);
      await tester.pumpAndSettle();

      final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet).last);
      expect(sheet.elevation, 0);
      expect(
        (sheet.shape! as RoundedRectangleBorder).borderRadius,
        const BorderRadius.vertical(top: Radius.circular(AppRadii.modal)),
      );

      final primaryCta = find.byKey(const ValueKey('auth-gate-primary-cta'));
      final button = tester.widget<ElevatedButton>(primaryCta);
      expect(tester.getSize(primaryCta).height, 48);
      expect(
        (button.style!.shape!.resolve(
          {},
        ) as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(AppRadii.control),
      );
      expect(button.style!.elevation!.resolve({}), 0);
      expect(
        tester.getSize(find.widgetWithText(TextButton, 'Nanti saja')).height,
        48,
      );

      await tester.tap(find.text('Nanti saja'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Order and payment cards stay restrained in both themes', (
    tester,
  ) async {
    _setSmallScreen(tester);
    addTearDown(() => AppColors.setDarkMode(false));

    for (final brightness in [Brightness.light, Brightness.dark]) {
      SharedPreferences.setMockInitialValues({});
      await _pumpInTheme(tester, brightness, const OrderHistoryScreen());
      expect(
        tester
            .getSize(find.byKey(const ValueKey('order-history-filter-bar')))
            .height,
        48,
      );
      expect(
        find.text('Belum ada pesanan dengan status "Semua".'),
        findsOneWidget,
      );

      await _pumpInTheme(
        tester,
        brightness,
        const OrderTrackingScreen(
          orderId: 'TK-98234',
          productName: 'Smartphone Nova X Pro 5G',
          totalPrice: 'Rp 3.499.000',
          status: 'Sedang Dikirim',
          imageAsset: 'assets/images/el_001.jpg',
          date: '24 Feb 2025',
        ),
      );
      _expectStandardAppBarBackButton(tester);
      for (final key in const [
        ValueKey('tracking-order-summary-card'),
        ValueKey('tracking-address-card'),
        ValueKey('tracking-timeline-card'),
      ]) {
        _expectFlatCard(tester, key);
      }

      await _pumpInTheme(tester, brightness, const PaymentMethodsScreen());
      _expectStandardAppBarBackButton(tester);
      for (var index = 0; index < 4; index++) {
        final decoration =
            tester
                    .widget<Ink>(find.byKey(ValueKey('payment-method-$index')))
                    .decoration!
                as BoxDecoration;
        expect(decoration.borderRadius, BorderRadius.circular(AppRadii.card));
        expect(decoration.boxShadow, isNull);
        if (index == 0) {
          expect(
            (decoration.border! as Border).top.color,
            AppColors.borderFocused,
          );
          expect((decoration.border! as Border).top.width, 1);
        } else {
          expect(decoration.border, isNull);
        }
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'Address, account, help and notification controls are consistent',
    (tester) async {
      _setSmallScreen(tester);
      addTearDown(() => AppColors.setDarkMode(false));

      for (final brightness in [Brightness.light, Brightness.dark]) {
        SharedPreferences.setMockInitialValues({});
        await _pumpInTheme(tester, brightness, const AddressManagementScreen());
        _expectStandardAppBarBackButton(tester);
        _expectFlatCard(tester, const ValueKey('address-empty-state'));
        expect(
          tester.getSize(find.byKey(const ValueKey('address-add-cta'))).height,
          48,
        );
        await tester.tap(find.byKey(const ValueKey('address-add-cta')));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNWidgets(5));
        final addressField = tester.widget<TextField>(
          find.byType(TextField).first,
        );
        expect(
          (addressField.decoration!.border! as OutlineInputBorder).borderRadius,
          BorderRadius.circular(AppRadii.control),
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('address-save-cta'))).height,
          48,
        );
        Navigator.of(
          tester.element(find.byKey(const ValueKey('address-save-cta'))),
        ).pop();
        await tester.pumpAndSettle();

        SharedPreferences.setMockInitialValues({});
        await _pumpInTheme(tester, brightness, const AccountSettingsScreen());
        _expectStandardAppBarBackButton(tester);
        _expectFlatCard(tester, const ValueKey('account-settings-card'));
        final accountField = tester.widget<TextField>(
          find.byType(TextField).first,
        );
        expect(
          (accountField.decoration!.enabledBorder! as OutlineInputBorder)
              .borderRadius,
          BorderRadius.circular(AppRadii.control),
        );
        expect(
          tester
              .getSize(find.byKey(const ValueKey('account-settings-save-cta')))
              .height,
          48,
        );

        await _pumpInTheme(tester, brightness, const HelpCenterScreen());
        _expectStandardAppBarBackButton(tester);
        _expectFlatCard(tester, const ValueKey('help-contact-card'));
        _expectFlatCard(tester, const ValueKey('help-faq-0'));

        await _pumpInTheme(
          tester,
          brightness,
          const NotificationScreen(orders: []),
        );
        _expectStandardAppBarBackButton(tester);
        expect(find.text('Belum ada pembaruan'), findsOneWidget);
        expect(find.byKey(const ValueKey('empty-state-action')), findsNothing);
        expect(find.byKey(const ValueKey('empty-state-icon')), findsNothing);
        expect(
          tester
              .widget<Text>(
                find.text(
                  'Informasi terbaru tentang pesanan Anda akan muncul di sini.',
                ),
              )
              .style
              ?.color,
          AppColors.textSecondaryHighContrast,
        );
        expect(tester.takeException(), isNull);

        await _pumpInTheme(
          tester,
          brightness,
          const NotificationScreen(
            orders: [
              {
                'orderId': 'TK-1',
                'productName': 'Produk Demo',
                'statusHistory': [
                  {
                    'status': 'Pesanan diproses',
                    'timestamp': '2026-12-07T00:00:00',
                  },
                ],
              },
            ],
          ),
        );
        expect(
          tester.widget<Text>(find.text('Notifikasi')).style?.color,
          AppColors.appBarForeground,
        );
        expect(
          tester
              .widget<Icon>(find.byIcon(Icons.notifications_active_outlined))
              .color,
          AppColors.primary,
        );
        expect(
          tester
              .widget<Text>(find.text('Pesanan #TK-1 • Produk Demo'))
              .style
              ?.color,
          AppColors.textSecondaryHighContrast,
        );
        expect(
          tester.widget<Text>(find.text('07/12/2026 • 00:00')).style?.color,
          AppColors.textSecondaryHighContrast,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Login and registration forms keep common sizing in both themes',
    (tester) async {
      _setSmallScreen(tester);
      addTearDown(() => AppColors.setDarkMode(false));

      for (final brightness in [Brightness.light, Brightness.dark]) {
        await _pumpInTheme(tester, brightness, const WelcomeScreen());
        _expectAuthCard(tester);
        expect(
          tester.getRect(find.byKey(const ValueKey('auth-card'))).left,
          AppSpacing.screenPadding,
        );
        expect(
          tester.getRect(find.byKey(const ValueKey('auth-card'))).right,
          320 - AppSpacing.screenPadding,
        );
        final loginCloseButton = find.byKey(
          const ValueKey('login-close-button'),
        );
        expect(tester.getSize(loginCloseButton), const Size(48, 48));
        expect(tester.getRect(loginCloseButton).right, 316);
        expect(tester.getRect(loginCloseButton).top, 8);
        expect(
          find.descendant(
            of: loginCloseButton,
            matching: find.byIcon(Icons.close),
          ),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.arrow_back), findsNothing);
        expect(
          tester.getRect(find.byKey(const ValueKey('auth-card'))).top -
              tester.getRect(find.byType(AuthHeader)).bottom,
          AppSpacing.largeSpacing,
        );
        expect(
          tester.getRect(find.text('Kata Sandi').first).top -
              tester.getRect(find.byType(TextFormField).first).bottom,
          AppSpacing.itemSpacing,
        );
        _expectAuthFooterSpacing(tester, 'Belum punya akun? ', 'Daftar');
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, 'Daftar'))
              .style
              ?.tapTargetSize,
          MaterialTapTargetSize.shrinkWrap,
        );
        final loginField = tester.widget<InputDecorator>(
          find.byType(InputDecorator).first,
        );
        expect(
          (loginField.decoration.enabledBorder! as OutlineInputBorder)
              .borderRadius,
          BorderRadius.circular(AppRadii.control),
        );
        expect(
          (loginField.decoration.enabledBorder! as OutlineInputBorder)
              .borderSide
              .width,
          1,
        );
        expect(
          (loginField.decoration.focusedBorder! as OutlineInputBorder)
              .borderSide
              .width,
          1,
        );
        expect(
          (loginField.decoration.focusedBorder! as OutlineInputBorder)
              .borderSide
              .color,
          AppColors.borderFocused,
        );
        expect(
          loginField.decoration.hintStyle?.color,
          AppColors.textSecondaryHighContrast,
        );
        expect(
          tester
              .widget<Text>(
                find.text(
                  'Masuk untuk melanjutkan belanja dan melihat pesanan Anda.',
                ),
              )
              .style
              ?.color,
          AppColors.textSecondaryHighContrast,
        );
        _expectAuthCta(tester);
        expect(
          tester
              .getSize(find.widgetWithText(TextButton, 'Lupa kata sandi?'))
              .height,
          48,
        );

        await tester.tap(find.byKey(const ValueKey('auth-primary-cta')));
        await tester.pumpAndSettle();
        final loginDecorations = tester
            .widgetList<InputDecorator>(find.byType(InputDecorator))
            .map((field) => field.decoration)
            .toList();
        expect(loginDecorations, hasLength(2));
        expect(
          loginDecorations.first.errorStyle?.color,
          AppColors.errorTextHighContrast,
        );
        expect(loginDecorations.map((decoration) => decoration.hintText), [
          'Masukkan email Anda.',
          'Masukkan kata sandi Anda.',
        ]);
        for (final decoration in loginDecorations) {
          expect(
            (decoration.enabledBorder! as OutlineInputBorder).borderSide.color,
            AppColors.borderError,
          );
          expect(
            (decoration.focusedBorder! as OutlineInputBorder).borderSide.color,
            AppColors.borderError,
          );
          expect(
            (decoration.focusedErrorBorder! as OutlineInputBorder)
                .borderSide
                .color,
            AppColors.borderError,
          );
        }
        await tester.tap(find.byType(TextFormField).first);
        await tester.pumpAndSettle();
        final loginDecorationsAfterTap = tester
            .widgetList<InputDecorator>(find.byType(InputDecorator))
            .map((field) => field.decoration)
            .toList();
        expect(loginDecorationsAfterTap[0].hintText, 'nama@domain.com');
        expect(loginDecorationsAfterTap[1].hintText, 'Masukkan kata sandi');
        expect(
          (loginDecorationsAfterTap[0].enabledBorder! as OutlineInputBorder)
              .borderSide
              .color,
          AppColors.border,
        );
        tester.testTextInput.hide();
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).first, 'ravel@');
        await tester.tap(find.byKey(const ValueKey('auth-primary-cta')));
        await tester.pumpAndSettle();
        var loginDecorationsAfterInvalidEmail = tester
            .widgetList<InputDecorator>(find.byType(InputDecorator))
            .map((field) => field.decoration)
            .toList();
        expect(
          loginDecorationsAfterInvalidEmail[0].errorText,
          'Periksa kembali alamat email Anda.',
        );
        expect(
          loginDecorationsAfterInvalidEmail[1].hintText,
          'Masukkan kata sandi Anda.',
        );
        await tester.enterText(
          find.byType(TextFormField).first,
          'ravel@example.com',
        );
        await tester.enterText(find.byType(TextFormField).at(1), '123');
        await tester.tap(find.byKey(const ValueKey('auth-primary-cta')));
        await tester.pumpAndSettle();
        loginDecorationsAfterInvalidEmail = tester
            .widgetList<InputDecorator>(find.byType(InputDecorator))
            .map((field) => field.decoration)
            .toList();
        expect(loginDecorationsAfterInvalidEmail[0].errorText, isNull);
        expect(
          loginDecorationsAfterInvalidEmail[1].errorText,
          'Kata sandi harus terdiri dari minimal 6 karakter.',
        );
        tester.testTextInput.hide();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Lupa kata sandi?'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('forgot-password-dialog')),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'mengirim tautan untuk mengatur ulang kata sandi',
          ),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const ValueKey('password-reset-email')),
          'alamat-tidak-valid',
        );
        await tester.tap(find.byKey(const ValueKey('password-reset-cta')));
        await tester.pumpAndSettle();
        expect(find.text('Masukkan email yang valid.'), findsOneWidget);

        await _pumpInTheme(tester, brightness, const RegisterScreen());
        _expectAuthCard(tester);
        expect(
          tester.getRect(find.byKey(const ValueKey('auth-card'))).left,
          AppSpacing.screenPadding,
        );
        expect(
          tester.getRect(find.byKey(const ValueKey('auth-card'))).right,
          320 - AppSpacing.screenPadding,
        );
        final backButton = find.byKey(const ValueKey('register-back-button'));
        expect(tester.getSize(backButton), const Size(48, 48));
        expect(tester.getRect(backButton).left, 4);
        expect(tester.getRect(backButton).top, 8);
        expect(
          find.descendant(
            of: backButton,
            matching: find.byIcon(Icons.arrow_back),
          ),
          findsOneWidget,
        );
        expect(
          tester.widget<Checkbox>(find.byType(Checkbox)).checkColor,
          AppColors.primaryForeground,
        );
        expect(
          tester.getRect(find.byKey(const ValueKey('auth-card'))).top -
              tester.getRect(find.byType(AuthHeader)).bottom,
          AppSpacing.largeSpacing,
        );
        expect(
          tester.getRect(find.text('Email').first).top -
              tester.getRect(find.byType(TextFormField).first).bottom,
          AppSpacing.itemSpacing,
        );
        _expectAuthFooterSpacing(tester, 'Sudah punya akun? ', 'Masuk');
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, 'Masuk'))
              .style
              ?.tapTargetSize,
          MaterialTapTargetSize.shrinkWrap,
        );
        final termsButton = find.byType(TextButton).first;
        expect(tester.getSize(termsButton).height, greaterThanOrEqualTo(48));
        final registerCtaFinder = find.byKey(
          const ValueKey('auth-primary-cta'),
        );
        await tester.ensureVisible(registerCtaFinder);
        await tester.tap(registerCtaFinder);
        await tester.pumpAndSettle();
        final registerDecorations = tester
            .widgetList<InputDecorator>(find.byType(InputDecorator))
            .map((field) => field.decoration)
            .toList();
        expect(registerDecorations, hasLength(4));
        expect(registerDecorations.map((decoration) => decoration.hintText), [
          'Masukkan nama lengkap Anda.',
          'Masukkan email Anda.',
          'Masukkan kata sandi Anda.',
          'Ulangi kata sandi Anda.',
        ]);
        for (final decoration in registerDecorations) {
          expect(
            (decoration.enabledBorder! as OutlineInputBorder).borderSide.color,
            AppColors.borderError,
          );
          expect(
            (decoration.focusedBorder! as OutlineInputBorder).borderSide.color,
            AppColors.borderError,
          );
          expect(
            (decoration.focusedErrorBorder! as OutlineInputBorder)
                .borderSide
                .color,
            AppColors.borderError,
          );
        }
        await tester.ensureVisible(find.byType(TextFormField).first);
        await tester.tap(find.byType(TextFormField).first);
        await tester.pumpAndSettle();
        final registerDecorationsAfterTap = tester
            .widgetList<InputDecorator>(find.byType(InputDecorator))
            .map((field) => field.decoration)
            .toList();
        expect(registerDecorationsAfterTap[0].hintText, 'Nama lengkap Anda');
        expect(
          registerDecorationsAfterTap.map((decoration) => decoration.hintText),
          [
            'Nama lengkap Anda',
            'nama@domain.com',
            'Minimal 6 karakter',
            'Ulangi kata sandi',
          ],
        );
        expect(
          (registerDecorationsAfterTap[0].enabledBorder! as OutlineInputBorder)
              .borderSide
              .color,
          AppColors.border,
        );
        tester.testTextInput.hide();
        await tester.pumpAndSettle();
        final registerCta = tester.widget<Ink>(registerCtaFinder);
        final registerDecoration = registerCta.decoration! as BoxDecoration;
        expect(registerDecoration.color, AppColors.primaryActionSurface);
        expect(registerDecoration.border, isNull);
        expect(
          registerDecoration.borderRadius,
          BorderRadius.circular(AppRadii.control),
        );
        expect(tester.getSize(registerCtaFinder).height, 48);
        expect(
          tester.getSize(find.widgetWithText(TextButton, 'Masuk')).height,
          48,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('Auth controls have no orange pressed overlay', (tester) async {
    _setSmallScreen(tester);
    addTearDown(() => AppColors.setDarkMode(false));

    for (final brightness in [Brightness.light, Brightness.dark]) {
      AppColors.setDarkMode(brightness == Brightness.dark);
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('welcome-${brightness.name}'),
          theme: brightness == Brightness.light
              ? AppTheme.lightTheme
              : AppTheme.darkTheme,
          home: const WelcomeScreen(),
        ),
      );
      await tester.pumpAndSettle();
      final loginVisibilityToggle = find.byTooltip('Tampilkan kata sandi');
      expect(loginVisibilityToggle, findsOneWidget);
      expect(
        tester
            .widget<Material>(
              find.byKey(const ValueKey('auth-input-suffix-material')),
            )
            .type,
        MaterialType.transparency,
      );
      await tester.tap(loginVisibilityToggle);
      await tester.pump();
      expect(find.byTooltip('Sembunyikan kata sandi'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byType(TextFormField).at(1),
                matching: find.byType(TextField),
              ),
            )
            .obscureText,
        isFalse,
      );
      await tester.tap(find.byTooltip('Sembunyikan kata sandi'));
      await tester.pump();
      expect(find.byTooltip('Tampilkan kata sandi'), findsOneWidget);

      for (final button in tester.widgetList<TextButton>(
        find.byType(TextButton),
      )) {
        final overlay = button.style?.overlayColor?.resolve({
          WidgetState.pressed,
        });
        expect(overlay?.a, greaterThan(0));
        expect(overlay?.a, lessThanOrEqualTo(0.11));
        expect(
          overlay?.withValues(alpha: 1),
          AppColors.textPrimary.withValues(alpha: 1),
        );
      }
      for (final button in tester.widgetList<IconButton>(
        find.byType(IconButton),
      )) {
        final themeStyle = IconButtonTheme.of(
          tester.element(find.byWidget(button)),
        ).style;
        final overlay = (button.style ?? themeStyle)?.overlayColor?.resolve({
          WidgetState.pressed,
        });
        expect(overlay?.a, greaterThan(0));
        expect(overlay?.a, lessThanOrEqualTo(0.11));
        expect(
          overlay?.withValues(alpha: 1),
          AppColors.textPrimary.withValues(alpha: 1),
        );
      }
      final loginTarget = tester.widget<InkWell>(
        find.ancestor(
          of: find.byKey(const ValueKey('auth-primary-cta')),
          matching: find.byType(InkWell),
        ),
      );
      expect(loginTarget.splashFactory, isNot(NoSplash.splashFactory));
      expect(loginTarget.overlayColor?.resolve({WidgetState.pressed}), isNull);

      AppColors.setDarkMode(brightness == Brightness.dark);
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('register-${brightness.name}'),
          theme: brightness == Brightness.light
              ? AppTheme.lightTheme
              : AppTheme.darkTheme,
          home: const RegisterScreen(),
        ),
      );
      await tester.pumpAndSettle();
      final registerVisibilityToggle = find.byTooltip('Tampilkan kata sandi');
      expect(registerVisibilityToggle, findsOneWidget);
      expect(
        tester
            .widget<Material>(
              find.byKey(const ValueKey('auth-input-suffix-material')),
            )
            .type,
        MaterialType.transparency,
      );
      await tester.tap(registerVisibilityToggle);
      await tester.pump();
      for (final index in [2, 3]) {
        expect(
          tester
              .widget<TextField>(
                find.descendant(
                  of: find.byType(TextFormField).at(index),
                  matching: find.byType(TextField),
                ),
              )
              .obscureText,
          isFalse,
        );
      }
      await tester.tap(find.byTooltip('Sembunyikan kata sandi'));
      await tester.pump();
      expect(
        tester.getSemantics(find.byType(Checkbox)).label,
        contains('Setujui syarat dan ketentuan TokoKita'),
      );

      for (final button in tester.widgetList<TextButton>(
        find.byType(TextButton),
      )) {
        final overlay = button.style?.overlayColor?.resolve({
          WidgetState.pressed,
        });
        expect(overlay?.a, greaterThan(0));
        expect(overlay?.a, lessThanOrEqualTo(0.11));
        expect(
          overlay?.withValues(alpha: 1),
          AppColors.textPrimary.withValues(alpha: 1),
        );
      }
      for (final button in tester.widgetList<IconButton>(
        find.byType(IconButton),
      )) {
        final themeStyle = IconButtonTheme.of(
          tester.element(find.byWidget(button)),
        ).style;
        final overlay = (button.style ?? themeStyle)?.overlayColor?.resolve({
          WidgetState.pressed,
        });
        expect(overlay?.a, greaterThan(0));
        expect(overlay?.a, lessThanOrEqualTo(0.11));
        expect(
          overlay?.withValues(alpha: 1),
          AppColors.textPrimary.withValues(alpha: 1),
        );
      }
      final checkbox = tester.widget<Checkbox>(find.byType(Checkbox));
      expect(
        checkbox.overlayColor?.resolve({WidgetState.pressed}),
        AppColors.textPrimary.withValues(alpha: 0.06),
      );
      final registerTarget = tester.widget<InkWell>(
        find.ancestor(
          of: find.byKey(const ValueKey('auth-primary-cta')),
          matching: find.byType(InkWell),
        ),
      );
      expect(registerTarget.splashFactory, isNot(NoSplash.splashFactory));
      expect(
        registerTarget.overlayColor?.resolve({WidgetState.pressed}),
        isNull,
      );
    }
  });

  testWidgets('Login back returns to guest dashboard at the root route', (
    tester,
  ) async {
    _setSmallScreen(tester);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: WelcomeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('login-close-button')));
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byType(ProductDashboard), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Registration password warnings stay with their fields', (
    tester,
  ) async {
    _setSmallScreen(tester);
    SharedPreferences.setMockInitialValues({});
    await _pumpInTheme(tester, Brightness.light, const RegisterScreen());

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Ravel');
    await tester.enterText(fields.at(1), 'ravel@');
    await tester.enterText(fields.at(2), '123');
    await tester.enterText(fields.at(3), '123');
    final cta = find.byKey(const ValueKey('auth-primary-cta'));
    await tester.ensureVisible(cta);
    await tester.tap(cta);
    await tester.pumpAndSettle();

    var decorations = tester
        .widgetList<InputDecorator>(find.byType(InputDecorator))
        .map((field) => field.decoration)
        .toList();
    expect(decorations[1].errorText, 'Periksa kembali alamat email Anda.');
    expect(decorations[2].errorText, 'Gunakan kata sandi minimal 6 karakter.');
    expect(decorations[3].errorText, isNull);

    await tester.enterText(fields.at(1), 'ravel@example.com');
    await tester.enterText(fields.at(2), 'secure123');
    await tester.enterText(fields.at(3), 'different');
    await tester.pumpAndSettle();
    decorations = tester
        .widgetList<InputDecorator>(find.byType(InputDecorator))
        .map((field) => field.decoration)
        .toList();
    expect(decorations[2].errorText, isNull);
    expect(decorations[3].errorText, 'Kata sandi belum sama.');

    await tester.enterText(fields.at(3), 'secure123');
    await tester.pumpAndSettle();
    expect(
      find.text('Setujui syarat dan ketentuan untuk membuat akun.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Auth and account screens adapt to short and wide layouts', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    for (final size in [
      const Size(320, 360),
      const Size(640, 360),
      const Size(1280, 900),
    ]) {
      tester.view.physicalSize = size;
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(const MaterialApp(home: WelcomeScreen()));
      await tester.pumpAndSettle();
      final loginCard = find.byKey(const ValueKey('auth-card'));
      expect(tester.getRect(loginCard).width, lessThanOrEqualTo(360));
      expect(tester.getRect(loginCard).center.dx, size.width / 2);
      await tester.ensureVisible(
        find.byKey(const ValueKey('auth-primary-cta')),
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const MaterialApp(home: RegisterScreen()));
      await tester.pumpAndSettle();
      final registerCard = find.byKey(const ValueKey('auth-card'));
      expect(tester.getRect(registerCard).width, lessThanOrEqualTo(360));
      await tester.ensureVisible(
        find.byKey(const ValueKey('auth-primary-cta')),
      );
      expect(tester.takeException(), isNull);

      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(const MaterialApp(home: AccountSettingsScreen()));
      await tester.pumpAndSettle();
      final accountCard = find.byKey(const ValueKey('account-settings-card'));
      final accountRect = tester.getRect(accountCard);
      expect(accountRect.width, lessThanOrEqualTo(960));
      expect(accountRect.center.dx, size.width / 2);
      await tester.ensureVisible(
        find.byKey(const ValueKey('account-settings-save-cta')),
      );
      expect(tester.takeException(), isNull);
    }
  });
}

void _setSmallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpInTheme(
  WidgetTester tester,
  Brightness brightness,
  Widget home,
) async {
  AppColors.setDarkMode(brightness == Brightness.dark);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: home,
    ),
  );
  await tester.pumpAndSettle();
}

void _expectAuthLogosUsePrimary(WidgetTester tester) {
  final logos = tester.widgetList<Image>(
    find.byWidgetPredicate((widget) {
      if (widget is! Image) return false;
      final image = widget.image;
      return image is AssetImage && image.assetName == 'assets/images/logo.png';
    }),
  );
  expect(logos, isNotEmpty);
  for (final logo in logos) {
    expect(logo.color, AppColors.primary);
    expect(logo.colorBlendMode, BlendMode.srcIn);
  }
}

void _expectFlatCard(WidgetTester tester, Key key) {
  final decoration =
      tester.widget<Container>(find.byKey(key)).decoration! as BoxDecoration;
  expect(decoration.color, AppColors.cardSurface);
  expect(decoration.borderRadius, BorderRadius.circular(AppRadii.card));
  expect(decoration.border, isNull);
  expect(decoration.boxShadow, isNull);
}

void _expectAuthCard(WidgetTester tester) {
  final card = tester.widget<Material>(find.byKey(const ValueKey('auth-card')));
  expect(card.color, AppColors.cardSurface);
  expect(card.borderRadius, BorderRadius.circular(AppRadii.card));
  expect(card.shape, isNull);
  expect(card.elevation, 0);
  expect(card.clipBehavior, Clip.antiAlias);
}

void _expectAuthCta(WidgetTester tester) {
  final cta = tester.widget<Ink>(
    find.byKey(const ValueKey('auth-primary-cta')),
  );
  final decoration = cta.decoration! as BoxDecoration;
  expect(
    tester.getSize(find.byKey(const ValueKey('auth-primary-cta'))).height,
    48,
  );
  expect(decoration.borderRadius, BorderRadius.circular(AppRadii.control));
}

void _expectStandardAppBarBackButton(WidgetTester tester) {
  final appBar = tester.widget<AppBar>(find.byType(AppBar).first);
  expect(appBar.toolbarHeight, AppBackButton.toolbarHeight);
  expect(appBar.leadingWidth, AppBackButton.leadingWidth);
  expect(appBar.centerTitle, isTrue);

  final button = find.descendant(
    of: find.byType(AppBackButton),
    matching: find.byType(IconButton),
  );
  expect(tester.getSize(button), const Size(48, 48));
  expect(tester.getRect(button).left, 4);
  expect(tester.getRect(button).top, 8);
  expect(
    tester.getRect(find.byWidget(appBar.title!)).center.dy,
    closeTo(tester.getRect(button).center.dy, 1),
  );
}

void _expectAuthFooterSpacing(
  WidgetTester tester,
  String prompt,
  String linkLabel,
) {
  final promptWrap = find
      .ancestor(of: find.text(prompt), matching: find.byType(Wrap))
      .first;
  final copyright = find.text('© 2026 TokoKita');
  final promptText = tester.getRect(find.text(prompt));
  final linkText = tester.getRect(
    find.descendant(of: promptWrap, matching: find.text(linkLabel)),
  );
  final centerX =
      tester.view.physicalSize.width / tester.view.devicePixelRatio / 2;
  expect(tester.getRect(promptWrap).center.dx, closeTo(centerX, 1));
  expect(tester.widget<Wrap>(promptWrap).alignment, WrapAlignment.center);
  if ((linkText.center.dy - promptText.center.dy).abs() <= 1) {
    expect(linkText.left, closeTo(promptText.right, 1));
    expect((promptText.left + linkText.right) / 2, closeTo(centerX, 1));
  } else {
    expect(linkText.center.dx, closeTo(centerX, 1));
  }
  expect(tester.widget<Text>(copyright).textAlign, TextAlign.center);
  expect(tester.getRect(copyright).center.dx, centerX);
  expect(
    tester.getRect(copyright).top - tester.getRect(promptWrap).bottom,
    AppSpacing.smallSpacing,
  );
}
