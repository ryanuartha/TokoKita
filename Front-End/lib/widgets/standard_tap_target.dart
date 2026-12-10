import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';
import '../theme/app_radii.dart';

class StandardTapTarget extends StatefulWidget {
  const StandardTapTarget({
    super.key,
    required this.onTap,
    required this.child,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(AppRadii.control),
    ),
  });

  final VoidCallback? onTap;
  final Widget child;
  final BorderRadius borderRadius;

  @override
  State<StandardTapTarget> createState() => _StandardTapTargetState();
}

class _StandardTapTargetState extends State<StandardTapTarget> {
  bool _isPressed = false;

  void _setPressed(bool isPressed) {
    if (widget.onTap == null || _isPressed == isPressed) return;
    setState(() => _isPressed = isPressed);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = AppMotion.reduceMotion(context);

    return Material(
      type: MaterialType.transparency,
      borderRadius: widget.borderRadius,
      child: InkWell(
        onTap: widget.onTap,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        borderRadius: widget.borderRadius,
        splashFactory: Theme.of(context).splashFactory,
        splashColor: Theme.of(context).colorScheme.onSurface
            .withValues(alpha: 0.08),
        child: AnimatedScale(
          scale: _isPressed && !reduceMotion ? AppMotion.pressScale : 1,
          duration: AppMotion.duration(context, AppMotion.buttonPress),
          curve: AppMotion.buttonFeedbackCurve,
          child: widget.child,
        ),
      ),
    );
  }
}
