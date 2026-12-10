import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radii.dart';

const double _maxAppBottomSheetWidth = 720;

Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
}) {
  final mediaQuery = MediaQuery.of(context);
  final availableHeight =
      mediaQuery.size.height -
      mediaQuery.viewPadding.top -
      mediaQuery.viewPadding.bottom;
  final maxHeight = availableHeight * 0.88;
  final bottomInset = mediaQuery.viewInsets.bottom > 0
      ? 0.0
      : mediaQuery.viewPadding.bottom;

  return showModalBottomSheet<T>(
    context: context,
    sheetAnimationStyle: AppMotion.bottomSheetAnimation(context),
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: backgroundColor ?? AppColors.cardSurface,
    elevation: 0,
    constraints: BoxConstraints(
      maxWidth: _maxAppBottomSheetWidth,
      maxHeight: maxHeight,
    ),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.modal)),
    ),
    builder: (sheetContext) => MediaQuery.removePadding(
      context: sheetContext,
      removeBottom: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: _maxAppBottomSheetWidth,
          maxHeight: maxHeight,
        ),
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: _maxAppBottomSheetWidth,
              maxHeight: maxHeight - bottomInset,
            ),
            child: builder(sheetContext),
          ),
        ),
      ),
    ),
  );
}
