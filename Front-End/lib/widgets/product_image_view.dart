import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';

class ProductImageView extends StatelessWidget {
  static const int _maxDecodedDimension = 1200;

  const ProductImageView({
    super.key,
    required this.imageAsset,
    required this.semanticLabel,
    this.category = '',
    this.fit = BoxFit.cover,
    this.width,
    this.height,
  });

  final String imageAsset;
  final String semanticLabel;
  final String category;
  final BoxFit fit;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    if (imageAsset.isEmpty) return _buildPlaceholder();

    final imageUri = Uri.tryParse(imageAsset);
    final isRemoteImage =
        imageUri != null &&
        imageUri.hasAuthority &&
        (imageUri.scheme == 'http' || imageUri.scheme == 'https');
    final ImageProvider<Object> imageProvider = isRemoteImage
        ? NetworkImage(imageAsset)
        : AssetImage(imageAsset);

    return LayoutBuilder(
      builder: (context, constraints) {
        final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
        final cacheWidth = _decodeDimension(
          width ?? constraints.maxWidth,
          devicePixelRatio,
        );
        final cacheHeight = _decodeDimension(
          height ?? constraints.maxHeight,
          devicePixelRatio,
        );

        return Stack(
          fit: StackFit.loose,
          children: [
            if (isRemoteImage)
              _buildRemoteLoadingPlaceholder(imageUri)
            else
              _buildLoadingPlaceholder(),
            Image(
              image: ResizeImage(
                imageProvider,
                width: cacheWidth,
                height: cacheHeight,
              ),
              width: width,
              height: height,
              fit: fit,
              semanticLabel: semanticLabel,
              frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                if (wasSynchronouslyLoaded) return child;
                return AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: AppMotion.duration(context, AppMotion.imageFade),
                  curve: AppMotion.elementEntranceCurve,
                  child: child,
                );
              },
              errorBuilder: (context, error, stackTrace) => _buildPlaceholder(),
            ),
          ],
        );
      },
    );
  }

  Widget _buildRemoteLoadingPlaceholder(Uri imageUri) {
    final segments = imageUri.pathSegments;
    final isSeedImage =
        segments.length >= 7 &&
        segments[3] == 'public' &&
        segments[4] == 'product-images' &&
        segments[5] == 'seed';
    if (isSeedImage) {
      return Image.asset(
        'assets/images/${segments.last}',
        fit: fit,
        semanticLabel: semanticLabel,
        errorBuilder: (context, error, stackTrace) =>
            _buildLoadingPlaceholder(),
      );
    }
    return _buildLoadingPlaceholder();
  }

  Widget _buildLoadingPlaceholder() => _buildPlaceholder(showErrorLabel: false);

  int? _decodeDimension(double logicalSize, double devicePixelRatio) {
    if (!logicalSize.isFinite || logicalSize <= 0) return null;
    return (logicalSize * devicePixelRatio).ceil().clamp(
      1,
      _maxDecodedDimension,
    );
  }

  Widget _buildPlaceholder({bool showErrorLabel = true}) {
    return Semantics(
      image: true,
      label:
          '$semanticLabel, ${showErrorLabel ? 'foto menyusul' : 'sedang dimuat'}',
      child: ExcludeSemantics(
        child: ColoredBox(
          color: AppColors.background,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showLabel =
                  constraints.maxWidth >= 96 && constraints.maxHeight >= 72;

              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _iconForCategory,
                      color: AppColors.primary,
                      size: showLabel ? 40 : 28,
                    ),
                    if (showLabel && showErrorLabel) ...[
                      const SizedBox(height: 8),
                      Text(
                        'FOTO MENYUSUL',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textSecondaryHighContrast,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  IconData get _iconForCategory => switch (category) {
    'Elektronik' => Icons.devices_outlined,
    'Pakaian' => Icons.checkroom_rounded,
    'Aksesori' => Icons.shopping_bag_outlined,
    _ => Icons.inventory_2_outlined,
  };
}
