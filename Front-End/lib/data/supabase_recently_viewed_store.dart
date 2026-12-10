import 'supabase_client.dart';

class SupabaseRecentlyViewedStore {
  static Future<List<String>> loadProductIds({int limit = 8}) async {
    final rows = await supabaseClient
        .from('recently_viewed_products')
        .select('product_id')
        .order('viewed_at', ascending: false)
        .limit(limit);
    return rows.map((row) => row['product_id'] as String).toList();
  }

  static Future<void> replaceProductIds(List<String> productIds) async {
    await supabaseClient.rpc(
      'replace_recently_viewed_products',
      params: {'p_product_ids': productIds},
    );
  }
}
