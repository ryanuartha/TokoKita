import 'dart:async';
import 'dart:ui';

import 'package:app_links/app_links.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'data/app_error_reporter.dart';
import 'data/product_link.dart';
import 'data/push_notification_service.dart';
import 'data/firebase_backend.dart';
import 'screens/product_dashboard.dart';
import 'theme/app_motion.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'theme/app_theme_controller.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    unawaited(AppErrorReporter.report('flutter', details.exception));
  };
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    unawaited(AppErrorReporter.report('platform', error));
    return true;
  };
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
  ]);

  try {
    await initializeFirebase();
    await PushNotificationService.initialize();
  } on Exception catch (error) {
    runApp(FirebaseSetupApp(error: error.toString()));
    return;
  }

  final user = firebaseClient.auth.currentUser;
  var isDarkMode = false;
  if (user != null) {
    try {
      final profile = await firebaseClient
          .from('profiles')
          .select('theme_mode')
          .eq('id', user.id)
          .maybeSingle();
      isDarkMode = profile?['theme_mode'] == 'dark';
    } on Exception catch (error) {
      runApp(
        FirebaseSetupApp(error: 'Preferensi akun belum dapat dimuat: $error'),
      );
      return;
    }
  }
  final savedUserEmail = user?.email ?? '';
  final metadataName = user?.userMetadata['full_name'];
  final savedUserName = metadataName is String && metadataName.trim().isNotEmpty
      ? metadataName.trim()
      : savedUserEmail.contains('@')
      ? savedUserEmail.split('@').first
      : 'Pengunjung';

  AppThemeController.instance.initialize(isDarkMode);

  runApp(
    TokoKitaApp(
      isLoggedIn: user != null,
      savedUserName: savedUserName,
      savedUserEmail: savedUserEmail,
    ),
  );
}

class FirebaseSetupApp extends StatelessWidget {
  const FirebaseSetupApp({super.key, this.error});

  final String? error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TokoKita - Konfigurasi Backend',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      home: Scaffold(
        backgroundColor: AppColors.lightBackground,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Firebase belum siap',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(color: AppColors.lightTextPrimary),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      error ?? 'Tambahkan konfigurasi Firebase Android ke android/app/google-services.json, lalu jalankan ulang aplikasi.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.lightTextPrimary,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const SelectableText(
                      'flutter run',
                      style: TextStyle(
                        color: AppColors.lightTextPrimary,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TokoKitaApp extends StatefulWidget {
  const TokoKitaApp({
    super.key,
    required this.isLoggedIn,
    required this.savedUserName,
    required this.savedUserEmail,
  });

  final bool isLoggedIn;
  final String savedUserName;
  final String savedUserEmail;

  @override
  State<TokoKitaApp> createState() => _TokoKitaAppState();
}

class _TokoKitaAppState extends State<TokoKitaApp> {
  StreamSubscription<AuthState>? _authSubscription;
  StreamSubscription<Uri>? _linkSubscription;
  late final AppLinks _appLinks;
  late bool _isLoggedIn = widget.isLoggedIn;
  late String _userName = widget.savedUserName;
  late String _userEmail = widget.savedUserEmail;
  String? _userId;
  String? _initialProductId;

  @override
  void initState() {
    super.initState();
    _appLinks = AppLinks();
    unawaited(_handleInitialLink());
    _linkSubscription = _appLinks.uriLinkStream.listen(_handleLink);
    if (isFirebaseConfigured) {
      _userId = firebaseClient.auth.currentUser?.id;
      _authSubscription = firebaseClient.auth.onAuthStateChange.listen(
        _onAuthStateChange,
      );
    }
  }

  Future<void> _handleInitialLink() async {
    try {
      final uri = await _appLinks.getInitialLink();
      if (uri != null) _handleLink(uri);
    } on Exception {
      // A missing or invalid incoming link should not prevent app startup.
    }
  }

  void _handleLink(Uri uri) {
    final productId = ProductLink.productIdFromUri(uri);
    if (productId == null) return;
    setState(() => _initialProductId = productId);
  }

  void _onAuthStateChange(AuthState authState) {
    final user = authState.session?.user;
    if (user == null) {
      if (!_isLoggedIn) return;
      setState(() {
        _isLoggedIn = false;
        _userName = 'Pengunjung';
        _userEmail = '';
        _userId = null;
      });
      return;
    }

    final metadataName = user.userMetadata['full_name'];
    setState(() {
      _isLoggedIn = true;
      _userEmail = user.email ?? '';
      _userName = metadataName is String && metadataName.trim().isNotEmpty
          ? metadataName.trim()
          : _userEmail.contains('@')
          ? _userEmail.split('@').first
          : 'Pengunjung';
      _userId = user.id;
    });
    unawaited(PushNotificationService.syncToken());
  }

  @override
  void dispose() {
    unawaited(_authSubscription?.cancel());
    unawaited(_linkSubscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeController = AppThemeController.instance;
    return AnimatedBuilder(
      animation: themeController,
      builder: (context, _) => MaterialApp(
        key: ValueKey('${_userId ?? 'guest'}-${_initialProductId ?? ''}'),
        title: 'TokoKita',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeController.themeMode,
        themeAnimationDuration: AppMotion.themeTransitionDuration,
        themeAnimationCurve: AppMotion.stateChangeCurve,
        scrollBehavior: const MaterialScrollBehavior(),
        home: _isLoggedIn
            ? ProductDashboard(
                userName: _userName,
                userEmail: _userEmail,
                initialProductId: _initialProductId,
              )
            : ProductDashboard(
                userName: 'Pengunjung',
                userEmail: '',
                isGuest: true,
                initialProductId: _initialProductId,
              ),
      ),
    );
  }
}
