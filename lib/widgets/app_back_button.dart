import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

class AppBackButton extends StatelessWidget {
  static const double toolbarHeight = 64;
  static const double leadingWidth = 56;
  static const double buttonSize = 48;
  static const double iconSize = 24;

  const AppBackButton({
    super.key,
    required this.onPressed,
    this.color,
    this.buttonKey,
    this.tooltip = 'Kembali',
  });

  final VoidCallback onPressed;
  final Color? color;
  final Key? buttonKey;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: leadingWidth,
      height: toolbarHeight,
      child: Center(
        child: IconButton(
          key: buttonKey,
          tooltip: tooltip,
          constraints: const BoxConstraints(
            minWidth: buttonSize,
            minHeight: buttonSize,
          ),
          padding: const EdgeInsets.all(8),
          onPressed: onPressed,
          icon: Icon(
            Icons.arrow_back,
            size: iconSize,
            color: color ?? AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
