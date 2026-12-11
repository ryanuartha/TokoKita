import 'package:material_ui/material_ui.dart';

import '../data/order_store.dart';
import '../data/supabase_client.dart';
import '../models/product.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radii.dart';
import '../theme/app_typography.dart';
import 'product_image_view.dart';
import 'product_rating_summary.dart';
import 'standard_tap_target.dart';
import 'strikethrough_price_text.dart';

class ProductCardGrid extends StatefulWidget {
  const ProductCardGrid({
    super.key,
    required this.product,
    required this.onTap,
    this.isRecentlyViewed = false,
    this.onAddToCart,
    this.heroTag,
  });

  final Product product;
  final VoidCallback onTap;
  final bool isRecentlyViewed;
  final bool Function()? onAddToCart;
  final String? heroTag;

  @override
  State<ProductCardGrid> createState() => _ProductCardGridState();
}

class _ProductCardGridState extends State<ProductCardGrid> {
  static const double _cardRadius = AppRadii.card;
  static const double _controlWidth = 28;
  static const double _controlHeight = 22;
  static const double _imageAspectRatio = 1;
  static const double _spaceSmall = 4;
  static const double _spaceMedium = 8;

  bool _isCartAdded = false;

  void _triggerAddToCartAnimation() {
    final onAddToCart = widget.onAddToCart;
    if (onAddToCart == null || !onAddToCart()) return;

    setState(() => _isCartAdded = true);
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _isCartAdded = false);
    });
  }

  Widget _buildProductImage(BuildContext context) {
    return ProductImageView(
      imageAsset: widget.product.imageAsset,
      semanticLabel: '${widget.product.name}, foto produk',
      category: widget.product.category,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasDiscount =
        widget.product.originalPrice != null &&
        widget.product.originalPrice! > widget.product.price;
    final productRating = isSupabaseConfigured
        ? widget.product.rating
        : OrderStore.averageRatingForProduct(
            widget.product.id,
            catalogRating: widget.product.rating,
            catalogReviewCount: widget.product.reviewCount,
          );

    return Semantics(
      button: true,
      label:
          '${widget.product.name}, ${widget.product.formattedPrice}, rating ${productRating.toStringAsFixed(1)}',
      onTap: widget.onTap,
      child: StandardTapTarget(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(_cardRadius),
        child: Ink(
          key: ValueKey('product-card-${widget.product.id}'),
          decoration: BoxDecoration(
            color: AppColors.cardSurface,
            borderRadius: BorderRadius.circular(_cardRadius),
          ),
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(_cardRadius),
                    ),
                    child: AspectRatio(
                      aspectRatio: _imageAspectRatio,
                      child:
                          widget.heroTag == null ||
                              AppMotion.reduceMotion(context)
                          ? _buildProductImage(context)
                          : HeroMode(
                              enabled: !AppMotion.reduceMotion(context),
                              child: Hero(
                                tag: widget.heroTag!,
                                child: _buildProductImage(context),
                              ),
                            ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      _spaceMedium,
                      _spaceMedium,
                      _spaceMedium,
                      4,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.product.category.toUpperCase(),
                          style: AppTypography.subtitle.copyWith(
                            color: AppColors.categoryForeground(
                              widget.product.category,
                            ),
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.cardTitle.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: _spaceSmall,
                          children: [
                            Text(
                              widget.product.formattedPrice,
                              style: AppTypography.priceTag.copyWith(
                                fontSize: 14,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (hasDiscount &&
                                widget.product.formattedOriginalPrice != null)
                              StrikethroughPriceText(
                                text: widget.product.formattedOriginalPrice!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.originalPrice.copyWith(
                                  color: AppColors.textSecondaryHighContrast,
                                ),
                                lineColor: AppColors.textSecondaryHighContrast,
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          spacing: _spaceSmall,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Icon(
                              Icons.local_shipping_outlined,
                              color: AppColors.freeShippingIcon,
                              size: 14,
                            ),
                            Text(
                              'Bebas ongkir',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.subtitle.copyWith(
                                color: AppColors.textSecondaryHighContrast,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Transform.translate(
                                offset: const Offset(0, -3),
                                child: ProductRatingSummary(
                                  product: widget.product,
                                  starColor: AppColors.ratingStar,
                                ),
                              ),
                            ),
                            if (widget.onAddToCart != null) ...[
                              const SizedBox(width: _spaceSmall),
                              Tooltip(
                                message:
                                    'Tambah ${widget.product.name} ke keranjang',
                                child: Material(
                                  type: MaterialType.transparency,
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: _triggerAddToCartAnimation,
                                    child: SizedBox(
                                      width: _controlWidth,
                                      height: _controlHeight,
                                      child: Center(
                                        child: AnimatedSwitcher(
                                          duration: AppMotion.duration(
                                            context,
                                            AppMotion.cartFeedback,
                                          ),
                                          switchInCurve:
                                              AppMotion.stateChangeCurve,
                                          switchOutCurve:
                                              AppMotion.stateChangeCurve,
                                          transitionBuilder:
                                              AppMotion.iconTransition,
                                          child: Transform.translate(
                                            key: ValueKey(_isCartAdded),
                                            offset: const Offset(0, -6),
                                            child: Icon(
                                              _isCartAdded
                                                  ? Icons.check_rounded
                                                  : Icons
                                                        .add_shopping_cart_rounded,
                                              color: _isCartAdded
                                                  ? AppColors.successText
                                                  : AppColors.primary,
                                              size: 20,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (widget.isRecentlyViewed)
                Positioned(
                  top: _spaceMedium,
                  left: _spaceMedium,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurface.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(AppRadii.badge),
                    ),
                    child: Text(
                      'Baru dilihat',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              if (hasDiscount && widget.product.discountPercentage != null)
                Positioned(
                  top: _spaceMedium,
                  right: _spaceMedium,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.discountYellow,
                      borderRadius: BorderRadius.circular(AppRadii.badge),
                    ),
                    child: Text(
                      'Hemat ${widget.product.discountPercentage}%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
