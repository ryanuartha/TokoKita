import 'package:material_ui/material_ui.dart';

class ThemeStableInput extends StatelessWidget {
  const ThemeStableInput({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: ValueKey(Theme.of(context).brightness), child: child);
}
