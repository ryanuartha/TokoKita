import 'package:material_ui/material_ui.dart';

import 'app_theme_controller.dart';

class AppMotion {
  AppMotion._();

  static const Duration buttonPress = Duration(milliseconds: 120);
  static const Duration iconInteraction = Duration(milliseconds: 160);
  static const Duration favoriteInteraction = Duration(milliseconds: 200);
  static const Duration cartFeedback = Duration(milliseconds: 200);
  static const Duration colorTransition = Duration(milliseconds: 180);
  // InputDecorator uses a framework-owned 167ms focus transition.
  static const Duration inputFocus = Duration(milliseconds: 180);
  static const Duration tabTransition = Duration(milliseconds: 220);
  static const Duration bottomNavigation = Duration(milliseconds: 180);
  static const Duration dialog = Duration(milliseconds: 250);
  static const Duration bottomSheet = Duration(milliseconds: 250);
  static const Duration snackbar = Duration(milliseconds: 220);
  static const Duration themeTransition = Duration.zero;
  static const Duration freeShipping = Duration(milliseconds: 220);
  // MaterialPageRoute keeps platform-native back gestures and uses a 300ms route baseline.
  static const Duration pageTransition = Duration(milliseconds: 300);
  static const Duration heroTransition = Duration(milliseconds: 300);
  static const Duration imageFade = Duration(milliseconds: 180);
  static const Duration bannerTransition = Duration(milliseconds: 300);
  // Scrolling to the top covers a longer distance than a component transition.
  static const Duration scrollToTop = Duration(milliseconds: 350);

  static const double pressScale = 0.98;
  static const double iconScaleMinimum = 0.95;
  static const double favoriteScaleMinimum = 0.90;
  static const double favoriteScaleMaximum = 1.05;
  static const double dialogScaleMinimum = 0.96;

  static const Curve elementEntranceCurve = Curves.easeOutCubic;
  static const Curve elementExitCurve = Curves.easeInCubic;
  static const Curve stateChangeCurve = Curves.easeInOutCubic;
  static const Curve buttonFeedbackCurve = Curves.easeOut;
  static const Curve pageTransitionCurve = Curves.easeInOutCubic;

  static bool reduceMotion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  static Duration get themeTransitionDuration =>
      WidgetsBinding
          .instance
          .platformDispatcher
          .accessibilityFeatures
          .disableAnimations
      ? Duration.zero
      : themeTransition;

  static Duration duration(BuildContext context, Duration duration) =>
      reduceMotion(context) || AppThemeController.instance.isThemeChangePending
      ? Duration.zero
      : duration;

  static AnimationStyle dialogAnimation(BuildContext context) => AnimationStyle(
    duration: duration(context, dialog),
    reverseDuration: duration(context, dialog),
    curve: elementEntranceCurve,
    reverseCurve: elementExitCurve,
  );

  static Widget dialogScaleTransition(Widget child) =>
      _DialogScaleTransition(child: child);

  static AnimationStyle bottomSheetAnimation(BuildContext context) =>
      AnimationStyle(
        duration: duration(context, bottomSheet),
        reverseDuration: duration(context, bottomSheet),
        curve: elementEntranceCurve,
        reverseCurve: elementExitCurve,
      );

  static AnimationStyle snackbarAnimation(BuildContext context) =>
      AnimationStyle(
        duration: duration(context, snackbar),
        reverseDuration: duration(context, snackbar),
        curve: elementEntranceCurve,
        reverseCurve: elementExitCurve,
      );

  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBar(
    BuildContext context,
    SnackBar snackBar,
  ) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.removeCurrentSnackBar();
    return messenger.showSnackBar(
      snackBar,
      snackBarAnimationStyle: snackbarAnimation(context),
    );
  }

  static Widget iconTransition(Widget child, Animation<double> animation) {
    final scale = Tween<double>(
      begin: iconScaleMinimum,
      end: 1,
    ).animate(animation);
    return FadeTransition(
      opacity: animation,
      child: ScaleTransition(scale: scale, child: child),
    );
  }

  static Widget favoriteTransition(Widget child, Animation<double> animation) {
    final scale = Tween<double>(
      begin: favoriteScaleMinimum,
      end: favoriteScaleMaximum,
    ).animate(animation);
    return FadeTransition(
      opacity: animation,
      child: ScaleTransition(scale: scale, child: child),
    );
  }
}

class _DialogScaleTransition extends StatefulWidget {
  const _DialogScaleTransition({required this.child});

  final Widget child;

  @override
  State<_DialogScaleTransition> createState() => _DialogScaleTransitionState();
}

class _DialogScaleTransitionState extends State<_DialogScaleTransition> {
  Animation<double>? _routeAnimation;
  CurvedAnimation? _curvedAnimation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final routeAnimation = ModalRoute.of(context)?.animation;
    if (routeAnimation == _routeAnimation) return;

    _curvedAnimation?.dispose();
    _routeAnimation = routeAnimation;
    _curvedAnimation = routeAnimation == null
        ? null
        : CurvedAnimation(
            parent: routeAnimation,
            curve: AppMotion.elementEntranceCurve,
            reverseCurve: AppMotion.elementExitCurve,
          );
  }

  @override
  void dispose() {
    _curvedAnimation?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animation = _curvedAnimation;
    if (animation == null || AppMotion.reduceMotion(context)) {
      return widget.child;
    }

    return FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween<double>(
          begin: AppMotion.dialogScaleMinimum,
          end: 1,
        ).animate(animation),
        child: widget.child,
      ),
    );
  }
}
