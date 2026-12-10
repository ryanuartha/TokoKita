import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/supabase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radii.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../widgets/auth_background.dart';
import '../widgets/app_back_button.dart';
import '../widgets/standard_tap_target.dart';
import '../widgets/theme_stable_input.dart';
import 'product_dashboard.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  bool _obscurePassword = true;
  bool _agreeTerms = false;
  bool _showValidationErrors = false;
  final Set<String> _dismissedValidationErrors = {};
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  String? get _nameError =>
      _showValidationErrors &&
          !_dismissedValidationErrors.contains('name') &&
          _nameController.text.trim().isEmpty
      ? 'Masukkan nama lengkap.'
      : null;

  String? get _emailError {
    if (!_showValidationErrors ||
        _dismissedValidationErrors.contains('email')) {
      return null;
    }
    if (_emailController.text.trim().isEmpty) {
      return 'Masukkan email.';
    }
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

  String? get _confirmPasswordError {
    if (!_showValidationErrors ||
        _dismissedValidationErrors.contains('confirmPassword')) {
      return null;
    }
    if (_confirmPasswordController.text.isEmpty) {
      return 'Ulangi kata sandi.';
    }
    if (_confirmPasswordController.text != _passwordController.text) {
      return 'Kedua kata sandi belum cocok.';
    }
    return null;
  }

  String? get _termsError {
    if (!_showValidationErrors ||
        _agreeTerms ||
        _dismissedValidationErrors.contains('terms') ||
        _nameError != null ||
        _emailError != null ||
        _passwordError != null ||
        _confirmPasswordError != null) {
      return null;
    }
    return 'Setujui syarat dan ketentuan untuk melanjutkan.';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    setState(() {
      _showValidationErrors = true;
      _dismissedValidationErrors.clear();
    });

    final name = _nameController.text.trim();
    final email = _emailController.text.trim();

    if (_nameError != null ||
        _emailError != null ||
        _passwordError != null ||
        _confirmPasswordError != null ||
        !_agreeTerms) {
      return;
    }

    setState(() => _showValidationErrors = false);
    try {
      final response = await supabaseClient.auth.signUp(
        email: email.trim().toLowerCase(),
        password: _passwordController.text,
        data: {'full_name': name},
        emailRedirectTo: supabaseAuthCallbackUrl,
      );
      if (response.user == null) {
        throw const AuthException('Akun tidak berhasil dibuat.');
      }
      if (response.session == null) {
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          animationStyle: AppMotion.dialogAnimation(context),
          builder: (dialogContext) => AppMotion.dialogScaleTransition(
            AlertDialog(
              title: const Text('Konfirmasi email'),
              content: Text(
                'Kami mengirim tautan konfirmasi ke ${email.trim()}. Buka tautannya untuk mengaktifkan akun, lalu masuk.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Mengerti'),
                ),
              ],
            ),
          ),
        );
        if (mounted) Navigator.pop(context);
        return;
      }
    } on AuthException {
      if (!mounted) return;
      AppMotion.showSnackBar(
        context,
        const SnackBar(
          content: Text(
            'Akun belum bisa dibuat. Periksa kembali data yang dimasukkan, lalu coba lagi.',
          ),
        ),
      );
      return;
    }

    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            ProductDashboard(userName: name, userEmail: email.trim()),
      ),
      (route) => false,
    );
  }

  void _dismissFieldWarnings() {
    if (!_showValidationErrors) {
      return;
    }
    setState(() {
      _dismissedValidationErrors.addAll([
        'name',
        'email',
        'password',
        'confirmPassword',
      ]);
    });
  }

  void _showTermsDialog() {
    showDialog<void>(
      context: context,
      animationStyle: AppMotion.dialogAnimation(context),
      builder: (ctx) => AppMotion.dialogScaleTransition(
        AlertDialog(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.modal),
          ),
          title: Text(
            'Syarat dan Ketentuan TokoKita',
            style: AppTypography.sectionTitle,
          ),
          content: SingleChildScrollView(
            child: Text(
              '1. Data akun digunakan untuk menjalankan layanan TokoKita.\n\n'
              '2. Gunakan alamat email dan nomor telepon yang aktif.\n\n'
              '3. Ajukan retur maksimal 7 hari setelah pesanan diterima.\n\n'
              '4. Buat kata sandi yang kuat dan jangan gunakan kembali kata sandi dari akun lain.',
              style: AppTypography.authSupporting,
            ),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                overlayColor: AppColors.textPrimary.withValues(alpha: 0.6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadii.control),
                ),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Tutup'),
            ),
          ],
        ),
      ),
    );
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
                  alignment: Alignment.centerLeft,
                  child: AppBackButton(
                    buttonKey: const ValueKey('register-back-button'),
                    onPressed: () => Navigator.pop(context),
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
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const AuthHeader(
                                  title: 'Buat akun TokoKita',
                                  subtitle: 'Buat akun untuk menyimpan alamat dan memantau pesanan.',
                                  logoAbove: true,
                                  showBrandName: false,
                                ),
                                const SizedBox(height: AppSpacing.largeSpacing),
                                AuthCard(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const AuthFieldLabel('Nama lengkap'),
                                      ThemeStableInput(
                                        child: TextFormField(
                                          controller: _nameController,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          textInputAction: TextInputAction.next,
                                          onChanged: (_) => setState(() {}),
                                          onTap: _dismissFieldWarnings,
                                          style: AppTypography.bodyRegular,
                                          decoration: authInputDecoration(
                                            hint:
                                                _nameError ??
                                                'Nama lengkap',
                                            icon: Icons.person_outline_rounded,
                                            hasError: _nameError != null,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(
                                        height: AppSpacing.itemSpacing,
                                      ),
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
                                      const AuthFieldLabel('Kata sandi'),
                                      ThemeStableInput(
                                        child: TextFormField(
                                          controller: _passwordController,
                                          obscureText: _obscurePassword,
                                          textInputAction: TextInputAction.next,
                                          onChanged: (_) => setState(() {}),
                                          onTap: _dismissFieldWarnings,
                                          style: AppTypography.bodyRegular,
                                          decoration: authInputDecoration(
                                            hint:
                                                _passwordController.text.isEmpty
                                                ? (_passwordError ??
                                                      'Minimal 6 karakter')
                                                : 'Minimal 6 karakter',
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
                                      const SizedBox(
                                        height: AppSpacing.itemSpacing,
                                      ),
                                      const AuthFieldLabel('Ulangi kata sandi'),
                                      ThemeStableInput(
                                        child: TextFormField(
                                          controller:
                                              _confirmPasswordController,
                                          obscureText: _obscurePassword,
                                          textInputAction: TextInputAction.done,
                                          onChanged: (_) => setState(() {}),
                                          onTap: _dismissFieldWarnings,
                                          onFieldSubmitted: (_) =>
                                              _handleRegister(),
                                          style: AppTypography.bodyRegular,
                                          decoration: authInputDecoration(
                                            hint:
                                                _confirmPasswordController
                                                    .text
                                                    .isEmpty
                                                ? (_confirmPasswordError ??
                                                      'Ulangi kata sandi')
                                                : 'Ulangi kata sandi',
                                            icon: Icons.lock_reset_rounded,
                                            hasError:
                                                _confirmPasswordError != null,
                                            errorText:
                                                _confirmPasswordController
                                                    .text
                                                    .isEmpty
                                                ? null
                                                : _confirmPasswordError,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          SizedBox(
                                            width: 48,
                                            height: 48,
                                            child: Semantics(
                                              label: 'Setujui syarat dan ketentuan TokoKita',
                                              child: Checkbox(
                                                value: _agreeTerms,
                                                activeColor: AppColors.primary,
                                                checkColor:
                                                    AppColors.primaryForeground,
                                                overlayColor:
                                                    WidgetStateProperty.resolveWith(
                                                      (states) {
                                                        if (states.contains(
                                                          WidgetState.pressed,
                                                        )) {
                                                          return AppColors
                                                              .textPrimary
                                                              .withValues(
                                                                alpha: 0.06,
                                                              );
                                                        }
                                                        return Colors
                                                            .transparent;
                                                      },
                                                    ),
                                                materialTapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                                visualDensity:
                                                    VisualDensity.compact,
                                                onChanged: (value) {
                                                  setState(() {
                                                    _agreeTerms =
                                                        value ?? false;
                                                    _dismissedValidationErrors
                                                        .add('terms');
                                                  });
                                                },
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: TextButton(
                                              onPressed: _showTermsDialog,
                                              style: TextButton.styleFrom(
                                                foregroundColor:
                                                    AppColors.primary,
                                                overlayColor: AppColors
                                                    .textPrimary
                                                    .withValues(alpha: 0.6),
                                                minimumSize:
                                                    const Size.fromHeight(48),
                                                padding: EdgeInsets.zero,
                                                alignment: Alignment.centerLeft,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        AppRadii.control,
                                                      ),
                                                ),
                                              ),
                                              child: RichText(
                                                text: TextSpan(
                                                  style: AppTypography
                                                      .authSupporting,
                                                  children: [
                                                    const TextSpan(
                                                      text:
                                                          'Saya setuju dengan ',
                                                    ),
                                                    TextSpan(
                                                      text: 'syarat dan ketentuan',
                                                      style: AppTypography
                                                          .authLink
                                                          .copyWith(
                                                            decoration:
                                                                TextDecoration
                                                                    .underline,
                                                          ),
                                                    ),
                                                    const TextSpan(
                                                      text: ' TokoKita.',
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (_termsError != null) ...[
                                        const SizedBox(
                                          height: AppSpacing.smallSpacing,
                                        ),
                                        Text(
                                          _termsError!,
                                          style: AppTypography.authSupporting
                                              .copyWith(
                                                color: AppColors
                                                    .errorTextHighContrast,
                                              ),
                                        ),
                                      ],
                                      const SizedBox(height: 16),
                                      StandardTapTarget(
                                        onTap: _handleRegister,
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
                                              'DAFTAR',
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
                                        'Sudah punya akun? ',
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
                                        onPressed: () => Navigator.pop(context),
                                        child: Text(
                                          'Masuk',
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
