import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/supabase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';
import '../widgets/empty_state_view.dart';
import 'chat_admin_screen.dart';
import 'order_tracking_screen.dart';
import 'seller_operations_screen.dart';

class SupabaseNotificationScreen extends StatefulWidget {
  const SupabaseNotificationScreen({super.key, required this.accountScope});

  final String accountScope;

  @override
  State<SupabaseNotificationScreen> createState() =>
      _SupabaseNotificationScreenState();
}

class _SupabaseNotificationScreenState
    extends State<SupabaseNotificationScreen> {
  List<Map<String, dynamic>> _notifications = [];
  bool _isLoading = true;
  String? _error;
  RealtimeChannel? _channel;
  bool _hasLoaded = false;

  @override
  void initState() {
    super.initState();
    _subscribe();
    unawaited(_loadNotifications());
  }

  void _subscribe() {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) return;
    _channel = supabaseClient
        .channel('notifications:$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (_) => unawaited(_loadNotifications()),
        )
        .subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.channelError && mounted) {
            setState(() {
              _error = 'Koneksi notifikasi realtime terputus.';
            });
          }
        });
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) unawaited(supabaseClient.removeChannel(channel));
    super.dispose();
  }

  Future<void> _loadNotifications() async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error =
            'Sesi akun sudah berakhir. Masuk kembali untuk memuat notifikasi.';
      });
      return;
    }
    try {
      var rows = await supabaseClient
          .from('notifications')
          .select('id, type, title, body, data, read_at, created_at')
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(100);
      if (!_hasLoaded) {
        _hasLoaded = true;
        await supabaseClient
            .from('notifications')
            .update({'read_at': DateTime.now().toUtc().toIso8601String()})
            .eq('user_id', userId)
            .isFilter('read_at', null);
        rows = await supabaseClient
            .from('notifications')
            .select('id, type, title, body, data, read_at, created_at')
            .eq('user_id', userId)
            .order('created_at', ascending: false)
            .limit(100);
      }
      if (!mounted) return;
      setState(() {
        _notifications = rows
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _isLoading = false;
        _error = null;
      });
    } on Exception catch (error, stackTrace) {
      debugPrint('Could not load notifications: $error\n$stackTrace');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Notifikasi gagal dimuat. Coba lagi.';
      });
    }
  }

  Future<void> _openNotification(Map<String, dynamic> notification) async {
    final type = notification['type']?.toString();
    final isAdmin = (type == 'chat' || type == 'order' || type == 'return')
        ? await supabaseClient.rpc('is_app_admin') == true
        : false;
    if (!mounted) return;
    if (type == 'chat') {
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ChatAdminScreen(
            accountScope: widget.accountScope,
            isAdmin: isAdmin,
            conversationId: (notification['data'] as Map?)?['conversation_id']
                ?.toString(),
          ),
        ),
      );
      return;
    }
    if (isAdmin && (type == 'order' || type == 'return')) {
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(builder: (_) => const SellerOperationsScreen()),
      );
      return;
    }
    final data = notification['data'] is Map
        ? Map<String, dynamic>.from(notification['data'] as Map)
        : <String, dynamic>{};
    final orderId = data['order_id']?.toString();
    if (orderId == null || orderId.isEmpty) return;
    try {
      final row = await supabaseClient
          .from('orders')
          .select(
            '*, order_items(*), return_requests(*), reviews(*), order_status_history(*)',
          )
          .eq('id', orderId)
          .single();
      final order = _mapOrder(row);
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => OrderTrackingScreen(
            orderId: order['orderId'] as String,
            productName: order['productName'] as String,
            totalPrice: order['totalPrice'] as String,
            status: order['status'] as String,
            imageAsset: order['image'] as String,
            date: order['date'] as String,
            orderData: order,
          ),
        ),
      );
    } on Exception catch (error, stackTrace) {
      debugPrint('Could not open order from notification: $error\n$stackTrace');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pesanan tidak bisa dibuka. Coba lagi.')),
      );
    }
  }

  Map<String, dynamic> _mapOrder(Map<String, dynamic> row) {
    final address = row['shipping_address'] is Map
        ? Map<String, dynamic>.from(row['shipping_address'] as Map)
        : <String, dynamic>{};
    final items = (row['order_items'] as List? ?? const [])
        .whereType<Map>()
        .map((item) {
          final value = Map<String, dynamic>.from(item);
          return <String, dynamic>{
            'productId': value['product_id'],
            'name': value['product_name'] ?? 'Produk',
            'image': value['image_path'] ?? '',
            'price': value['unit_price'] ?? 0,
            'quantity': value['quantity'] ?? 1,
            'size': value['selected_size'] ?? '',
            'color': value['selected_color'] ?? '',
          };
        })
        .toList();
    final firstItem = items.firstOrNull ?? <String, dynamic>{};
    final date = DateTime.tryParse(row['created_at']?.toString() ?? '');
    final statusHistory =
        (row['order_status_history'] as List? ?? const []).whereType<Map>().map(
          (event) {
            final value = Map<String, dynamic>.from(event);
            return <String, dynamic>{
              'status': value['status'],
              'description': value['description'],
              'timestamp': value['created_at'],
            };
          },
        ).toList()..sort((left, right) {
          final leftTime = DateTime.tryParse(
            left['timestamp']?.toString() ?? '',
          );
          final rightTime = DateTime.tryParse(
            right['timestamp']?.toString() ?? '',
          );
          return (leftTime ?? DateTime.fromMillisecondsSinceEpoch(0)).compareTo(
            rightTime ?? DateTime.fromMillisecondsSinceEpoch(0),
          );
        });
    final returnRequests = (row['return_requests'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final reviews = (row['reviews'] as List? ?? const [])
        .whereType<Map>()
        .map((review) => review['product_id'])
        .whereType<String>()
        .toList();
    final total = (row['total'] as num?)?.toInt() ?? 0;
    final email = supabaseClient.auth.currentUser?.email ?? '';
    return {
      'orderId': row['order_code'] as String,
      'backendOrderId': row['id'] as String,
      'isBackendOrder': true,
      'isLocalOrder': false,
      'productName': items.length > 1
          ? '${firstItem['name']} + ${items.length - 1} produk'
          : firstItem['name'] ?? 'Pesanan',
      'image': firstItem['image'] ?? '',
      'totalPrice': 'Rp ${total.toString()}',
      'totalAmount': total,
      'subtotalAmount': (row['subtotal'] as num?)?.toInt() ?? 0,
      'shippingFee': (row['shipping_fee'] as num?)?.toInt() ?? 0,
      'discountAmount': (row['discount_amount'] as num?)?.toInt() ?? 0,
      'voucherCode': row['voucher_code'] ?? '',
      'paymentMethod': row['payment_method'] ?? '',
      'paymentStatus': row['payment_status'] ?? 'pending',
      'status': row['status'] ?? 'Belum Bayar',
      'recipientName': address['name'] ?? 'Penerima pesanan',
      'recipientPhone': address['phone'] ?? '',
      'recipientEmail': email,
      'shippingAddress': address['address'] ?? 'Alamat belum tersedia',
      'postalCode': address['postal_code'] ?? '',
      'ownerScope': widget.accountScope,
      'date': date == null ? '' : '${date.day}/${date.month}/${date.year}',
      'createdAt': row['created_at'],
      'completedAt': row['completed_at'],
      'items': items,
      'returnRequest': returnRequests.firstOrNull,
      'reviewedProductIds': reviews,
      'statusHistory': statusHistory,
      'carrier': row['carrier'],
      'trackingNumber': row['tracking_number'],
      'trackingUrl': row['tracking_url'],
      'shippingQuoteId': row['shipping_quote_id'],
      'shippingService': row['shipping_service'],
    };
  }

  String _formatDate(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '';
    final local = date.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year} • '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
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
          'Notifikasi',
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
      ),
      body: SafeArea(
        bottom: true,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      TextButton(
                        onPressed: _loadNotifications,
                        child: const Text('Coba lagi'),
                      ),
                    ],
                  ),
                ),
              )
            : _notifications.isEmpty
            ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: const EmptyStateView(
                    icon: Icons.notifications_none_rounded,
                    title: 'Belum ada notifikasi',
                    message: 'Pembaruan pesanan, promo, dan chat akan muncul di sini.',
                    showIcon: false,
                  ),
                ),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _notifications.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final notification = _notifications[index];
                      final date = _formatDate(notification['created_at']);
                      return Material(
                        color: AppColors.cardSurface,
                        borderRadius: BorderRadius.circular(AppRadii.card),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(AppRadii.card),
                          onTap: () => _openNotification(notification),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  _iconForType(notification['type'] as String?),
                                  color: AppColors.primary,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        notification['title']?.toString() ?? '',
                                        style: TextStyle(
                                          color: AppColors.textPrimary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        notification['body']?.toString() ?? '',
                                        style: TextStyle(
                                          color: AppColors
                                              .textSecondaryHighContrast,
                                          fontSize: 12,
                                          height: 1.35,
                                        ),
                                      ),
                                      if (date.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          date,
                                          style: TextStyle(
                                            color: AppColors.textMuted,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textMuted,
                                  size: 20,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
      ),
    );
  }

  IconData _iconForType(String? type) => switch (type) {
    'payment' => Icons.account_balance_wallet_outlined,
    'promotion' => Icons.local_offer_outlined,
    'chat' => Icons.chat_bubble_outline_rounded,
    'return' => Icons.assignment_return_outlined,
    _ => Icons.local_shipping_outlined,
  };
}
