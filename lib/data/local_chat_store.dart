import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class LocalChatStore {
  static const _storageKey = 'in_app_chat_conversations_v1';
  static Map<String, Map<String, dynamic>> _conversations = {};
  static bool _isLoaded = false;
  static Future<void>? _loading;

  static String _normalizeScope(String scope) {
    final normalized = scope.trim().toLowerCase();
    return normalized.isEmpty ? 'guest' : normalized;
  }

  static String _scopeKey(String scope) =>
      Uri.encodeComponent(_normalizeScope(scope));

  static Future<void> load({bool forceReload = false}) async {
    if (_loading != null) {
      await _loading;
      if (forceReload) return load(forceReload: true);
      return;
    }
    if (_isLoaded && !forceReload) return;

    final operation = _readConversations();
    _loading = operation;
    try {
      await operation;
    } finally {
      _loading = null;
    }
  }

  static Future<void> _readConversations() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) {
      _conversations = {};
      _isLoaded = true;
      return;
    }

    final decoded = jsonDecode(raw);
    if (decoded is! Map || decoded['conversations'] is! Map) {
      throw const FormatException('Data percakapan lokal tidak valid.');
    }
    final conversations = <String, Map<String, dynamic>>{};
    for (final entry in (decoded['conversations'] as Map).entries) {
      if (entry.key is! String || entry.value is! Map) {
        throw const FormatException('Data ruang chat lokal tidak valid.');
      }
      final conversation = Map<String, dynamic>.from(entry.value as Map);
      final accountScope = conversation['accountScope'];
      final messages = conversation['messages'];
      if (accountScope is! String || messages is! List) {
        throw const FormatException('Rincian ruang chat lokal tidak valid.');
      }
      conversations[entry.key as String] = {
        ...conversation,
        'messages': messages.map(_decodeMessage).toList(),
      };
    }
    _conversations = conversations;
    _isLoaded = true;
  }

  static Map<String, dynamic> _decodeMessage(Object? value) {
    if (value is! Map ||
        value['id'] is! String ||
        value['senderScope'] is! String ||
        value['text'] is! String ||
        value['sentAt'] is! String) {
      throw const FormatException('Pesan lokal tidak valid.');
    }
    return Map<String, dynamic>.from(value);
  }

  static List<Map<String, dynamic>> messagesFor(String accountScope) {
    final conversation = _conversations[_scopeKey(accountScope)];
    final messages = conversation?['messages'];
    if (messages is! List) return const [];
    return messages
        .map((message) => Map<String, dynamic>.from(message as Map))
        .toList();
  }

  static List<Map<String, dynamic>> allConversations() {
    return _conversations.values.map((conversation) {
      final messages = conversation['messages'] as List;
      return <String, dynamic>{
        'accountScope': conversation['accountScope'],
        'updatedAt': conversation['updatedAt'],
        'messages': messages
            .map((message) => Map<String, dynamic>.from(message as Map))
            .toList(),
      };
    }).toList()..sort((first, second) {
      final firstUpdated = DateTime.tryParse(
        first['updatedAt']?.toString() ?? '',
      );
      final secondUpdated = DateTime.tryParse(
        second['updatedAt']?.toString() ?? '',
      );
      return (secondUpdated ?? DateTime.fromMillisecondsSinceEpoch(0))
          .compareTo(firstUpdated ?? DateTime.fromMillisecondsSinceEpoch(0));
    });
  }

  static Future<void> sendMessage(
    String accountScope,
    String text, {
    required bool fromAdmin,
    String? senderLabel,
  }) async {
    final normalizedText = text.trim();
    if (normalizedText.isEmpty || normalizedText.length > 1000) {
      throw ArgumentError('Pesan harus berisi 1–1000 karakter.');
    }
    await load(forceReload: true);

    final normalizedScope = _normalizeScope(accountScope);
    final key = _scopeKey(normalizedScope);
    final conversation = _conversations[key];
    if (fromAdmin && conversation == null) {
      throw StateError('Percakapan pelanggan tidak ditemukan.');
    }
    final messages = (conversation?['messages'] as List? ?? const [])
        .map((message) => Map<String, dynamic>.from(message as Map))
        .toList();
    final now = DateTime.now();
    messages.add({
      'id': now.microsecondsSinceEpoch.toString(),
      'senderScope': fromAdmin ? 'admin' : normalizedScope,
      if (senderLabel != null && senderLabel.trim().isNotEmpty)
        'senderLabel': senderLabel.trim(),
      'text': normalizedText,
      'sentAt': now.toIso8601String(),
    });

    final updatedConversations =
        Map<String, Map<String, dynamic>>.from(_conversations)
          ..[key] = {
            'accountScope': normalizedScope,
            'updatedAt': now.toIso8601String(),
            'messages': messages,
          };
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString(
      _storageKey,
      jsonEncode({'conversations': updatedConversations}),
    );
    if (!saved) throw StateError('Pesan gagal disimpan di perangkat.');
    _conversations = updatedConversations;
  }
}
