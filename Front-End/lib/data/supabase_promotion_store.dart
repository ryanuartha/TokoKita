import 'supabase_client.dart';

class SupabasePromotionStore {
  static Future<List<Map<String, dynamic>>> loadPromotions() async {
    final rows = await supabaseClient
        .from('promotions')
        .select(
          'id, tag, headline, subtitle, badge, cta, has_countdown, voucher_code, terms, image_path, style_key',
        )
        .eq('active', true)
        .order('sort_order')
        .order('id');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  static Future<List<Map<String, dynamic>>> loadVouchers() async {
    final rows = await supabaseClient
        .from('vouchers')
        .select(
          'code, description, discount_type, discount_value, minimum_subtotal, maximum_discount, applicable_payment_method, max_redemptions, redemption_count, reserved_redemptions',
        )
        .eq('active', true)
        .order('code');
    return rows
        .where((row) {
          final maximum = (row['max_redemptions'] as num?)?.toInt();
          if (maximum == null) return true;
          final redeemed = (row['redemption_count'] as num?)?.toInt() ?? 0;
          final reserved = (row['reserved_redemptions'] as num?)?.toInt() ?? 0;
          return redeemed + reserved < maximum;
        })
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }
}
