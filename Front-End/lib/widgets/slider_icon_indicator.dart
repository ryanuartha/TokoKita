import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';

class SliderIconIndicator extends StatelessWidget {
  const SliderIconIndicator({
    super.key,
    required this.itemCount,
    required this.currentIndex,
    this.isInsideBanner = false,
    this.activeIcon = Icons.local_fire_department_rounded,
    this.onTap,
  });

  final int itemCount;
  final int currentIndex;
  final bool isInsideBanner;
  final IconData activeIcon;
  final ValueChanged<int>? onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: List.generate(itemCount, (index) {
        final distance = (currentIndex - index).abs();
        final isActive = index == currentIndex;

        double size;
        Color bgColor;
        Color iconColor;

        if (isActive) {
          size = 18.0;
          bgColor = isInsideBanner ? AppColors.cardSurface : AppColors.primary;
          iconColor = isInsideBanner
              ? AppColors.primary
              : AppColors.primaryForeground;
        } else {
          size = 6.0;
          if (distance == 1) {
            bgColor = isInsideBanner
                ? AppColors.textPrimary.withValues(alpha: 0.5)
                : AppColors.border;
          } else {
            bgColor = isInsideBanner
                ? AppColors.textPrimary.withValues(alpha: 0.25)
                : AppColors.border;
          }
          iconColor = Colors.transparent;
        }

        return Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap != null ? () => onTap!(index) : null,
            customBorder: const CircleBorder(),
            splashColor: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: 0.08),
            child: AnimatedContainer(
              duration: AppMotion.duration(context, AppMotion.bannerTransition),
              curve: AppMotion.stateChangeCurve,
              width: size,
              height: size,
              margin: const EdgeInsets.symmetric(horizontal: 4.0),
              decoration: BoxDecoration(color: bgColor, shape: BoxShape.circle),
              child: isActive
                  ? Center(
                      child: Icon(activeIcon, size: 12.0, color: iconColor),
                    )
                  : null,
            ),
          ),
        );
      }),
    );
  }
}
