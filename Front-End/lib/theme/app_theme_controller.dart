import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import '../data/supabase_client.dart';

class AppThemeController extends ChangeNotifier {
  AppThemeController._();

  static final AppThemeController instance = AppThemeController._();

  bool _isDarkMode = false;
  bool _isThemeChangePending = false;
  int _themeChangeRevision = 0;

  bool get isDarkMode => _isDarkMode;
  bool get isThemeChangePending => _isThemeChangePending;

  ThemeMode get themeMode => _isDarkMode ? ThemeMode.dark : ThemeMode.light;

  void initialize(bool isDarkMode) {
    _isDarkMode = isDarkMode;
    _isThemeChangePending = false;
    _themeChangeRevision++;
    AppColors.setDarkMode(isDarkMode);
    updateSystemUiOverlayStyle();
  }

  Future<bool> setDarkMode(bool isDarkMode) async {
    if (isDarkMode == _isDarkMode) return true;

    if (isSupabaseConfigured && supabaseClient.auth.currentUser != null) {
      try {
        final userId = supabaseClient.auth.currentUser!.id;
        final updated = await supabaseClient
            .from('profiles')
            .update({'theme_mode': isDarkMode ? 'dark' : 'light'})
            .eq('id', userId)
            .select('id');
        if (updated.isEmpty) return false;
      } on Exception {
        return false;
      }
    }

    final themeChangeRevision = ++_themeChangeRevision;
    _isThemeChangePending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_themeChangeRevision == themeChangeRevision) {
        _isThemeChangePending = false;
        notifyListeners();
      }
    });
    _isDarkMode = isDarkMode;
    AppColors.setDarkMode(isDarkMode);
    updateSystemUiOverlayStyle();
    notifyListeners();
    return true;
  }

  void updateSystemUiOverlayStyle() {
    final isDark = _isDarkMode;
    final navigationBarColor = AppColors.cardSurface;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: AppColors.appBarSurface,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: navigationBarColor,
        systemNavigationBarIconBrightness: isDark
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarDividerColor: navigationBarColor,
        systemNavigationBarContrastEnforced: false,
      ),
    );
  }
}
