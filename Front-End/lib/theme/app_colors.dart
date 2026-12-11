import 'package:material_ui/material_ui.dart';

class AppColors {
  AppColors._();

  static bool _isDarkMode = false;
  static bool get isDarkMode => _isDarkMode;

  static void setDarkMode(bool isDarkMode) {
    _isDarkMode = isDarkMode;
  }

  static Color _themeColor(Color light, Color dark) =>
      _isDarkMode ? dark : light;

  static const Color lightPrimary = Color(0xFF49365F);
  static const Color darkPrimary = Color(0xFFC9B5E3);
  static const Color lightPromoGradientEnd = Color(0xFF60487C);
  static List<Color> get promoGradientColors => _isDarkMode
      ? const [darkPrimary, darkSecondary]
      : const [lightPrimary, lightPromoGradientEnd];
  static Color get primary => _themeColor(lightPrimary, darkPrimary);
  static const Color lightAccent = Color(0xFFC9B5E3);
  static const Color darkAccent = Color(0xFFD7C5EF);
  static Color get accent => _themeColor(lightAccent, darkAccent);
  static Color get priceText => _isDarkMode ? darkAccent : lightPrimary;
  static const Color lightCoralRed = lightPrimary;
  static const Color darkCoralRed = darkPrimary;
  static Color get coralRed => _themeColor(lightCoralRed, darkCoralRed);
  static Color get primaryDark => coralRed;
  static Color get primaryForeground =>
      _isDarkMode ? darkBackground : Colors.white;
  static LinearGradient get primaryGradient => LinearGradient(
    colors: [coralRed, primary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static Color get brandAccent => coralRed;
  static const Color lightSecondary = Color(0xFF9275B8);
  static const Color darkSecondary = Color(0xFFB69AD8);
  static Color get secondary => _themeColor(lightSecondary, darkSecondary);
  static const Color secondaryMen = lightTextPrimary;

  static const Color success = Color(0xFF54836C);
  static const Color warning = Color(0xFFFFBF00);
  static const Color starYellow = Color(0xFFFFC107);
  static LinearGradient get bestSellingFireGradient => LinearGradient(
    colors: _isDarkMode
        ? const [Color(0xFFFFF176), Color(0xFFFF9800), Color(0xFFFF5252)]
        : const [Color(0xFFC77C00), Color(0xFFE65C00), Color(0xFFC62828)],
    stops: const [0, 0.52, 1],
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
  );
  static const Color lightInfo = Color(0xFF1976D2);
  static const Color darkInfo = Color(0xFF64B5F6);
  static Color get info => lightInfo;
  static Color get newCatalogIcon => _themeColor(lightInfo, darkInfo);
  static const Color lightShippingIcon = Color(0xFF347557);
  static const Color darkShippingIcon = Color(0xFF2ED5B3);
  static Color get freeShippingIcon =>
      _themeColor(lightShippingIcon, darkShippingIcon);
  static Color get freeShippingSurface => _isDarkMode
      ? darkSuccessSurface.withValues(alpha: 0.45)
      : lightSuccessText.withValues(alpha: 0.10);
  static const Color lightVoucherIcon = Color(0xFF67428C);
  static const Color darkVoucherIcon = Color(0xFFD7C5EF);
  static Color get storeVoucherIcon =>
      _themeColor(lightVoucherIcon, darkVoucherIcon);
  static const Color lightAdminChatIcon = Color(0xFFB34D6E);
  static const Color darkAdminChatIcon = Color(0xFFF29CBD);
  static Color get adminChatIcon =>
      _themeColor(lightAdminChatIcon, darkAdminChatIcon);
  static const Color lightPrimaryText = lightPrimary;
  static const Color darkPrimaryText = darkPrimary;
  static Color get primaryText =>
      _themeColor(lightPrimaryText, darkPrimaryText);
  static const Color lightPrimaryActionSurface = lightPrimary;
  static const Color darkPrimaryActionSurface = darkPrimary;
  static Color get primaryActionSurface => primary;
  static const Color lightSuccessText = Color(0xFF54836C);
  static const Color darkSuccessText = Color(0xFF2ED5B3);
  static Color get successText => successTextHighContrast;
  static Color get successTextHighContrast => _isDarkMode
      ? darkSuccessText
      : Color.alphaBlend(
          lightTextPrimary.withValues(alpha: 0.2),
          lightSuccessText,
        );
  static const Color lightWarningText = Color(0xFF8A6100);
  static const Color darkWarningText = Color(0xFFFFD12A);
  static Color get warningText =>
      _themeColor(lightWarningText, darkWarningText);
  static const Color lightRatingStar = Color(0xFFFFD12A);
  static const Color darkRatingStar = Color(0xFFFFD12A);
  static Color get ratingStar => _themeColor(lightRatingStar, darkRatingStar);
  static const Color lightErrorText = Color(0xFFC86D86);
  static const Color darkErrorText = Color(0xFFC86D86);
  static const Color errorActionSurface = lightErrorText;
  static const Color logoutRed = Color(0xFFD32F2F);
  static const Color alertBadgeRed = Color(0xFFD32F2F);
  static const Color lightLogoutText = Color(0xFFC62828);
  static const Color darkLogoutText = Color(0xFFFF6B6B);
  static Color get logoutText => _themeColor(lightLogoutText, darkLogoutText);
  static const Color logoutForeground = Colors.white;
  static Color get errorText => errorTextHighContrast;
  static Color get errorTextHighContrast => _isDarkMode
      ? Color.alphaBlend(darkTextPrimary.withValues(alpha: 0.1), darkErrorText)
      : Color.alphaBlend(
          lightTextPrimary.withValues(alpha: 0.3),
          lightErrorText,
        );
  static const Color lightSuccessSurface = lightSuccessText;
  static const Color darkSuccessSurface = Color(0xFF145C52);
  static Color get successSurface =>
      _themeColor(lightSuccessSurface, darkSuccessSurface);
  static Color get successSurfaceForeground =>
      _isDarkMode ? darkTextPrimary : Colors.black;
  static const Color discountYellow = Color(0xFFC86D86);
  static const Color discountBerry = discountYellow;
  static const Color accentTeal = success;
  static const Color lightAccentTealLight = lightAccentSoft;
  static const Color darkAccentTealLight = darkAccentSoft;
  static Color get accentTealLight =>
      _themeColor(lightAccentTealLight, darkAccentTealLight);

  static const Color lightAccentSoft = Color(0xFFC9B5E3);
  static const Color darkAccentSoft = Color(0xFF292333);
  static Color get accentSoft => _themeColor(lightAccentSoft, darkAccentSoft);
  static Color get primaryAccent => primary;
  static const Color secondaryAccent = success;

  static const Color lightBackground = Color(0xFFF2EDF8);
  static const Color darkBackground = Color(0xFF17141F);
  static const Color discountForeground = Color(0xFF3A1127);
  static const Color lightCardSurface = Color(0xFFFFFFFF);
  static const Color darkCardSurface = Color(0xFF211B2A);
  static const Color darkElevatedSurface = Color(0xFF292333);
  static const Color darkInputSurface = darkElevatedSurface;
  static const Color lightBorder = Color(0xFFE4DCEB);
  static const Color darkBorder = Color(0xFF3B3247);
  static const Color lightBorderFocused = lightPrimary;
  static const Color darkBorderFocused = darkPrimary;
  static Color get background => _themeColor(lightBackground, darkBackground);
  static Color get cardSurface =>
      _themeColor(lightCardSurface, darkCardSurface);
  static Color get appBarSurface =>
      _isDarkMode ? darkCardSurface : lightPrimary;
  static Color get appBarForeground =>
      _isDarkMode ? darkTextPrimary : Colors.white;
  static Color get imageScrim => _isDarkMode ? Colors.black : Colors.white;
  static Color get inputSurface =>
      _themeColor(lightBackground, darkInputSurface);
  static Color get border => _themeColor(lightBorder, darkBorder);
  static Color get borderFocused =>
      _themeColor(lightBorderFocused, darkBorderFocused);
  static Color get borderError => errorTextHighContrast;
  static Color get sectionSurface =>
      _themeColor(lightCardSurface, darkBackground);
  static Color get selectedCategorySurface =>
      _themeColor(lightBackground, darkInputSurface);

  static const Color lightTextPrimary = Color(0xFF292433);
  static const Color darkTextPrimary = Color(0xFFF4EFF8);
  static const Color lightTextSecondary = Color(0xFF827A8D);
  static const Color darkTextSecondary = Color(0xFFB6AABD);
  static const Color lightTextMuted = lightTextSecondary;
  static const Color darkTextMuted = darkTextSecondary;

  static Color get textPrimary =>
      _themeColor(lightTextPrimary, darkTextPrimary);
  static Color get textSecondary => textSecondaryHighContrast;
  static Color get textMuted => textSecondary;
  static Color get lightTextSecondaryHighContrast => Color.alphaBlend(
    lightTextPrimary.withValues(alpha: 0.2),
    lightTextSecondary,
  );
  static Color get textSecondaryHighContrast =>
      _isDarkMode ? darkTextSecondary : lightTextSecondaryHighContrast;
  static const Color lightStockAvailableBg = lightBackground;
  static const Color darkStockAvailableBg = darkAccentSoft;
  static Color get stockAvailableBg =>
      _themeColor(lightStockAvailableBg, darkStockAvailableBg);
  static Color get stockAvailableText => successText;
  static const Color lightStockLowBg = Color(0xFFFFE97A);
  static const Color darkStockLowBg = darkAccentSoft;
  static Color get stockLowBg => _themeColor(lightStockLowBg, darkStockLowBg);
  static Color get stockLowText => warningText;
  static const Color lightStockEmptyBg = lightBackground;
  static const Color darkStockEmptyBg = darkInputSurface;
  static Color get stockEmptyBg =>
      _themeColor(lightStockEmptyBg, darkStockEmptyBg);
  static Color get stockEmptyText => textSecondary;

  static const Color lightElectronicsSurface = Color(0xFFE8EFF8);
  static const Color darkElectronicsSurface = Color(0xFF273347);
  static const Color lightAccessoriesSurface = Color(0xFFF0E9F7);
  static const Color darkAccessoriesSurface = Color(0xFF352A40);
  static const Color lightClothingSurface = Color(0xFFF7EAF0);
  static const Color darkClothingSurface = Color(0xFF3A2935);
  static const Color lightElectronicsForeground = Color(0xFF526F9A);
  static const Color darkElectronicsForeground = Color(0xFFA9C6EA);
  static const Color lightAccessoriesForeground = Color(0xFF755A91);
  static const Color darkAccessoriesForeground = Color(0xFFD0B9E7);
  static const Color lightClothingForeground = Color(0xFFA15F7D);
  static const Color darkClothingForeground = Color(0xFFE4B4C7);

  static Color categorySurface(String category) {
    final normalized = category.toLowerCase();
    if (normalized.contains('elektr')) {
      return _themeColor(lightElectronicsSurface, darkElectronicsSurface);
    }
    if (normalized.contains('akses')) {
      return _themeColor(lightAccessoriesSurface, darkAccessoriesSurface);
    }
    if (normalized.contains('paka')) {
      return _themeColor(lightClothingSurface, darkClothingSurface);
    }
    return cardSurface;
  }

  static Color categoryForeground(String category) {
    final normalized = category.toLowerCase();
    if (normalized.contains('elektr')) {
      return _isDarkMode
          ? darkElectronicsForeground
          : _lightCategoryForeground(lightElectronicsForeground);
    }
    if (normalized.contains('akses')) {
      return _isDarkMode
          ? darkAccessoriesForeground
          : _lightCategoryForeground(lightAccessoriesForeground);
    }
    if (normalized.contains('paka')) {
      return _isDarkMode
          ? darkClothingForeground
          : _lightCategoryForeground(lightClothingForeground);
    }
    return textPrimary;
  }

  static Color _lightCategoryForeground(Color color) =>
      Color.alphaBlend(lightTextPrimary.withValues(alpha: 0.15), color);
}
