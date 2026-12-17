import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/order_store.dart';
import '../data/firebase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';
import '../widgets/order_status_label.dart';
import '../widgets/product_image_view.dart';
import '../widgets/standard_tap_target.dart';
import 'order_tracking_screen.dart';

class OrderHistoryScreen extends StatefulWidget {
  const OrderHistoryScreen({
    super.key,
    this.accountScope = 'guest',
    this.initialFilter = 'Semua',
    this.onOrderPaid,
    this.onAddressChange,
  });

  final String accountScope;
  final String initialFilter;
  final Future<void> Function(Map<String, dynamic> order)? onOrderPaid;
  final Future<Map<String, String>?> Function()? onAddressChange;

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  late String _selectedFilter;
  bool _isLoadingOrders = true;
  String? _loadError;
  List<Map<String, dynamic>> _backendOrders = [];
  RealtimeChannel? _orderChannel;

  final List<String> _filters = [
    'Semua',
    'Belum dibayar',
    'Dikemas',
    'Dikirim',
    'Selesai',
    'Gagal atau kedaluwarsa',
    'Dibatalkan',
  ];

  @override
  void initState() {
    super.initState();
    _selectedFilter = widget.initialFilter;
    _loadOrders();
    _subscribeToOrderUpdates();
  }

  void _subscribeToOrderUpdates() {
    if (!isFirebaseConfigured) return;
    final userId = firebaseClient.auth.currentUser?.id;
    if (userId == null) return;
    _orderChannel = firebaseClient
        .channel('order-history:$userId')
        .onFirestoreChanges(
          event: FirestoreChangeEvent.all,
          schema: 'public',
          table: 'orders',
          filter: FirestoreChangeFilter(
            type: FirestoreChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (_) => unawaited(_loadOrders(showLoading: false)),
        )
        .onFirestoreChanges(
          event: FirestoreChangeEvent.all,
          schema: 'public',
          table: 'order_status_history',
          callback: (_) => unawaited(_loadOrders(showLoading: false)),
        )
        .onFirestoreChanges(
          event: FirestoreChangeEvent.all,
          schema: 'public',
          table: 'return_requests',
          callback: (_) => unawaited(_loadOrders(showLoading: false)),
        )
        .subscribe();
  }

  @override
  void dispose() {
    final channel = _orderChannel;
    if (channel != null) unawaited(firebaseClient.removeChannel(channel));
    super.dispose();
  }

  Future<void> _loadOrders({bool showLoading = true}) async {
    if (showLoading) {
      setState(() {
        _isLoadingOrders = true;
        _loadError = null;
      });
    }
    try {
      if (isFirebaseConfigured && firebaseClient.auth.currentUser != null) {
        _backendOrders = [];
        final rows = await firebaseClient
            .from('orders')
            .select(
              '*, order_items(*), return_requests(*), reviews(*), order_status_history(*)',
            )
            .order('created_at', ascending: false);
        final currentUser = firebaseClient.auth.currentUser!;
        final email = currentUser.email ?? '';
        final reviewRows = await firebaseClient
            .from('reviews')
            .select('order_id, product_id')
            .eq('user_id', currentUser.id);
        final reviewedProductsByOrder = <String, List<String>>{};
        for (final review in reviewRows) {
          final orderId = review['order_id']?.toString();
          final productId = review['product_id']?.toString();
          if (orderId == null || productId == null) continue;
          reviewedProductsByOrder.putIfAbsent(orderId, () => []).add(productId);
        }
        _backendOrders = rows.map((row) {
          final address = row['shipping_address'] is Map
              ? Map<String, dynamic>.from(row['shipping_address'] as Map)
              : <String, dynamic>{};
          final items =
              (row['items'] as List? ?? row['order_items'] as List? ?? const [])
                  .whereType<Map>()
                  .map((item) {
                    final value = Map<String, dynamic>.from(item);
                    return <String, dynamic>{
                      'productId': value['product_id'],
                      'name': value['product_name'] ?? 'Produk',
                      'image': value['image_path'] ?? '',
                      'price': value['unit_price'] ?? value['price'] ?? 0,
                      'quantity': value['quantity'] ?? 1,
                      'size': value['selected_size'] ?? '',
                      'color': value['selected_color'] ?? '',
                    };
                  })
                  .toList();
          final firstItem = items.isEmpty ? <String, dynamic>{} : items.first;
          final date = DateTime.tryParse(row['created_at']?.toString() ?? '');
          final returnRequests = (row['return_requests'] as List? ?? const [])
              .whereType<Map>()
              .map((request) => Map<String, dynamic>.from(request))
              .toList();
          final returnRequest = returnRequests.isEmpty
              ? null
              : returnRequests.first;
          final reviewedProductIds =
              reviewedProductsByOrder[row['id']?.toString()] ?? <String>[];
          final statusHistory =
              (row['status_history'] as List? ??
                      row['order_status_history'] as List? ??
                      const [])
                  .whereType<Map>()
                  .map((event) {
                    final value = Map<String, dynamic>.from(event);
                    return <String, dynamic>{
                      'status': value['status'],
                      'description': value['description'],
                      'timestamp': value['created_at'],
                      'paymentStatus': value['payment_status'],
                    };
                  })
                  .toList()
                ..sort((first, second) {
                  final firstTime = DateTime.tryParse(
                    first['timestamp']?.toString() ?? '',
                  );
                  final secondTime = DateTime.tryParse(
                    second['timestamp']?.toString() ?? '',
                  );
                  return (firstTime ?? DateTime.fromMillisecondsSinceEpoch(0))
                      .compareTo(
                        secondTime ?? DateTime.fromMillisecondsSinceEpoch(0),
                      );
                });
          return <String, dynamic>{
            'orderId': row['order_code'] as String,
            'backendOrderId': row['id'] as String,
            'isBackendOrder': true,
            'isLocalOrder': false,
            'productName': items.length > 1
                ? '${firstItem['name']} + ${items.length - 1} produk'
                : firstItem['name'] ?? 'Pesanan',
            'qty': items.fold<int>(
              0,
              (total, item) =>
                  total + ((item['quantity'] as num?)?.toInt() ?? 0),
            ),
            'image': firstItem['image'] ?? '',
            'totalPrice': _formatRupiah((row['total'] as num?)?.toInt() ?? 0),
            'totalAmount': (row['total'] as num?)?.toInt() ?? 0,
            'subtotalAmount': (row['subtotal'] as num?)?.toInt() ?? 0,
            'shippingFee': (row['shipping_fee'] as num?)?.toInt() ?? 0,
            'discountAmount': (row['discount_amount'] as num?)?.toInt() ?? 0,
            'voucherCode': row['voucher_code'] ?? 'Tanpa Voucher',
            'paymentMethod': row['payment_method'] ?? '',
            'paymentStatus': row['payment_status'] ?? 'pending',
            'status': row['status'] ?? 'Belum Bayar',
            'recipientName': address['name'] ?? 'Penerima pesanan',
            'recipientPhone': address['phone'] ?? '',
            'recipientEmail': email,
            'shippingAddress': address['address'] ?? 'Alamat belum tersedia',
            'postalCode': address['postal_code'] ?? '',
            'shippingQuoteId': row['shipping_quote_id'],
            'shippingProvider': row['shipping_provider'],
            'shippingService': row['shipping_service'],
            'trackingNumber': row['tracking_number'],
            'trackingUrl': row['tracking_url'],
            'carrier': row['carrier'],
            'ownerScope': widget.accountScope,
            'date': date == null
                ? ''
                : '${date.day}/${date.month}/${date.year}',
            'createdAt': row['created_at'],
            'completedAt': row['completed_at'],
            'items': items,
            'returnRequest': returnRequest,
            'reviewedProductIds': reviewedProductIds,
            'statusHistory': statusHistory,
          };
        }).toList();
      } else {
        await OrderStore.loadPersistedOrders(accountScope: widget.accountScope);
        _backendOrders = [];
      }
      if (!mounted) return;
      setState(() => _isLoadingOrders = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingOrders = false;
        _loadError = 'Riwayat pesanan gagal dimuat. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final allOrders =
        isFirebaseConfigured && firebaseClient.auth.currentUser != null
        ? _backendOrders
        : OrderStore.orders;

    final filteredOrders = allOrders
        .where(
          (order) => OrderStore.matchesStatusFilter(
            order['status'] as String,
            _selectedFilter,
          ),
        )
        .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.appBarSurface,
        elevation: 0,
        centerTitle: true,
        toolbarHeight: AppBackButton.toolbarHeight,
        leadingWidth: AppBackButton.leadingWidth,
        title: Text(
          'Riwayat Pesanan',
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
        child: _isLoadingOrders
            ? const Center(child: CircularProgressIndicator())
            : _loadError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _loadError!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _loadOrders,
                        child: const Text('Coba lagi'),
                      ),
                    ],
                  ),
                ),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Column(
                    children: [
                      Container(
                        key: const ValueKey('order-history-filter-bar'),
                        height: 48,
                        color: AppColors.cardSurface,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: _filters.length,
                          itemBuilder: (context, index) {
                            final filter = _filters[index];
                            final isSelected = _selectedFilter == filter;

                            return StandardTapTarget(
                              onTap: () =>
                                  setState(() => _selectedFilter = filter),
                              borderRadius: BorderRadius.circular(
                                AppRadii.control,
                              ),
                              child: Container(
                                height: 48,
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                margin: const EdgeInsets.only(right: 6),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: isSelected
                                          ? AppColors.borderFocused
                                          : Colors.transparent,
                                      width: 1,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  filter,
                                  style: TextStyle(
                                    color: isSelected
                                        ? AppColors.primary
                                        : AppColors.textSecondary,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      Divider(height: 1, color: AppColors.border),
                      Expanded(
                        child: filteredOrders.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.inventory_2_outlined,
                                      size: 48,
                                      color: AppColors.textMuted,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Belum ada pesanan berstatus "$_selectedFilter".',
                                      style: TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(16),
                                itemCount: filteredOrders.length,
                                separatorBuilder: (context, index) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final order = filteredOrders[index];
                                  final status = order['status'] as String;
                                  final normalizedStatus = status.toLowerCase();
                                  final statusColor =
                                      normalizedStatus.contains('selesai')
                                      ? AppColors.successText
                                      : (normalizedStatus.contains(
                                                  'menunggu',
                                                ) ||
                                                normalizedStatus.contains(
                                                  'belum',
                                                ) ||
                                                normalizedStatus.contains(
                                                  'gagal',
                                                ) ||
                                                normalizedStatus.contains(
                                                  'kedaluwarsa',
                                                ) ||
                                                normalizedStatus.contains(
                                                  'dibatalkan',
                                                )
                                            ? AppColors.warningText
                                            : AppColors.primaryText);

                                  return StandardTapTarget(
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (context) =>
                                              OrderTrackingScreen(
                                                orderId:
                                                    order['orderId'] as String,
                                                productName:
                                                    order['productName']
                                                        as String,
                                                totalPrice:
                                                    order['totalPrice']
                                                        as String,
                                                status: status,
                                                imageAsset:
                                                    order['image'] as String,
                                                date: order['date'] as String,
                                                recipientName:
                                                    order['recipientName']
                                                        as String? ??
                                                    'Penerima pesanan',
                                                shippingAddress:
                                                    order['shippingAddress']
                                                        as String? ??
                                                    'Alamat belum tersedia',
                                                isLocalOrder:
                                                    order['isLocalOrder'] ==
                                                    true,
                                                isSample:
                                                    order['isSample'] == true,
                                                orderData: order,
                                                onOrderPaid: widget.onOrderPaid,
                                                onAddressChange:
                                                    widget.onAddressChange,
                                              ),
                                        ),
                                      );
                                    },
                                    borderRadius: BorderRadius.circular(
                                      AppRadii.card,
                                    ),
                                    child: Ink(
                                      key: ValueKey(
                                        'order-history-card-${order['orderId']}',
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.cardSurface,
                                        borderRadius: BorderRadius.circular(
                                          AppRadii.card,
                                        ),
                                      ),
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  'Nomor pesanan #${order['orderId']}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color:
                                                        AppColors.textPrimary,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 4,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: statusColor.withAlpha(
                                                    25,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        AppRadii.control,
                                                      ),
                                                ),
                                                child: Text(
                                                  orderStatusLabel(status),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: statusColor,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          Row(
                                            children: [
                                              ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      AppRadii.control,
                                                    ),
                                                child: ProductImageView(
                                                  imageAsset:
                                                      order['image']
                                                          as String? ??
                                                      '',
                                                  semanticLabel:
                                                      order['productName']
                                                          as String? ??
                                                      'Produk pesanan',
                                                  width: 64,
                                                  height: 64,
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      order['productName']
                                                          as String,
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        color: AppColors
                                                            .textPrimary,
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      '${order['qty']} produk • ${order['date']}',
                                                      style: TextStyle(
                                                        color: AppColors
                                                            .textSecondary,
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 12,
                                            ),
                                            child: Divider(
                                              color: AppColors.border,
                                              height: 1,
                                            ),
                                          ),
                                          Row(
                                            key: ValueKey(
                                              'order-history-total-row-${order['orderId']}',
                                            ),
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  'Total pesanan',
                                                  style: TextStyle(
                                                    color:
                                                        AppColors.textSecondary,
                                                    fontSize: 13,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Align(
                                                  alignment:
                                                      Alignment.centerRight,
                                                  child: Text(
                                                    order['totalPrice']
                                                        as String,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    textAlign: TextAlign.end,
                                                    style: TextStyle(
                                                      color:
                                                          AppColors.priceText,
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  static String _formatRupiah(int value) {
    final digits = value.toString();
    final separator = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${digits.replaceAllMapped(separator, (match) => '${match[1]}.')}';
  }
}
