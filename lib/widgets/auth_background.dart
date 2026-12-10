import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radii.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

class AuthBackground extends StatelessWidget {
  const AuthBackground({super.key, required this.child, this.backgroundColor});

  final Widget child;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          key: const ValueKey('auth-theme-background'),
          color: backgroundColor ?? AppColors.background,
        ),
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isPhoneWidth = constraints.maxWidth < 600;
              final columns = isPhoneWidth
                  ? 6
                  : (constraints.maxWidth / 64).ceil();
              final rows = isPhoneWidth
                  ? 12
                  : (constraints.maxHeight / 64).ceil();
              return IgnorePointer(
                child: Column(
                  children: List.generate(
                    rows,
                    (row) => Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: List.generate(
                          columns,
                          (_) => Opacity(
                            opacity: 0.04,
                            child: Image.asset(
                              'assets/images/logo.png',
                              width: 40,
                              height: 40,
                              color: AppColors.primary,
                              colorBlendMode: BlendMode.srcIn,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Material(type: MaterialType.transparency, child: child),
      ],
    );
  }
}

class AuthHeader extends StatelessWidget {
  const AuthHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.logoAbove = false,
    this.showBrandName = true,
  });

  final String title;
  final String subtitle;
  final bool logoAbove;
  final bool showBrandName;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (logoAbove)
          Column(
            children: [
              Image.asset(
                'assets/images/logo.png',
                width: 50,
                height: 50,
                fit: BoxFit.contain,
                color: AppColors.primary,
                colorBlendMode: BlendMode.srcIn,
              ),
              if (showBrandName) ...[
                const SizedBox(height: 8),
                Text('TokoKita', style: AppTypography.authHeading),
              ],
            ],
          )
        else
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/images/logo.png',
                width: 40,
                height: 40,
                fit: BoxFit.contain,
                color: AppColors.primary,
                colorBlendMode: BlendMode.srcIn,
              ),
              const SizedBox(width: 8),
              Text('TokoKita', style: AppTypography.authHeading),
            ],
          ),
        if (title.isNotEmpty || subtitle.isNotEmpty)
          SizedBox(height: logoAbove ? 8 : 18),
        if (title.isNotEmpty) ...[
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTypography.authHeading,
          ),
          if (subtitle.isNotEmpty) const SizedBox(height: 8),
        ],
        if (subtitle.isNotEmpty)
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: AppTypography.authSupporting,
          ),
      ],
    );
  }
}

class AuthCard extends StatelessWidget {
  const AuthCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const ValueKey('auth-card'),
      color: AppColors.cardSurface,
      animationDuration: AppMotion.duration(context, AppMotion.colorTransition),
      borderRadius: BorderRadius.circular(AppRadii.card),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.all(20), child: child),
    );
  }
}

InputDecoration authInputDecoration({
  required String hint,
  required IconData icon,
  Widget? suffixIcon,
  bool hasError = false,
  String? errorText,
}) {
  final borderColor = hasError ? AppColors.borderError : AppColors.border;
  return InputDecoration(
    hintText: hint,
    errorText: errorText,
    hintStyle: TextStyle(
      color: hasError
          ? AppColors.errorTextHighContrast
          : AppColors.textSecondaryHighContrast,
      fontSize: 12,
    ),
    errorStyle: TextStyle(color: AppColors.errorTextHighContrast, fontSize: 12),
    prefixIcon: Icon(icon, size: 18, color: AppColors.textSecondary),
    suffixIcon: suffixIcon == null
        ? null
        : Material(
            key: const ValueKey('auth-input-suffix-material'),
            type: MaterialType.transparency,
            child: suffixIcon,
          ),
    filled: true,
    fillColor: AppColors.inputSurface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
      borderSide: BorderSide(color: borderColor),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
      borderSide: BorderSide(color: borderColor),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
      borderSide: BorderSide(
        color: hasError ? AppColors.borderError : AppColors.borderFocused,
        width: 1,
      ),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
      borderSide: BorderSide(color: AppColors.borderError),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
      borderSide: BorderSide(color: AppColors.borderError, width: 1),
    ),
  );
}

class AuthFieldLabel extends StatelessWidget {
  const AuthFieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.smallSpacing),
      child: Text(text, style: AppTypography.authFieldLabel),
    );
  }
}

bool isValidAuthEmail(String email) {
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim());
}
