import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tokokita/theme/app_colors.dart';
import 'package:tokokita/theme/app_motion.dart';
import 'package:tokokita/theme/app_radii.dart';
import 'package:tokokita/theme/app_spacing.dart';
import 'package:tokokita/theme/app_theme.dart';
import 'package:tokokita/theme/app_typography.dart';

import 'dart:io';

void main() {
  test('Semantic foregrounds remain readable on their intended surfaces', () {
    final previousMode = AppColors.isDarkMode;
    addTearDown(() => AppColors.setDarkMode(previousMode));

    for (final isDark in [false, true]) {
      AppColors.setDarkMode(isDark);
      expect(AppColors.ratingStar, const Color(0xFFFFD12A));
      expect(
        AppColors.primaryForeground,
        isDark ? AppColors.darkBackground : Colors.white,
      );
      final surfaces = isDark
          ? [
              AppColors.darkBackground,
              AppColors.darkCardSurface,
              AppColors.darkInputSurface,
            ]
          : [AppColors.lightBackground, AppColors.lightCardSurface];
      expect(
        AppColors.borderFocused,
        isDark ? AppColors.darkBorderFocused : AppColors.lightBorderFocused,
      );
      expect(
        _contrastRatio(AppColors.borderFocused, AppColors.inputSurface),
        greaterThanOrEqualTo(3),
      );
      expect(AppColors.borderError, AppColors.errorTextHighContrast);
      expect(
        _contrastRatio(AppColors.borderError, AppColors.inputSurface),
        greaterThanOrEqualTo(3),
      );
      final neutralForegrounds = [
        AppColors.textPrimary,
        AppColors.textSecondary,
        AppColors.textMuted,
      ];

      for (final foreground in neutralForegrounds) {
        for (final surface in surfaces) {
          expect(
            _contrastRatio(foreground, surface),
            greaterThanOrEqualTo(4.5),
            reason: 'foreground $foreground on surface $surface',
          );
        }
      }
      for (final surface in surfaces) {
        expect(
          _contrastRatio(AppColors.textSecondaryHighContrast, surface),
          greaterThanOrEqualTo(4.5),
          reason:
              'high-contrast secondary text ${AppColors.textSecondaryHighContrast} on surface $surface',
        );
        expect(
          _contrastRatio(AppColors.errorTextHighContrast, surface),
          greaterThanOrEqualTo(4.5),
          reason:
              'high-contrast error text ${AppColors.errorTextHighContrast} on surface $surface',
        );
      }
      expect(
        _contrastRatio(
          AppColors.successTextHighContrast,
          AppColors.cardSurface,
        ),
        greaterThanOrEqualTo(4.5),
      );
      for (final surface in surfaces) {
        expect(
          _contrastRatio(AppColors.successText, surface),
          greaterThanOrEqualTo(4.5),
          reason: 'success text ${AppColors.successText} on surface $surface',
        );
        expect(
          _contrastRatio(AppColors.errorText, surface),
          greaterThanOrEqualTo(4.5),
          reason: 'error text ${AppColors.errorText} on surface $surface',
        );
      }
      for (final category in ['Elektronik', 'Aksesoris', 'Pakaian']) {
        expect(
          _contrastRatio(
            AppColors.categoryForeground(category),
            AppColors.categorySurface(category),
          ),
          greaterThanOrEqualTo(4.5),
          reason:
              '$category label contrast in ${isDark ? 'dark' : 'light'} mode',
        );
      }
      if (!isDark) {
        for (final foreground in [
          AppColors.primaryText,
          AppColors.warningText,
        ]) {
          for (final surface in surfaces) {
            expect(
              _contrastRatio(foreground, surface),
              greaterThanOrEqualTo(4.5),
              reason: 'accent $foreground on surface $surface',
            );
          }
        }
        for (final surface in surfaces) {
          expect(
            _contrastRatio(AppColors.successText, surface),
            greaterThanOrEqualTo(4.5),
            reason: 'success $AppColors.successText on surface $surface',
          );
          expect(
            _contrastRatio(AppColors.errorText, surface),
            greaterThanOrEqualTo(4.5),
            reason: 'danger $AppColors.errorText on surface $surface',
          );
        }
      }
      expect(
        _contrastRatio(
          AppColors.successSurfaceForeground,
          AppColors.successSurface,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.discountForeground, AppColors.discountYellow),
        greaterThanOrEqualTo(4.5),
      );

      expect(AppColors.starYellow, const Color(0xFFFFC107));
      for (final surface in surfaces) {
        expect(
          _contrastRatio(AppColors.priceText, surface),
          greaterThanOrEqualTo(4.5),
        );
      }
      expect(AppTypography.priceTag.color, AppColors.priceText);

      expect(
        _contrastRatio(AppColors.primaryForeground, AppColors.successSurface),
        greaterThanOrEqualTo(2.0),
      );
      expect(
        _contrastRatio(
          AppColors.primaryForeground,
          AppColors.errorActionSurface,
        ),
        greaterThanOrEqualTo(2.0),
      );
      expect(
        _contrastRatio(AppColors.primaryForeground, AppColors.logoutRed),
        greaterThanOrEqualTo(2.0),
      );
      expect(
        _contrastRatio(AppColors.logoutForeground, AppColors.logoutRed),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(
          AppColors.logoutText,
          isDark ? AppColors.darkBackground : AppColors.lightBackground,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(
          AppColors.stockAvailableText,
          AppColors.stockAvailableBg,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.stockLowText, AppColors.stockLowBg),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.stockEmptyText, AppColors.stockEmptyBg),
        greaterThanOrEqualTo(4.5),
      );

      expect(AppColors.darkPrimary, const Color(0xFFC9B5E3));
      expect(AppColors.darkTextPrimary, const Color(0xFFF4EFF8));
      expect(
        AppColors.primaryForeground,
        isDark ? AppColors.darkBackground : Colors.white,
      );
      expect(
        _contrastRatio(AppColors.darkTextPrimary, AppColors.darkCardSurface),
        greaterThanOrEqualTo(14.5),
      );
      final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
      final cardSurface = isDark
          ? AppColors.darkCardSurface
          : AppColors.lightCardSurface;
      expect(_contrastRatio(border, cardSurface), lessThan(1.5));
    }

    final lightTheme = AppTheme.lightTheme;
    final darkTheme = AppTheme.darkTheme;
    for (final theme in [lightTheme, darkTheme]) {
      expect(
        theme.appBarTheme.systemOverlayStyle?.statusBarIconBrightness,
        Brightness.light,
      );
      expect(
        theme.appBarTheme.systemOverlayStyle?.statusBarBrightness,
        Brightness.dark,
      );
      expect(
        theme.appBarTheme.systemOverlayStyle?.statusBarColor,
        theme.brightness == Brightness.dark
            ? AppColors.darkCardSurface
            : AppColors.lightPrimary,
      );
      expect(theme.appBarTheme.titleTextStyle?.fontSize, 16);
      expect(theme.appBarTheme.titleTextStyle?.fontWeight, FontWeight.w700);
      expect(theme.textTheme.titleLarge?.fontSize, 18);
      expect(theme.textTheme.titleMedium?.fontSize, 16);
      expect(theme.textTheme.bodyLarge?.fontSize, 14);
      expect(theme.textTheme.bodyMedium?.fontSize, 14);
      expect(theme.textTheme.bodySmall?.fontSize, 11);
      expect(theme.textTheme.labelLarge?.fontSize, 14);
      expect(theme.textTheme.labelMedium?.fontSize, 13);
      expect(
        theme.pageTransitionsTheme.builders.values.every(
          (builder) => builder.transitionDuration == Duration.zero,
        ),
        isTrue,
      );
    }
    for (final theme in [lightTheme, darkTheme]) {
      expect(theme.splashFactory, InkRipple.splashFactory);
      expect(
        theme.splashColor,
        theme.colorScheme.onSurface.withValues(alpha: 0.08),
      );
      expect(theme.highlightColor, Colors.transparent);
      expect(theme.hoverColor, Colors.transparent);
      expect(theme.focusColor, Colors.transparent);
      for (final style in [
        theme.elevatedButtonTheme.style!,
        theme.textButtonTheme.style!,
        theme.outlinedButtonTheme.style!,
        theme.iconButtonTheme.style!,
      ]) {
        final pressedOverlay = style.overlayColor!.resolve({
          WidgetState.pressed,
        })!;
        expect(pressedOverlay.a, greaterThan(0));
        expect(pressedOverlay.a, lessThanOrEqualTo(0.11));
        expect(
          pressedOverlay.withValues(alpha: 1),
          theme.colorScheme.onSurface,
        );
      }
    }
    expect(
      lightTheme.textButtonTheme.style!.foregroundColor!.resolve({}),
      AppColors.lightPrimaryText,
    );
    expect(
      darkTheme.textButtonTheme.style!.foregroundColor!.resolve({}),
      AppColors.darkPrimaryText,
    );
    expect(lightTheme.colorScheme.primary, AppColors.lightPrimary);
    expect(darkTheme.colorScheme.primary, AppColors.darkPrimary);
    expect(lightTheme.colorScheme.surface, AppColors.lightCardSurface);
    expect(darkTheme.colorScheme.surface, AppColors.darkCardSurface);
    expect(lightTheme.colorScheme.surfaceContainer, AppColors.lightBackground);
    expect(
      darkTheme.colorScheme.surfaceContainer,
      AppColors.darkElevatedSurface,
    );
    expect(
      lightTheme.elevatedButtonTheme.style!.backgroundColor!.resolve({}),
      AppColors.lightPrimaryActionSurface,
    );
    expect(
      darkTheme.elevatedButtonTheme.style!.backgroundColor!.resolve({}),
      AppColors.darkPrimaryActionSurface,
    );
    expect(
      lightTheme.elevatedButtonTheme.style!.foregroundColor!.resolve({}),
      Colors.white,
    );
    expect(
      darkTheme.elevatedButtonTheme.style!.foregroundColor!.resolve({}),
      AppColors.darkBackground,
    );
    expect(AppColors.lightPrimaryActionSurface, AppColors.lightPrimary);
    expect(AppColors.darkPrimaryActionSurface, AppColors.darkPrimary);
    expect(lightTheme.colorScheme.onPrimary, Colors.white);
    expect(darkTheme.colorScheme.onPrimary, AppColors.darkBackground);
  });

  test('Dark mode semantic accents retain vivid saturation', () {
    final previousMode = AppColors.isDarkMode;
    addTearDown(() => AppColors.setDarkMode(previousMode));
    AppColors.setDarkMode(true);

    for (final color in [AppColors.starYellow, AppColors.info]) {
      expect(HSLColor.fromColor(color).saturation, greaterThanOrEqualTo(0.65));
    }
  });

  test('Colored accents remain unchanged across themes', () {
    final previousMode = AppColors.isDarkMode;
    addTearDown(() => AppColors.setDarkMode(previousMode));

    AppColors.setDarkMode(false);
    final lightAccents = [
      AppColors.success,
      AppColors.warning,
      AppColors.starYellow,
      AppColors.discountYellow,
      AppColors.info,
      AppColors.logoutRed,
    ];

    AppColors.setDarkMode(true);
    expect([
      AppColors.success,
      AppColors.warning,
      AppColors.starYellow,
      AppColors.discountYellow,
      AppColors.info,
      AppColors.logoutRed,
    ], lightAccents);
  });

  test('TokoKita brand palette matches the design guide', () {
    expect(AppColors.lightPrimary, const Color(0xFF49365F));
    expect(AppColors.darkPrimary, const Color(0xFFC9B5E3));
    expect(AppColors.lightCoralRed, AppColors.lightPrimary);
    expect(AppColors.darkCoralRed, AppColors.darkPrimary);
    expect(AppColors.discountYellow, const Color(0xFFC86D86));
    expect(AppColors.discountForeground, const Color(0xFF3A1127));
    expect(AppColors.lightTextPrimary, const Color(0xFF292433));
    expect(AppColors.lightTextSecondary, const Color(0xFF827A8D));
    expect(AppColors.lightBackground, const Color(0xFFF2EDF8));
    expect(AppColors.lightCardSurface, const Color(0xFFFFFFFF));
    expect(AppColors.lightBorder, const Color(0xFFE4DCEB));
    expect(AppColors.darkBackground, const Color(0xFF17141F));
    expect(AppColors.darkCardSurface, const Color(0xFF211B2A));
    expect(AppColors.darkElevatedSurface, const Color(0xFF292333));
    expect(AppColors.darkTextPrimary, const Color(0xFFF4EFF8));
    expect(AppColors.darkTextSecondary, const Color(0xFFB6AABD));
    expect(AppColors.darkBorder, const Color(0xFF3B3247));
    expect(AppColors.lightBorderFocused, const Color(0xFF49365F));
    expect(AppColors.darkBorderFocused, const Color(0xFFC9B5E3));
    expect(AppColors.lightElectronicsSurface, const Color(0xFFE8EFF8));
    expect(AppColors.darkElectronicsSurface, const Color(0xFF273347));
    expect(AppColors.lightAccessoriesSurface, const Color(0xFFF0E9F7));
    expect(AppColors.darkAccessoriesSurface, const Color(0xFF352A40));
    expect(AppColors.lightClothingSurface, const Color(0xFFF7EAF0));
    expect(AppColors.darkClothingSurface, const Color(0xFF3A2935));
    expect(AppColors.lightElectronicsForeground, const Color(0xFF526F9A));
    expect(AppColors.lightAccessoriesForeground, const Color(0xFF755A91));
    expect(AppColors.lightClothingForeground, const Color(0xFFA15F7D));
    expect(AppColors.success, const Color(0xFF54836C));
    expect(AppColors.lightSuccessText, const Color(0xFF54836C));
    expect(AppColors.lightErrorText, const Color(0xFFC86D86));
    expect(AppColors.warning, const Color(0xFFFFBF00));
    expect(AppColors.lightAccentSoft, const Color(0xFFC9B5E3));
  });

  test('Android launcher and splash use the brand palette', () {
    final backgroundColors = File('android/app/src/main/res/values/colors.xml')
        .readAsStringSync();
    expect(
      backgroundColors,
      contains('<color name="ic_launcher_background">#49365F</color>'),
    );

    final launcherIcon = File(
      'android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml',
    ).readAsStringSync();
    expect(launcherIcon, contains('@color/ic_launcher_background'));
    expect(launcherIcon, contains('@drawable/ic_logo_vector'));

    final splashTheme = File('android/app/src/main/res/values-v31/styles.xml')
        .readAsStringSync();
    expect(splashTheme, contains('@color/ic_launcher_background'));
    expect(splashTheme, contains('@drawable/ic_logo_vector'));
    expect(
      splashTheme,
      contains(
        '<item name="android:windowBackground">@color/ic_launcher_background</item>',
      ),
    );
    final legacyTheme = File('android/app/src/main/res/values/styles.xml')
        .readAsStringSync();
    expect(
      legacyTheme,
      contains(
        '<item name="android:windowBackground">@color/ic_launcher_background</item>',
      ),
    );
    final legacyLaunchBackground = File(
      'android/app/src/main/res/drawable/launch_background.xml',
    ).readAsStringSync();
    expect(legacyLaunchBackground, contains('@color/ic_launcher_background'));
    expect(legacyLaunchBackground, contains('@drawable/ic_logo_vector'));
    expect(
      File('android/app/src/main/res/drawable/ic_logo_vector.xml')
          .readAsStringSync(),
      contains('android:fillColor="#FFFFFFFF"'),
    );
  });

  test('TokoKita core typography uses the design-guide scale', () {
    expect(AppTypography.heading1.fontFamily, AppTypography.fontFamily);
    expect(AppTypography.heading1.fontSize, 18);
    expect(AppTypography.heading1.fontWeight, FontWeight.w700);
    expect(AppTypography.appBarTitle.fontSize, 16);
    expect(AppTypography.sectionTitle.fontFamily, AppTypography.fontFamily);
    expect(AppTypography.priceTag.fontSize, 16);
    expect(AppTypography.priceTag.fontWeight, FontWeight.w700);
    expect(AppTypography.cardTitle.fontSize, 14);
    expect(AppTypography.cardTitle.fontWeight, FontWeight.w600);
    expect(AppTypography.bodyRegular.fontSize, 14);
    expect(AppTypography.subtitle.fontSize, 13);
    expect(AppTypography.authSupporting.fontSize, 14);
    expect(AppTypography.authFieldLabel.fontSize, 13);
    expect(AppTypography.originalPrice.fontSize, 13);
    expect(AppTypography.authButtonLabel.fontSize, 14);
    expect(AppTypography.authButtonLabel.fontFamily, AppTypography.fontFamily);
    expect(AppTypography.authButtonLabel.fontWeight, FontWeight.w600);
  });

  test('Every screen is locked to the single Plus Jakarta Sans family', () {
    final libDirectory = Directory('lib');
    final dartFiles = libDirectory
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    final source = dartFiles.map((file) => file.readAsStringSync()).join('\n');
    final fontFamilyAssignments = RegExp(r'fontFamily\s*:\s*([^,\n)]+)')
        .allMatches(source)
        .map((match) => match.group(1)!.trim())
        .toSet();

    expect(AppTypography.fontFamily, 'PlusJakartaSans');
    expect(fontFamilyAssignments, {'fontFamily', 'AppTypography.fontFamily'});
    expect(
      RegExp(
        r'\b(Roboto|Poppins|Inter|Arial|Lato|Nunito(?: Sans)?)\b',
        caseSensitive: false,
      ).hasMatch(source),
      isFalse,
    );
    expect(source, isNot(contains('GoogleFonts.')));
    expect(RegExp(r'\bThemeData\s*\(').allMatches(source), hasLength(1));

    final mainSource = File('lib/main.dart').readAsStringSync();
    expect(mainSource, contains('theme: AppTheme.lightTheme'));
    expect(mainSource, contains('darkTheme: AppTheme.darkTheme'));

    final pubspec = File('pubspec.yaml').readAsStringSync();
    final fontFamilies = RegExp(
      r'^\s*-\s*family:\s*(\S+)',
      multiLine: true,
    ).allMatches(pubspec).map((match) => match.group(1)).toList();
    expect(fontFamilies, ['PlusJakartaSans']);

    final fontFiles = Directory('assets/fonts')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.ttf'))
        .map((file) => file.uri.pathSegments.last)
        .toSet();
    expect(fontFiles, {
      'PlusJakartaSans-Regular.ttf',
      'PlusJakartaSans-Medium.ttf',
      'PlusJakartaSans-SemiBold.ttf',
      'PlusJakartaSans-Bold.ttf',
    });
  });

  test('Light and dark themes lock shared card, input, and CTA styles', () {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      expect(theme.textTheme.bodyMedium?.fontFamily, AppTypography.fontFamily);
      final isDark = theme.brightness == Brightness.dark;
      expect(
        theme.appBarTheme.backgroundColor,
        isDark ? AppColors.darkCardSurface : AppColors.lightPrimary,
      );
      final cardShape = theme.cardTheme.shape! as RoundedRectangleBorder;
      expect(theme.cardTheme.elevation, 0);
      expect(cardShape.borderRadius, BorderRadius.circular(AppRadii.card));
      expect(cardShape.side, BorderSide.none);

      final dialogShape = theme.dialogTheme.shape! as RoundedRectangleBorder;
      expect(dialogShape.borderRadius, BorderRadius.circular(AppRadii.modal));
      final bottomSheetShape =
          theme.bottomSheetTheme.shape! as RoundedRectangleBorder;
      expect(
        bottomSheetShape.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(AppRadii.modal)),
      );

      final buttonStyle = theme.elevatedButtonTheme.style!;
      expect(
        buttonStyle.minimumSize!.resolve({})!.height,
        AppSpacing.ctaHeight,
      );
      expect(buttonStyle.elevation!.resolve({}), 0);
      expect(
        (buttonStyle.shape!.resolve({}) as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(AppRadii.control),
      );
      final textButtonStyle = theme.textButtonTheme.style!;
      final outlinedButtonStyle = theme.outlinedButtonTheme.style!;
      expect(
        textButtonStyle.minimumSize!.resolve({})!.height,
        AppSpacing.ctaHeight,
      );
      expect(
        outlinedButtonStyle.minimumSize!.resolve({})!.height,
        AppSpacing.ctaHeight,
      );
      expect(
        (textButtonStyle.shape!.resolve(
          {},
        ) as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(AppRadii.control),
      );
      expect(
        (outlinedButtonStyle.shape!.resolve(
          {},
        ) as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(AppRadii.control),
      );
      expect(
        buttonStyle.backgroundColor!.resolve({WidgetState.disabled}),
        isDark ? AppColors.darkInputSurface : AppColors.lightBackground,
      );
      expect(
        buttonStyle.foregroundColor!.resolve({WidgetState.disabled}),
        isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted,
      );
      expect(theme.navigationBarTheme.elevation, 0);

      final inputBorder =
          theme.inputDecorationTheme.enabledBorder! as OutlineInputBorder;
      expect(inputBorder.borderRadius, BorderRadius.circular(AppRadii.control));
      final hintColor = theme.inputDecorationTheme.hintStyle!.color!;
      expect(
        _contrastRatio(hintColor, theme.inputDecorationTheme.fillColor!),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(
          theme.textTheme.bodySmall!.color!,
          theme.colorScheme.surface,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(
          theme.navigationBarTheme.labelTextStyle!.resolve({})!.color!,
          theme.colorScheme.surface,
        ),
        greaterThanOrEqualTo(4.5),
      );
      final focusedBorder =
          theme.inputDecorationTheme.focusedBorder! as OutlineInputBorder;
      expect(
        focusedBorder.borderSide.color,
        isDark ? AppColors.darkBorderFocused : AppColors.lightBorderFocused,
      );
      expect(focusedBorder.borderSide.width, 1);
      expect(
        theme.inputDecorationTheme.fillColor,
        isDark ? AppColors.darkInputSurface : AppColors.lightCardSurface,
      );
    }
  });

  test('Source uses the documented typography range and weights', () {
    final libDirectory = Directory('lib');
    final dartFiles = libDirectory
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));

    final forbiddenPatterns = <RegExp>[
      RegExp(r'fontSize:\s*(8|9|10)(?:\.\d+)?\b'),
      RegExp(r'fontSize:\s*12(?:\.\d+)?\b'),
      RegExp(r'FontWeight\.w(100|200|300|800|900)\b'),
      RegExp(r'FontWeight\.(bold|normal)\b'),
    ];

    for (final file in dartFiles) {
      final source = file.readAsStringSync();
      for (final pattern in forbiddenPatterns) {
        expect(
          pattern.hasMatch(source),
          isFalse,
          reason: '${pattern.pattern} found in ${file.path}',
        );
      }
    }
  });

  testWidgets('Dialog entrance uses the shared fade and scale transition', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                animationStyle: AppMotion.dialogAnimation(context),
                builder: (_) => AppMotion.dialogScaleTransition(
                  const AlertDialog(title: Text('Dialog motion test')),
                ),
              ),
              child: const Text('Open dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open dialog'));
    await tester.pump();

    final fadeFinder = find.ancestor(
      of: find.byType(AlertDialog),
      matching: find.byType(FadeTransition),
    );
    final scaleFinder = find.ancestor(
      of: find.byType(AlertDialog),
      matching: find.byType(ScaleTransition),
    );
    final fade = tester.widget<FadeTransition>(fadeFinder.first);
    final scale = tester.widget<ScaleTransition>(scaleFinder.first).scale.value;
    expect(fade.opacity.value, inInclusiveRange(0, 1));
    expect(scale, inInclusiveRange(AppMotion.dialogScaleMinimum, 1));

    await tester.pump(AppMotion.dialog);
    expect(tester.widget<FadeTransition>(fadeFinder.first).opacity.value, 1);
    expect(tester.widget<ScaleTransition>(scaleFinder.first).scale.value, 1);
  });

  testWidgets('Latest snackbar replaces older queued notifications', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (contextFromBuilder) {
            context = contextFromBuilder;
            return const Scaffold();
          },
        ),
      ),
    );

    for (var index = 0; index < 99; index++) {
      AppMotion.showSnackBar(
        context,
        SnackBar(
          content: Text('Update $index'),
          duration: const Duration(seconds: 20),
        ),
      );
    }

    await tester.pumpAndSettle();

    expect(find.text('Update 0'), findsNothing);
    expect(find.text('Update 97'), findsNothing);
    expect(find.text('Update 98'), findsOneWidget);
  });
}

double _contrastRatio(Color foreground, Color background) {
  final foregroundLuminance = _relativeLuminance(foreground);
  final backgroundLuminance = _relativeLuminance(background);
  final lighter = foregroundLuminance > backgroundLuminance
      ? foregroundLuminance
      : backgroundLuminance;
  final darker = foregroundLuminance > backgroundLuminance
      ? backgroundLuminance
      : foregroundLuminance;
  return (lighter + 0.05) / (darker + 0.05);
}

double _relativeLuminance(Color color) {
  double linearize(double normalized) {
    return normalized <= 0.04045
        ? normalized / 12.92
        : math.pow((normalized + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * linearize(color.r) +
      0.7152 * linearize(color.g) +
      0.0722 * linearize(color.b);
}
