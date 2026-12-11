import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

class AppTypography {
  AppTypography._();

  static const String fontFamily = 'PlusJakartaSans';

  static TextStyle get heading1 => TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textPrimary,
    fontSize: 18,
    fontWeight: FontWeight.w700,
    height: 1.4,
  );

  static TextStyle get heroTitle => heading1;
  static TextStyle get screenTitle => heading1;
  static TextStyle get appBarTitle => sectionTitle;

  static TextStyle get sectionTitle => TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textPrimary,
    fontSize: 16,
    fontWeight: FontWeight.w700,
  );

  static TextStyle get priceTag => TextStyle(
    fontFamily: fontFamily,
    color: AppColors.priceText,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 1.37,
  );

  static TextStyle get price => priceTag;
  static TextStyle get discountPrice => priceTag;

  static TextStyle get bodyRegular => TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textPrimary,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.42,
  );

  static TextStyle get body => bodyRegular;

  static TextStyle get authHeading => TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textPrimary,
    fontSize: 18,
    fontWeight: FontWeight.w700,
  );

  static TextStyle get authSupporting => TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textSecondaryHighContrast,
    fontSize: 14,
    height: 1.4,
  );

  static TextStyle get authFieldLabel => TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textPrimary,
    fontSize: 13,
    fontWeight: FontWeight.w500,
  );

  static const TextStyle authButtonLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.3,
  );

  static TextStyle get authLink => TextStyle(
    fontFamily: fontFamily,
    color: AppColors.primaryText,
    fontSize: 13,
    fontWeight: FontWeight.w700,
  );

  static TextStyle get authSecondary => TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textSecondaryHighContrast,
    fontSize: 12,
  );

  static TextStyle get authFootnote => TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textSecondaryHighContrast,
    fontSize: 11,
  );

  static TextStyle get cardTitle => TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textPrimary,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.3,
  );

  static TextStyle get subtitle => TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textSecondary,
    fontSize: 13,
    fontWeight: FontWeight.w500,
  );

  static TextStyle get captionBadge => TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textPrimary,
    fontSize: 11,
    fontWeight: FontWeight.w500,
    height: 1.27,
  );

  static TextStyle get badge => captionBadge;
  static TextStyle get originalPrice => TextStyle(
    fontFamily: fontFamily,
    color: AppColors.textSecondary,
    fontSize: 13,
  );
}
