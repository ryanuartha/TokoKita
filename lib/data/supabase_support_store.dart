import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_client.dart';

class SupabaseSupportStore {
  static Future<String> ensureCustomerConversation() async {
    final user = _requireUser();
    final existing = await supabaseClient
        .from('support_conversations')
        .select('id')
        .eq('user_id', user.id)
        .maybeSingle();
    if (existing != null) return existing['id'] as String;

    try {
      final created = await supabaseClient
          .from('support_conversations')
          .insert({'user_id': user.id})
          .select('id')
          .single();
      return created['id'] as String;
    } on PostgrestException {
      final raced = await supabaseClient
          .from('support_conversations')
          .select('id')
          .eq('user_id', user.id)
          .maybeSingle();
      if (raced == null) rethrow;
      return raced['id'] as String;
    }
  }

  static Future<List<Map<String, dynamic>>> loadMessages(
    String conversationId, {
    required String customerScope,
  }) async {
    _requireUser();
    final rows = await supabaseClient
        .from('support_messages')
        .select(
          'id, sender_id, author_role, body, message_type, product_id, read_at, created_at',
        )
        .eq('conversation_id', conversationId)
        .order('created_at');
    final products = await _loadProductsForMessages(rows);
    return rows
        .map(
          (row) =>
              _message(row, customerScope: customerScope, products: products),
        )
        .toList();
  }

  static Future<List<Map<String, dynamic>>> loadShareableProducts() async {
    _requireUser();
    final rows = await supabaseClient
        .from('products')
        .select('id, name, category, image_path, price')
        .eq('is_active', true)
        .order('name');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  static Future<void> sendProductCard(
    String conversationId,
    String productId,
  ) async {
    await supabaseClient.rpc(
      'send_product_card_message',
      params: {'p_conversation_id': conversationId, 'p_product_id': productId},
    );
  }

  static Future<void> markMessagesRead(String conversationId) async {
    await supabaseClient.rpc(
      'mark_support_messages_read',
      params: {'p_conversation_id': conversationId},
    );
  }

  static Future<void> sendMessage(
    String conversationId,
    String text, {
    required bool fromAdmin,
  }) async {
    final normalizedText = text.trim();
    if (normalizedText.isEmpty || normalizedText.length > 1000) {
      throw ArgumentError('Pesan harus berisi 1–1000 karakter.');
    }
    final user = _requireUser();
    await supabaseClient.from('support_messages').insert({
      'conversation_id': conversationId,
      'sender_id': user.id,
      'author_role': fromAdmin ? 'admin' : 'customer',
      'body': normalizedText,
    });
  }

  static Future<List<Map<String, dynamic>>> loadAdminConversations() async {
    _requireUser();
    final isAdmin = await supabaseClient.rpc('is_app_admin');
    if (isAdmin != true) {
      throw StateError('Akun ini tidak memiliki akses admin.');
    }

    final rows = await supabaseClient
        .from('support_conversations')
        .select(
          'id, user_id, status, updated_at, support_messages(id, sender_id, author_role, body, message_type, product_id, read_at, created_at)',
        )
        .order('updated_at', ascending: false);
    final profiles = <String, Map<String, dynamic>>{};
    final userIds = rows.map((row) => row['user_id'] as String).toSet();
    if (userIds.isNotEmpty) {
      final profileRows = await supabaseClient
          .from('profiles')
          .select('id, email, full_name')
          .inFilter('id', userIds.toList());
      for (final profile in profileRows) {
        profiles[profile['id'] as String] = profile;
      }
    }

    final allMessages = rows
        .expand((row) => row['support_messages'] as List? ?? const [])
        .whereType<Map>()
        .map((message) => Map<String, dynamic>.from(message))
        .toList();
    final productMap = await _loadProductsForMessages(allMessages);

    return rows.map((row) {
      final userId = row['user_id'] as String;
      final profile = profiles[userId];
      final scope = profile?['email']?.toString().trim().isNotEmpty == true
          ? profile!['email'].toString()
          : userId;
      final messages =
          (row['support_messages'] as List? ?? const [])
              .whereType<Map>()
              .map(
                (message) => _message(
                  Map<String, dynamic>.from(message),
                  customerScope: scope,
                  products: productMap,
                ),
              )
              .toList()
            ..sort((first, second) {
              final firstTime = DateTime.tryParse(first['sentAt'] as String);
              final secondTime = DateTime.tryParse(second['sentAt'] as String);
              return (firstTime ?? DateTime.fromMillisecondsSinceEpoch(0))
                  .compareTo(
                    secondTime ?? DateTime.fromMillisecondsSinceEpoch(0),
                  );
            });
      return <String, dynamic>{
        'conversationId': row['id'] as String,
        'accountScope': scope,
        'status': row['status'] as String,
        'updatedAt': row['updated_at'] as String,
        'messages': messages,
      };
    }).toList();
  }

  static Map<String, dynamic> _message(
    Map<String, dynamic> row, {
    required String customerScope,
    Map<String, Map<String, dynamic>> products = const {},
  }) {
    final isAdminMessage = row['author_role'] == 'admin';
    final productId = row['product_id']?.toString();
    return {
      'id': row['id'].toString(),
      'senderScope': isAdminMessage ? 'admin' : customerScope.toLowerCase(),
      'senderLabel': isAdminMessage ? 'Petugas' : 'Pembeli',
      'text': row['body'] as String,
      'sentAt': row['created_at'].toString(),
      'messageType': row['message_type']?.toString() ?? 'text',
      'readAt': row['read_at']?.toString(),
      'product': productId == null ? null : products[productId],
    };
  }

  static Future<Map<String, Map<String, dynamic>>> _loadProductsForMessages(
    Iterable<Map<String, dynamic>> messages,
  ) async {
    final productIds = messages
        .map((message) => message['product_id']?.toString())
        .whereType<String>()
        .toSet();
    if (productIds.isEmpty) return {};
    final rows = await supabaseClient
        .from('products')
        .select('id, name, category, image_path, price')
        .inFilter('id', productIds.toList());
    return {
      for (final row in rows)
        row['id'].toString(): {
          ...Map<String, dynamic>.from(row),
          'image_path': _productImageUrl(row['image_path']?.toString() ?? ''),
        },
    };
  }

  static String _productImageUrl(String path) {
    if (path.isEmpty ||
        path.startsWith('assets/') ||
        path.startsWith('http://') ||
        path.startsWith('https://')) {
      return path;
    }
    return supabaseClient.storage.from('product-images').getPublicUrl(path);
  }

  static User _requireUser() {
    final user = supabaseClient.auth.currentUser;
    if (user == null) throw StateError('Masuk ke akun terlebih dahulu.');
    return user;
  }
}
