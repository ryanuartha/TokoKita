class FirebaseShippingStore {
  static Future<List<Map<String, dynamic>>> loadRates({
    required String destinationPostalCode,
    required List<Map<String, dynamic>> items,
  }) async {
    final normalizedPostalCode = destinationPostalCode.trim();
    if (!RegExp(r'^\d{5}$').hasMatch(normalizedPostalCode)) {
      throw ArgumentError('Masukkan kode pos tujuan 5 digit.');
    }
    if (items.isEmpty) {
      throw ArgumentError('Keranjang tidak memiliki produk.');
    }
    final quantity = items.fold<int>(0, (total, item) {
      final itemQuantity = (item['quantity'] as num?)?.toInt() ?? 0;
      if (itemQuantity < 1) {
        throw ArgumentError('Jumlah produk dalam keranjang tidak valid.');
      }
      return total + itemQuantity;
    });
    final baseFee = 9000 + (quantity * 1500);
    return [
      {
        'id': 'simulation-reguler-$normalizedPostalCode',
        'courier_name': 'TokoKita (Simulasi)',
        'service_name': 'Reguler',
        'shipping_fee': baseFee,
      },
      {
        'id': 'simulation-express-$normalizedPostalCode',
        'courier_name': 'TokoKita (Simulasi)',
        'service_name': 'Express',
        'shipping_fee': baseFee + 10000,
      },
    ];
  }
}
