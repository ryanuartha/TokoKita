import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_radii.dart';
import 'app_spacing.dart';
import 'app_theme_controller.dart';
import 'app_typography.dart';

class AppTheme {
  AppTheme._();

  static ThemeData get lightTheme => _buildTheme(isDark: false);
  static ThemeData get darkTheme => _buildTheme(isDark: true);

  static ThemeData _buildTheme({required bool isDark}) {
    final background = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;
    final surface = isDark
        ? AppColors.darkCardSurface
        : AppColors.lightCardSurface;
    final elevatedSurface = isDark
        ? AppColors.darkElevatedSurface
        : AppColors.lightBackground;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final focusedBorder = isDark
        ? AppColors.darkBorderFocused
        : AppColors.lightBorderFocused;
    final textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondaryHighContrast;
    final primaryActionSurface = isDark
        ? AppColors.darkPrimary
        : AppColors.lightPrimary;
    final buttonForeground = isDark ? AppColors.darkBackground : Colors.white;
    final primaryText = isDark
        ? AppColors.darkPrimaryText
        : AppColors.lightPrimaryText;
    final Duration? buttonAnimationDuration =
        AppThemeController.instance.isThemeChangePending ? Duration.zero : null;
    final colorScheme = isDark
        ? ColorScheme.dark(
            primary: AppColors.darkPrimary,
            onPrimary: AppColors.darkBackground,
            secondary: AppColors.darkSecondary,
            onSecondary: AppColors.darkBackground,
            surface: surface,
            surfaceContainer: elevatedSurface,
            onSurface: textPrimary,
            outline: border,
          )
        : ColorScheme.light(
            primary: AppColors.lightPrimary,
            onPrimary: Colors.white,
            secondary: AppColors.lightSecondary,
            onSecondary: Colors.white,
            surface: surface,
            surfaceContainer: elevatedSurface,
            onSurface: textPrimary,
            outline: border,
          );

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      fontFamily: AppTypography.fontFamily,
      scaffoldBackgroundColor: background,
      colorScheme: colorScheme,
      splashFactory: InkRipple.splashFactory,
      splashColor: textPrimary.withValues(alpha: 0.08),
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      textTheme: TextTheme(
        titleLarge: AppTypography.heading1.copyWith(color: textPrimary),
        titleMedium: AppTypography.appBarTitle.copyWith(color: textPrimary),
        titleSmall: AppTypography.cardTitle.copyWith(color: textPrimary),
        bodyLarge: AppTypography.bodyRegular.copyWith(color: textPrimary),
        bodyMedium: AppTypography.authSupporting.copyWith(color: textPrimary),
        bodySmall: AppTypography.authFootnote.copyWith(color: textSecondary),
        labelLarge: AppTypography.authButtonLabel.copyWith(color: textPrimary),
        labelMedium: AppTypography.authFieldLabel.copyWith(
          color: textSecondary,
        ),
      ).apply(fontFamily: AppTypography.fontFamily),
      appBarTheme: AppBarTheme(
        backgroundColor: isDark
            ? AppColors.darkCardSurface
            : AppColors.lightPrimary,
        foregroundColor: isDark ? AppColors.darkTextPrimary : Colors.white,
        titleTextStyle: AppTypography.appBarTitle.copyWith(
          color: isDark ? AppColors.darkTextPrimary : Colors.white,
        ),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        actionsPadding: const EdgeInsets.only(right: 8),
        actionsIconTheme: IconThemeData(
          size: 24,
          color: isDark ? textPrimary : Colors.white,
        ),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: isDark
              ? AppColors.darkCardSurface
              : AppColors.lightPrimary,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: surface,
          systemNavigationBarDividerColor: surface,
          systemNavigationBarIconBrightness: isDark
              ? Brightness.light
              : Brightness.dark,
          systemNavigationBarContrastEnforced: false,
        ),
        iconTheme: IconThemeData(
          color: isDark ? textPrimary : Colors.white,
          size: 24,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
        ),
      ),
      dialogTheme: const DialogThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.modal)),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadii.modal),
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          animationDuration: buttonAnimationDuration,
          backgroundColor: primaryActionSurface,
          foregroundColor: buttonForeground,
          disabledBackgroundColor: isDark
              ? AppColors.darkInputSurface
              : AppColors.lightBackground,
          disabledForegroundColor: isDark
              ? AppColors.darkTextMuted
              : AppColors.lightTextMuted,
          minimumSize: const Size(
            AppSpacing.ctaMinimumWidth,
            AppSpacing.ctaHeight,
          ),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
          overlayColor: textPrimary.withValues(alpha: 0.6),
          textStyle: AppTypography.authButtonLabel,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          animationDuration: buttonAnimationDuration,
          foregroundColor: primaryText,
          minimumSize: const Size(
            AppSpacing.ctaMinimumWidth,
            AppSpacing.ctaHeight,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
          overlayColor: textPrimary.withValues(alpha: 0.6),
          textStyle: AppTypography.authButtonLabel,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          animationDuration: buttonAnimationDuration,
          foregroundColor: primaryText,
          minimumSize: const Size(
            AppSpacing.ctaMinimumWidth,
            AppSpacing.ctaHeight,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
          overlayColor: textPrimary.withValues(alpha: 0.6),
          textStyle: AppTypography.authButtonLabel,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          animationDuration: buttonAnimationDuration,
          minimumSize: const Size.square(AppSpacing.iconTapTarget),
          tapTargetSize: MaterialTapTargetSize.padded,
          overlayColor: textPrimary.withValues(alpha: 0.6),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _NoPageTransitionBuilder(),
          TargetPlatform.iOS: _NoPageTransitionBuilder(),
          TargetPlatform.macOS: _NoPageTransitionBuilder(),
          TargetPlatform.windows: _NoPageTransitionBuilder(),
          TargetPlatform.linux: _NoPageTransitionBuilder(),
          TargetPlatform.fuchsia: _NoPageTransitionBuilder(),
        },
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppColors.darkInputSurface : surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: TextStyle(color: textSecondary, fontSize: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: border, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: focusedBorder, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        elevation: 0,
        indicatorColor: AppColors.primary.withValues(
          alpha: isDark ? 0.18 : 0.1,
        ),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: primaryText, size: 22);
          }
          return IconThemeData(color: textSecondary, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              color: primaryText,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            );
          }
          return TextStyle(
            color: textSecondary,
            fontWeight: FontWeight.w500,
            fontSize: 13,
          );
        }),
      ),
      dividerTheme: DividerThemeData(color: border),
    );
  }
}

class _NoPageTransitionBuilder extends PageTransitionsBuilder {
  const _NoPageTransitionBuilder();

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
