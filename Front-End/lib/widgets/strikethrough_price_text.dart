import 'package:material_ui/material_ui.dart';

class StrikethroughPriceText extends StatelessWidget {
  const StrikethroughPriceText({
    super.key,
    required this.text,
    required this.style,
    required this.lineColor,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
  });

  final String text;
  final TextStyle style;
  final Color lineColor;
  final int maxLines;
  final TextOverflow overflow;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: maxLines,
      overflow: overflow,
      style: style.copyWith(
        decoration: TextDecoration.lineThrough,
        decorationColor: lineColor,
        decorationThickness: 0.6,
      ),
    );
  }
}
