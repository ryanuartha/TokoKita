import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/supabase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radii.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../widgets/app_back_button.dart';
import '../widgets/auth_background.dart';
import '../widgets/standard_tap_target.dart';
import '../widgets/theme_stable_input.dart';
import 'product_dashboard.dart';
import 'register_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool _obscurePassword = true;
  bool _showValidationErrors = false;
  final Set<String> _dismissedValidationErrors = {};
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _resetEmailController = TextEditingController();

  String? get _emailError {
    if (!_showValidationErrors ||
        _dismissedValidationErrors.contains('email')) {
      return null;
    }
    if (_emailController.text.trim().isEmpty) return 'Masukkan email.';
    if (!isValidAuthEmail(_emailController.text)) {
      return 'Alamat email belum valid. Periksa kembali.';
    }
    return null;
  }

  String? get _passwordError {
    if (!_showValidationErrors ||
        _dismissedValidationErrors.contains('password')) {
      return null;
    }
    if (_passwordController.text.isEmpty) {
      return 'Masukkan kata sandi.';
    }
    if (_passwordController.text.length < 6) {
      return 'Kata sandi harus berisi minimal 6 karakter.';
    }
    return null;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _resetEmailController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (_emailController.text.trim().isEmpty ||
        !isValidAuthEmail(_emailController.text) ||
        _passwordController.text.length < 6) {
      setState(() {
        _showValidationErrors = true;
        _dismissedValidationErrors.clear();
      });
      return;
    }

    setState(() => _showValidationErrors = false);

    final userEmail = _emailController.text.trim().toLowerCase();
    try {
      final response = await supabaseClient.auth.signInWithPassword(
        email: userEmail,
        password: _passwordController.text,
      );
      final user = response.user;
      if (user == null || response.session == null) {
        throw const AuthException('Sesi masuk tidak berhasil dibuat.');
      }
      final metadataName = user.userMetadata?['full_name'];
      final userName = metadataName is String && metadataName.trim().isNotEmpty
          ? metadataName.trim()
          : userEmail.split('@').first;
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              ProductDashboard(userName: userName, userEmail: userEmail),
        ),
      );
    } on AuthException catch (error) {
      if (!mounted) return;
      AppMotion.showSnackBar(
        context,
        SnackBar(
          content: Text(
            error.code == 'email_not_confirmed'
                ? 'Konfirmasi email dulu sebelum masuk.'
                : 'Email atau kata sandi salah. Coba periksa lagi.',
          ),
        ),
      );
    }
  }

  void _dismissFieldWarnings() {
    if (!_showValidationErrors) {
      return;
    }
    setState(() {
      _dismissedValidationErrors.addAll(['email', 'password']);
    });
  }

  void _handleBack() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }

    navigator.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) =>
            const ProductDashboard(userName: 'Pengunjung', isGuest: true),
      ),
    );
  }

  Future<void> _showForgotPasswordDialog() async {
    _resetEmailController.text = _emailController.text.trim();
    final email = await showDialog<String>(
      context: context,
      animationStyle: AppMotion.dialogAnimation(context),
      builder: (dialogContext) => AppMotion.dialogScaleTransition(
        AlertDialog(
          key: const ValueKey('forgot-password-dialog'),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.modal),
          ),
          title: const Text('Lupa kata sandi?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Masukkan email akun. Kami akan mengirim tautan untuk mengatur ulang kata sandi.',
              ),
              const SizedBox(height: 12),
              ThemeStableInput(
                child: TextField(
                  key: const ValueKey('password-reset-email'),
                  controller: _resetEmailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email akun'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 48),
                overlayColor: AppColors.textPrimary.withValues(alpha: 0.6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadii.control),
                ),
              ),
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            TextButton(
              key: const ValueKey('password-reset-cta'),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 48),
                overlayColor: AppColors.textPrimary.withValues(alpha: 0.6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadii.control),
                ),
              ),
              onPressed: () => Navigator.pop(
                dialogContext,
                _resetEmailController.text.trim(),
              ),
              child: const Text('Kirim tautan'),
            ),
          ],
        ),
      ),
    );
    if (email == null || !mounted) return;
    if (!isValidAuthEmail(email)) {
      AppMotion.showSnackBar(
        context,
        const SnackBar(content: Text('Masukkan email yang valid.')),
      );
      return;
    }
    try {
      await supabaseClient.auth.resetPasswordForEmail(email.trim());
      if (!mounted) return;
      AppMotion.showSnackBar(
        context,
        const SnackBar(
          content: Text(
            'Jika email terdaftar, kami akan mengirim tautan untuk mengatur ulang kata sandi.',
          ),
        ),
      );
    } on AuthException {
      if (!mounted) return;
      AppMotion.showSnackBar(
        context,
        const SnackBar(
          content: Text('Tautan pemulihan gagal dikirim. Coba lagi.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final backgroundColor = Theme.of(context).brightness == Brightness.dark
        ? AppColors.darkBackground
        : AppColors.lightBackground;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuthBackground(
        backgroundColor: backgroundColor,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: double.infinity,
                height: AppBackButton.toolbarHeight,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    width: AppBackButton.leadingWidth,
                    height: AppBackButton.toolbarHeight,
                    child: Center(
                      child: IconButton(
                        key: const ValueKey('login-close-button'),
                        tooltip: 'Tutup',
                        constraints: const BoxConstraints(
                          minWidth: AppBackButton.buttonSize,
                          minHeight: AppBackButton.buttonSize,
                        ),
                        padding: const EdgeInsets.all(8),
                        onPressed: _handleBack,
                        icon: Icon(
                          Icons.close,
                          size: AppBackButton.iconSize,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final minContentHeight = constraints.maxHeight > 48
                        ? constraints.maxHeight - 48
                        : 0.0;
                    return SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.screenPadding,
                        vertical: AppSpacing.largeSpacing,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: minContentHeight,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 360),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const AuthHeader(
                                  title: 'Selamat datang kembali',
                                  subtitle: 'Masuk untuk melanjutkan belanja dan memantau pesanan.',
                                  logoAbove: true,
                                ),
                                const SizedBox(height: AppSpacing.largeSpacing),
                                AuthCard(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const AuthFieldLabel('Email'),
                                      ThemeStableInput(
                                        child: TextFormField(
                                          controller: _emailController,
                                          keyboardType:
                                              TextInputType.emailAddress,
                                          textInputAction: TextInputAction.next,
                                          onChanged: (_) => setState(() {}),
                                          onTap: _dismissFieldWarnings,
                                          style: AppTypography.bodyRegular,
                                          decoration: authInputDecoration(
                                            hint:
                                                _emailController.text
                                                    .trim()
                                                    .isEmpty
                                                ? _emailError ??
                                                      'nama@domain.com'
                                                : 'nama@domain.com',
                                            icon: Icons.mail_outline_rounded,
                                            hasError: _emailError != null,
                                            errorText:
                                                _emailController.text
                                                    .trim()
                                                    .isEmpty
                                                ? null
                                                : _emailError,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(
                                        height: AppSpacing.itemSpacing,
                                      ),
                                      const AuthFieldLabel('Kata Sandi'),
                                      ThemeStableInput(
                                        child: TextFormField(
                                          controller: _passwordController,
                                          obscureText: _obscurePassword,
                                          textInputAction: TextInputAction.done,
                                          onChanged: (_) => setState(() {}),
                                          onTap: _dismissFieldWarnings,
                                          onFieldSubmitted: (_) =>
                                              _handleLogin(),
                                          style: AppTypography.bodyRegular,
                                          decoration: authInputDecoration(
                                            hint:
                                                _passwordController.text.isEmpty
                                                ? _passwordError ??
                                                      'Masukkan kata sandi'
                                                : 'Masukkan kata sandi',
                                            icon: Icons.lock_outline_rounded,
                                            hasError: _passwordError != null,
                                            errorText:
                                                _passwordController.text.isEmpty
                                                ? null
                                                : _passwordError,
                                            suffixIcon: IconButton(
                                              tooltip: _obscurePassword
                                                  ? 'Tampilkan kata sandi'
                                                  : 'Sembunyikan kata sandi',
                                              icon: Icon(
                                                _obscurePassword
                                                    ? Icons
                                                          .visibility_off_rounded
                                                    : Icons.visibility_rounded,
                                                size: 18,
                                                color: AppColors.textSecondary,
                                              ),
                                              onPressed: () => setState(
                                                () => _obscurePassword =
                                                    !_obscurePassword,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: TextButton(
                                          key: const ValueKey(
                                            'forgot-password-button',
                                          ),
                                          onPressed: _showForgotPasswordDialog,
                                          style: TextButton.styleFrom(
                                            minimumSize: const Size(48, 48),
                                            padding: EdgeInsets.zero,
                                            overlayColor: AppColors.textPrimary
                                                .withValues(alpha: 0.6),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    AppRadii.control,
                                                  ),
                                            ),
                                          ),
                                          child: Text(
                                            'Lupa kata sandi?',
                                            style: AppTypography.authLink,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(
                                        height: AppSpacing.sectionSpacing,
                                      ),
                                      StandardTapTarget(
                                        onTap: _handleLogin,
                                        child: Ink(
                                          key: const ValueKey(
                                            'auth-primary-cta',
                                          ),
                                          height: 48,
                                          decoration: BoxDecoration(
                                            color:
                                                AppColors.primaryActionSurface,
                                            borderRadius: BorderRadius.circular(
                                              AppRadii.control,
                                            ),
                                          ),
                                          child: Center(
                                            child: Text(
                                              'MASUK',
                                              style: AppTypography
                                                  .authButtonLabel
                                                  .copyWith(
                                                    color: AppColors
                                                        .primaryForeground,
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(
                                  height: AppSpacing.sectionSpacing,
                                ),
                                Center(
                                  child: Wrap(
                                    alignment: WrapAlignment.center,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 0,
                                    children: [
                                      Text(
                                        'Belum punya akun? ',
                                        style: AppTypography.authSecondary,
                                      ),
                                      TextButton(
                                        style: TextButton.styleFrom(
                                          foregroundColor:
                                              AppColors.primaryText,
                                          overlayColor: AppColors.textPrimary
                                              .withValues(alpha: 0.6),
                                          minimumSize: const Size(0, 48),
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          padding: EdgeInsets.zero,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              AppRadii.control,
                                            ),
                                          ),
                                        ),
                                        onPressed: () => Navigator.push(
                                          context,
                                          MaterialPageRoute<void>(
                                            builder: (_) =>
                                                const RegisterScreen(),
                                          ),
                                        ),
                                        child: Text(
                                          'Daftar',
                                          style: AppTypography.authLink,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.smallSpacing),
                                Center(
                                  child: Text(
                                    '© 2026 TokoKita',
                                    textAlign: TextAlign.center,
                                    style: AppTypography.authFootnote,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
