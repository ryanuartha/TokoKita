class ProductLink {
  ProductLink._();

  static String? productIdFromUri(Uri uri) {
    if (uri.scheme != 'id.tokokita.app' || uri.host != 'product') return null;
    if (uri.pathSegments.length != 1) return null;
    final productId = Uri.decodeComponent(uri.pathSegments.single);
    if (!RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(productId)) return null;
    return productId;
  }

  static Uri appUri(String productId) {
    if (!RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(productId)) {
      throw ArgumentError.value(productId, 'productId', 'Invalid product ID');
    }
    return Uri(scheme: 'id.tokokita.app', host: 'product', path: productId);
  }
}
