import 'supabase_client.dart';

class SupabaseShippingStore {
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
    final response = await supabaseClient.functions.invoke(
      'biteship-rates',
      body: {
        'destination_postal_code': normalizedPostalCode,
        'items': [
          for (final item in items)
            {
              'product_id': item['productId'],
              'quantity': item['quantity'],
              'selected_size': item['size'] ?? '',
              'selected_color': item['color'] ?? '',
            },
        ],
      },
    );
    final data = response.data;
    if (data is! Map || data['quotes'] is! List) {
      throw const FormatException('Respons ongkir Biteship tidak valid.');
    }
    return (data['quotes'] as List)
        .whereType<Map>()
        .map((quote) => Map<String, dynamic>.from(quote))
        .toList();
  }
}
