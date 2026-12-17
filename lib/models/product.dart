import 'dart:convert';

class Product {
  static const pendingImageAsset = '';
  static const defaultVariantSize = 'Satu ukuran';
  static const defaultVariantColor = 'Standar';

  const Product({
    required this.id,
    required this.name,
    required this.category,
    required this.imageAsset,
    required this.description,
    required this.detailDescription,
    required this.price,
    this.originalPrice,
    this.rating = 4.8,
    this.reviewCount = 50,
    this.soldCount = 100,
    this.initialStock = 10,
    this.badge,
    this.isFavorite = false,
    this.availableSizes = const [],
    this.availableColors = const [],
    this.variantStocks = const {},
  });

  final String id;
  final String name;
  final String category;
  final String imageAsset;
  final String description;
  final String detailDescription;
  final int price;
  final int? originalPrice;
  final double rating;
  final int reviewCount;
  final int soldCount;
  final int initialStock;
  final String? badge;
  final bool isFavorite;
  final List<String> availableSizes;
  final List<String> availableColors;
  final Map<String, int> variantStocks;

  List<String> get sizeOptions =>
      availableSizes.isEmpty ? const [defaultVariantSize] : availableSizes;

  List<String> get colorOptions =>
      availableColors.isEmpty ? const [defaultVariantColor] : availableColors;

  static String variantStockKey(String size, String color) =>
      jsonEncode([size, color]);

  int variantStockFor(String size, String color, {int fallback = 0}) =>
      variantStocks[variantStockKey(size, color)] ?? fallback;

  String get formattedPrice => _formatRupiah(price);

  bool get hasPendingImage => imageAsset.isEmpty;

  String? get formattedOriginalPrice =>
      originalPrice != null ? _formatRupiah(originalPrice!) : null;

  int? get discountPercentage {
    if (originalPrice != null && originalPrice! > price) {
      return (((originalPrice! - price) / originalPrice!) * 100).round();
    }
    return null;
  }

  static String _formatRupiah(int value) {
    final valStr = value.toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${valStr.replaceAllMapped(reg, (m) => '${m[1]}.')}';
  }
}
