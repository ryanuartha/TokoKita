import 'package:material_ui/material_ui.dart';

import '../data/order_store.dart';
import '../data/supabase_client.dart';
import '../models/product.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

String _formatSoldCount(int count) {
  if (count < 1000) return '$count terjual';

  final unit = count >= 1000000 ? 'jt' : 'rb';
  final divisor = count >= 1000000 ? 1000000.0 : 1000.0;
  var roundedCount = ((count / divisor) * 10).round() / 10;

  if (unit == 'rb' && roundedCount >= 1000) {
    roundedCount = ((count / 1000000) * 10).round() / 10;
    return '${_formatCompactCount(roundedCount)} jt terjual';
  }

  return '${_formatCompactCount(roundedCount)} $unit terjual';
}

String _formatCompactCount(double count) {
  if (count == count.roundToDouble()) {
    return count.toInt().toString();
  }
  return count.toStringAsFixed(1).replaceFirst('.', ',');
}

class ProductRatingSummary extends StatelessWidget {
  const ProductRatingSummary({
    super.key,
    required this.product,
    required this.starColor,
  });

  final Product product;
  final Color starColor;

  @override
  Widget build(BuildContext context) {
    final reviewCount = isSupabaseConfigured
        ? product.reviewCount
        : OrderStore.reviewCountForProduct(
            product.id,
            catalogReviewCount: product.reviewCount,
          );
    final rating = isSupabaseConfigured
        ? product.rating
        : OrderStore.averageRatingForProduct(
            product.id,
            catalogRating: product.rating,
            catalogReviewCount: product.reviewCount,
          );
    final detailStyle = AppTypography.subtitle.copyWith(
      color: AppColors.textSecondaryHighContrast,
      fontSize: 11,
    );

    return FittedBox(
      alignment: Alignment.centerLeft,
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (reviewCount > 0) ...[
            Icon(Icons.star_rounded, color: starColor, size: 12),
            const SizedBox(width: 2),
            Text(
              rating.toStringAsFixed(1),
              style: AppTypography.subtitle.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 3),
            Text('($reviewCount ulasan)', style: detailStyle),
          ] else
            Text('Belum ada ulasan', style: detailStyle),
          if (product.soldCount > 0) ...[
            const SizedBox(width: 3),
            Text('•', style: detailStyle),
            const SizedBox(width: 3),
            Text(_formatSoldCount(product.soldCount), style: detailStyle),
          ],
        ],
      ),
    );
  }
}
