import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/local_chat_store.dart';
import '../data/local_support_responder.dart';
import '../data/supabase_client.dart';
import '../data/supabase_support_store.dart';
import 'admin_dashboard_screen.dart';
import 'seller_operations_screen.dart';
import 'admin_catalog_screen.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';
import '../widgets/product_image_view.dart';
import '../widgets/theme_stable_input.dart';

class ChatAdminScreen extends StatefulWidget {
  const ChatAdminScreen({
    super.key,
    this.accountScope = 'guest',
    this.isAdmin = false,
    this.conversationId,
  });

  final String accountScope;
  final bool isAdmin;
  final String? conversationId;

  @override
  State<ChatAdminScreen> createState() => _ChatAdminScreenState();
}

class _ChatAdminScreenState extends State<ChatAdminScreen> {
  static const double _maxContentWidth = 960;

  final _messageController = TextEditingController();
  List<Map<String, dynamic>> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  bool _isServerAdmin = false;
  String? _conversationId;
  String? _error;
  RealtimeChannel? _messageChannel;

  bool get _usesRemoteSupport => isSupabaseConfigured;

  @override
  void initState() {
    super.initState();
    _conversationId = widget.conversationId;
    unawaited(_loadMessages());
  }

  @override
  void dispose() {
    final messageChannel = _messageChannel;
    if (messageChannel != null) {
      unawaited(supabaseClient.removeChannel(messageChannel));
    }
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    try {
      List<Map<String, dynamic>> messages;
      var isServerAdmin = false;
      if (_usesRemoteSupport) {
        if (widget.isAdmin) {
          if (_conversationId == null) {
            throw StateError('Percakapan admin tidak ditemukan.');
          }
        } else {
          _conversationId ??=
              await SupabaseSupportStore.ensureCustomerConversation();
        }
        _subscribeToMessages();
        messages = await SupabaseSupportStore.loadMessages(
          _conversationId!,
          customerScope: widget.accountScope,
        );
        await SupabaseSupportStore.markMessagesRead(_conversationId!);
        messages = await SupabaseSupportStore.loadMessages(
          _conversationId!,
          customerScope: widget.accountScope,
        );
        if (!widget.isAdmin) {
          isServerAdmin = await supabaseClient.rpc('is_app_admin') == true;
        }
      } else {
        await LocalChatStore.load(forceReload: true);
        messages = LocalChatStore.messagesFor(widget.accountScope);
      }
      if (!mounted) return;
      setState(() {
        _messages = messages;
        _isServerAdmin = isServerAdmin;
        _isLoading = false;
        _error = null;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Pesan tidak bisa dimuat. Coba lagi.';
      });
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = error.message.toString();
      });
    }
  }

  void _subscribeToMessages() {
    final conversationId = _conversationId;
    if (conversationId == null || _messageChannel != null) return;
    _messageChannel = supabaseClient
        .channel('support-messages:$conversationId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'support_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (_) => unawaited(_refreshRemoteMessages()),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'support_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (_) => unawaited(_refreshRemoteMessages()),
        )
        .subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.channelError && mounted) {
            setState(() {
              _error = 'Koneksi chat terputus. Muat ulang untuk melihat pesan terbaru.';
            });
          }
        });
  }

  Future<void> _refreshRemoteMessages() async {
    final conversationId = _conversationId;
    if (conversationId == null || !_usesRemoteSupport) return;
    try {
      final messages = await SupabaseSupportStore.loadMessages(
        conversationId,
        customerScope: widget.accountScope,
      );
      await SupabaseSupportStore.markMessagesRead(conversationId);
      final refreshedMessages = await SupabaseSupportStore.loadMessages(
        conversationId,
        customerScope: widget.accountScope,
      );
      if (!mounted) return;
      setState(() {
        _messages = refreshedMessages.isEmpty ? messages : refreshedMessages;
        _error = null;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _error = 'Pesan terbaru tidak bisa dimuat. Coba muat ulang.';
      });
    }
  }

  Future<void> _sendMessage() async {
    final message = _messageController.text.trim();
    if (message.isEmpty || _isSending) return;
    setState(() {
      _isSending = true;
      _error = null;
    });
    try {
      if (_usesRemoteSupport) {
        final conversationId = _conversationId;
        if (conversationId == null) {
          throw StateError('Percakapan belum siap. Muat ulang halaman.');
        }
        await SupabaseSupportStore.sendMessage(
          conversationId,
          message,
          fromAdmin: widget.isAdmin,
        );
        final messages = await SupabaseSupportStore.loadMessages(
          conversationId,
          customerScope: widget.accountScope,
        );
        if (!mounted) return;
        _messageController.clear();
        setState(() {
          _messages = messages;
          _isSending = false;
          _error = null;
        });
        return;
      }

      await LocalChatStore.sendMessage(
        widget.accountScope,
        message,
        fromAdmin: widget.isAdmin,
      );
      if (!mounted) return;
      if (!widget.isAdmin) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (!mounted) return;
        try {
          await LocalChatStore.sendMessage(
            widget.accountScope,
            LocalSupportResponder.replyTo(message),
            fromAdmin: true,
            senderLabel: 'Asisten Demo',
          );
        } on Exception {
          if (!mounted) return;
          setState(() {
            _messages = LocalChatStore.messagesFor(widget.accountScope);
            _isSending = false;
            _error = 'Pesan terkirim, tetapi balasan demo belum tersedia.';
          });
          return;
        } on StateError {
          if (!mounted) return;
          setState(() {
            _messages = LocalChatStore.messagesFor(widget.accountScope);
            _isSending = false;
            _error = 'Pesan terkirim, tetapi balasan demo belum tersedia.';
          });
          return;
        }
      }
      _messageController.clear();
      setState(() {
        _messages = LocalChatStore.messagesFor(widget.accountScope);
        _isSending = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _error = 'Pesan tidak terkirim. Coba lagi.';
      });
    } on StateError {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _error = 'Pesan tidak terkirim. Coba lagi.';
      });
    }
  }

  Future<void> _shareProductCard() async {
    final conversationId = _conversationId;
    if (!_usesRemoteSupport || conversationId == null || _isSending) return;
    try {
      final products = await SupabaseSupportStore.loadShareableProducts();
      if (!mounted) return;
      final productId = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.7,
            child: products.isEmpty
                ? const Center(child: Text('Belum ada produk aktif.'))
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: products.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final product = products[index];
                      return ListTile(
                        leading: SizedBox(
                          width: 48,
                          height: 48,
                          child: ProductImageView(
                            imageAsset: product['image_path']?.toString() ?? '',
                            semanticLabel:
                                product['name']?.toString() ?? 'Produk',
                            category: product['category']?.toString() ?? '',
                          ),
                        ),
                        title: Text(product['name']?.toString() ?? 'Produk'),
                        subtitle: Text(
                          '${product['category']} • Rp${product['price']}',
                        ),
                        onTap: () =>
                            Navigator.pop(context, product['id']?.toString()),
                      );
                    },
                  ),
          ),
        ),
      );
      if (productId == null || !mounted) return;
      setState(() {
        _isSending = true;
        _error = null;
      });
      await SupabaseSupportStore.sendProductCard(conversationId, productId);
      final messages = await SupabaseSupportStore.loadMessages(
        conversationId,
        customerScope: widget.accountScope,
      );
      if (!mounted) return;
      setState(() {
        _messages = messages;
        _isSending = false;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _error = 'Kartu produk tidak bisa dikirim: $error';
      });
    }
  }

  Future<void> _openAdminInbox() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (context) => const AdminChatInboxScreen(),
      ),
    );
    if (mounted) await _loadMessages();
  }

  bool _isCurrentUserMessage(Map<String, dynamic> message) {
    final senderScope = message['senderScope'] as String;
    return widget.isAdmin
        ? senderScope == 'admin'
        : senderScope == widget.accountScope.trim().toLowerCase();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.appBarSurface,
        elevation: 0,
        centerTitle: true,
        toolbarHeight: AppBackButton.toolbarHeight,
        leadingWidth: AppBackButton.leadingWidth,
        title: Text(
          widget.isAdmin ? 'Balas Chat' : 'Chat Admin',
          style: TextStyle(
            color: AppColors.appBarForeground,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: AppBackButton(
          onPressed: () => Navigator.pop(context),
          color: AppColors.appBarForeground,
        ),
        actions: [
          if ((!_usesRemoteSupport && kDebugMode || _isServerAdmin) &&
              !widget.isAdmin)
            IconButton(
              tooltip: 'Buka pesan masuk',
              onPressed: _openAdminInbox,
              icon: Icon(Icons.support_agent_rounded, color: AppColors.primary),
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: AppColors.accentSoft,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxContentWidth),
                child: SizedBox(
                  width: double.infinity,
                  child: Text(
                    _usesRemoteSupport
                        ? 'Pesan tersimpan di akun. Petugas akan membalas lewat chat ini.'
                        : widget.isAdmin
                        ? 'Inbox demo: pesan pelanggan hanya tersimpan di perangkat ini.'
                        : 'Asisten demo siap membantu. Pesan hanya tersimpan di perangkat.',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxContentWidth),
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null && _messages.isEmpty
                    ? _buildLoadError()
                    : _messages.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        key: const ValueKey('chat-message-list'),
                        padding: const EdgeInsets.all(16),
                        reverse: false,
                        itemCount: _messages.length,
                        itemBuilder: (context, index) =>
                            _buildMessageBubble(_messages[index]),
                      ),
              ),
            ),
          ),
          if (_error != null && _messages.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error!,
                  style: TextStyle(color: AppColors.errorText, fontSize: 13),
                ),
              ),
            ),
          _buildComposer(),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(Map<String, dynamic> message) {
    final isMine = _isCurrentUserMessage(message);
    final sentAt = DateTime.tryParse(message['sentAt'] as String);
    final localSentAt = sentAt?.toLocal();
    final time = localSentAt == null
        ? ''
        : '${localSentAt.hour.toString().padLeft(2, '0')}:${localSentAt.minute.toString().padLeft(2, '0')}';
    final senderName = isMine
        ? (widget.isAdmin ? 'Admin' : 'Anda')
        : message['senderLabel'] as String? ??
              (widget.isAdmin ? widget.accountScope : 'Admin');
    final product = message['product'] is Map
        ? Map<String, dynamic>.from(message['product'] as Map)
        : null;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        child: Container(
          key: ValueKey('chat-message-${message['id']}'),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: isMine
                ? AppColors.primaryActionSurface
                : AppColors.cardSurface,
            borderRadius: BorderRadius.circular(AppRadii.card),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (product != null)
                Container(
                  constraints: const BoxConstraints(maxWidth: 280),
                  decoration: BoxDecoration(
                    color: AppColors.cardSurface,
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 54,
                        height: 54,
                        child: ProductImageView(
                          imageAsset: product['image_path']?.toString() ?? '',
                          semanticLabel:
                              product['name']?.toString() ?? 'Produk',
                          category: product['category']?.toString() ?? '',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              product['name']?.toString() ?? 'Produk',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Rp${product['price']}',
                              style: TextStyle(
                                color: AppColors.priceText,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              else
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    message['text'] as String,
                    style: TextStyle(
                      color: isMine
                          ? AppColors.primaryForeground
                          : AppColors.textPrimary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              Text(
                '$senderName • $time'
                '${isMine && message['readAt'] != null ? ' • Dibaca' : ''}',
                style: TextStyle(
                  color: isMine
                      ? AppColors.primaryForeground
                      : AppColors.textMuted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _loadMessages,
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 180;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: compact ? 8 : 28,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.chat_bubble_outline_rounded,
                      color: AppColors.textMuted,
                      size: compact ? 32 : 42,
                    ),
                    SizedBox(height: compact ? 8 : 12),
                    Text(
                      'Mulai percakapan',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _usesRemoteSupport
                          ? 'Kirim pertanyaan. Petugas akan membalas lewat chat ini.'
                          : 'Asisten demo bisa membantu menjawab pertanyaan tentang produk, pembayaran, pengiriman, dan retur.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildComposer() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (_usesRemoteSupport)
                    IconButton(
                      tooltip: 'Bagikan kartu produk',
                      onPressed: _isSending ? null : _shareProductCard,
                      icon: const Icon(Icons.add_shopping_cart_rounded),
                    ),
                  Expanded(
                    child: ThemeStableInput(
                      child: TextField(
                        key: const ValueKey('chat-message-input'),
                        controller: _messageController,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 1000,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.newline,
                        decoration: InputDecoration(
                          hintText: 'Tulis pesan...',
                          counterText: '',
                          filled: true,
                          fillColor: AppColors.inputSurface,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadii.control,
                            ),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onSubmitted: (_) => _sendMessage(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: IconButton.filled(
                      key: const ValueKey('chat-send-button'),
                      onPressed: _isSending ? null : _sendMessage,
                      tooltip: 'Kirim pesan',
                      icon: _isSending
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.primaryForeground,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 19),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AdminChatInboxScreen extends StatefulWidget {
  const AdminChatInboxScreen({super.key});

  @override
  State<AdminChatInboxScreen> createState() => _AdminChatInboxScreenState();
}

class _AdminChatInboxScreenState extends State<AdminChatInboxScreen> {
  static const double _maxContentWidth = 960;

  List<Map<String, dynamic>> _conversations = [];
  bool _isLoading = true;
  String? _error;
  RealtimeChannel? _inboxChannel;
  Timer? _inboxRefreshTimer;

  @override
  void initState() {
    super.initState();
    if (isSupabaseConfigured && supabaseClient.auth.currentUser != null) {
      _subscribeToInbox();
    }
    unawaited(_loadConversations());
  }

  void _subscribeToInbox() {
    if (_inboxChannel != null) return;
    _inboxChannel = supabaseClient
        .channel('support-admin-inbox')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'support_conversations',
          callback: (_) => _scheduleInboxRefresh(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'support_messages',
          callback: (_) => _scheduleInboxRefresh(),
        )
        .subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.channelError && mounted) {
            setState(() {
              _error = 'Koneksi inbox realtime terputus. Muat ulang inbox.';
            });
          }
        });
  }

  void _scheduleInboxRefresh() {
    _inboxRefreshTimer?.cancel();
    _inboxRefreshTimer = Timer(const Duration(milliseconds: 180), () {
      if (mounted) unawaited(_loadConversations());
    });
  }

  @override
  void dispose() {
    _inboxRefreshTimer?.cancel();
    final inboxChannel = _inboxChannel;
    if (inboxChannel != null) {
      unawaited(supabaseClient.removeChannel(inboxChannel));
    }
    super.dispose();
  }

  Future<void> _loadConversations() async {
    try {
      List<Map<String, dynamic>> conversations;
      if (isSupabaseConfigured && supabaseClient.auth.currentUser != null) {
        conversations = await SupabaseSupportStore.loadAdminConversations();
      } else {
        if (!kDebugMode) {
          throw StateError('Masuk ke akun admin untuk membuka inbox.');
        }
        await LocalChatStore.load(forceReload: true);
        conversations = LocalChatStore.allConversations();
      }
      if (!mounted) return;
      setState(() {
        _conversations = conversations;
        _isLoading = false;
        _error = null;
      });
      if (isSupabaseConfigured && supabaseClient.auth.currentUser != null) {
        _subscribeToInbox();
      }
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Pesan pelanggan tidak bisa dimuat. Coba lagi.';
      });
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = error.message.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.appBarSurface,
        elevation: 0,
        centerTitle: true,
        toolbarHeight: AppBackButton.toolbarHeight,
        leadingWidth: AppBackButton.leadingWidth,
        title: Text(
          'Pesan Pelanggan',
          style: TextStyle(
            color: AppColors.appBarForeground,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: AppBackButton(
          onPressed: () => Navigator.pop(context),
          color: AppColors.appBarForeground,
        ),
        actions: [
          IconButton(
            tooltip: 'Ringkasan toko',
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (context) => const AdminDashboardScreen(),
              ),
            ),
            icon: Icon(Icons.dashboard_outlined, color: AppColors.primary),
          ),
          IconButton(
            tooltip: 'Kelola produk, banner, dan voucher',
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (context) => const AdminCatalogScreen(),
              ),
            ),
            icon: Icon(Icons.inventory_2_outlined, color: AppColors.primary),
          ),
          IconButton(
            tooltip: 'Operasional penjual',
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (context) => const SellerOperationsScreen(),
              ),
            ),
            icon: Icon(Icons.storefront_outlined, color: AppColors.primary),
          ),
        ],
      ),
      body: SafeArea(
        bottom: true,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!),
                        TextButton(
                          onPressed: _loadConversations,
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  )
                : _conversations.isEmpty
                ? Center(
                    child: Text(
                      _error == null
                          ? 'Belum ada pesan pelanggan.'
                          : 'Percakapan pelanggan tidak bisa dimuat.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _conversations.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final conversation = _conversations[index];
                      final accountScope =
                          conversation['accountScope'] as String;
                      final messages = conversation['messages'] as List;
                      final latest = messages.isEmpty
                          ? <String, dynamic>{'text': 'Belum ada pesan'}
                          : Map<String, dynamic>.from(messages.last as Map);
                      return ListTile(
                        key: ValueKey(
                          'admin-chat-thread-${Uri.encodeComponent(accountScope)}',
                        ),
                        tileColor: AppColors.cardSurface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadii.card),
                        ),
                        title: Text(
                          accountScope,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          latest['text'] as String,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                        onTap: () async {
                          await Navigator.push<void>(
                            context,
                            MaterialPageRoute<void>(
                              builder: (context) => ChatAdminScreen(
                                accountScope: accountScope,
                                isAdmin: true,
                                conversationId:
                                    conversation['conversationId'] as String?,
                              ),
                            ),
                          );
                          if (mounted) await _loadConversations();
                        },
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}
