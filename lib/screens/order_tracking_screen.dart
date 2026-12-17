import 'dart:async';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../data/order_store.dart';
import '../data/review_image_store.dart';
import '../data/firebase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radii.dart';
import '../theme/app_typography.dart';
import '../widgets/app_back_button.dart';
import '../widgets/order_status_label.dart';
import '../widgets/product_image_view.dart';
import '../widgets/theme_stable_input.dart';
import 'payment_gateway_screen.dart';

class OrderTrackingScreen extends StatefulWidget {
  const OrderTrackingScreen({
    super.key,
    required this.orderId,
    required this.productName,
    required this.totalPrice,
    required this.status,
    required this.imageAsset,
    required this.date,
    this.recipientName = 'Penerima pesanan',
    this.shippingAddress = 'Alamat belum tersedia',
    this.isLocalOrder = false,
    this.isSample = false,
    this.orderData,
    this.onOrderPaid,
    this.onAddressChange,
  });

  final String orderId;
  final String productName;
  final String totalPrice;
  final String status;
  final String imageAsset;
  final String date;
  final String recipientName;
  final String shippingAddress;
  final bool isLocalOrder;
  final bool isSample;
  final Map<String, dynamic>? orderData;
  final Future<void> Function(Map<String, dynamic> order)? onOrderPaid;
  final Future<Map<String, String>?> Function()? onAddressChange;

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  late Map<String, dynamic> _order;
  bool _isUpdating = false;
  String? _actionError;
  RealtimeChannel? _orderChannel;

  @override
  void initState() {
    super.initState();
    _order = Map<String, dynamic>.from(
      widget.orderData ??
          {
            'orderId': widget.orderId,
            'productName': widget.productName,
            'totalPrice': widget.totalPrice,
            'status': widget.status,
            'image': widget.imageAsset,
            'date': widget.date,
            'recipientName': widget.recipientName,
            'shippingAddress': widget.shippingAddress,
            'isLocalOrder': widget.isLocalOrder,
            'isSample': widget.isSample,
          },
    );
    _subscribeToOrderUpdates();
  }

  void _subscribeToOrderUpdates() {
    final orderId = _order['backendOrderId'];
    if (!_isBackendOrder || orderId is! String) return;
    _orderChannel = firebaseClient
        .channel('order-tracking:$orderId')
        .onFirestoreChanges(
          event: FirestoreChangeEvent.all,
          schema: 'public',
          table: 'orders',
          filter: FirestoreChangeFilter(
            type: FirestoreChangeFilterType.eq,
            column: 'id',
            value: orderId,
          ),
          callback: (_) => unawaited(_refreshBackendOrder()),
        )
        .onFirestoreChanges(
          event: FirestoreChangeEvent.all,
          schema: 'public',
          table: 'order_status_history',
          callback: (_) => unawaited(_refreshBackendOrder()),
        )
        .onFirestoreChanges(
          event: FirestoreChangeEvent.all,
          schema: 'public',
          table: 'return_requests',
          callback: (_) => unawaited(_refreshBackendOrder()),
        )
        .subscribe();
  }

  Future<void> _refreshBackendOrder() async {
    final orderId = _order['backendOrderId'];
    if (orderId is! String) return;
    try {
      final row = await firebaseClient
          .from('orders')
          .select(
            'status, payment_status, completed_at, carrier, tracking_number, tracking_url, shipping_status, order_status_history(*), shipping_status_events(*), return_requests(*), reviews(*)',
          )
          .eq('id', orderId)
          .single();
      final history =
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
      final returns = (row['return_requests'] as List? ?? const [])
          .whereType<Map>()
          .map((request) => Map<String, dynamic>.from(request))
          .toList();
      final reviews = (row['reviews'] as List? ?? const [])
          .whereType<Map>()
          .map((review) => review['product_id'])
          .whereType<String>()
          .toList();
      if (reviews.isEmpty) {
        final storedReviews = await firebaseClient
            .from('reviews')
            .select('product_id')
            .eq('order_id', orderId);
        reviews.addAll(
          storedReviews.map((review) => review['product_id'] as String),
        );
      }
      final shippingTimeline =
          (row['shipping_status_events'] as List? ?? const [])
              .whereType<Map>()
              .map((event) {
                final value = Map<String, dynamic>.from(event);
                return <String, dynamic>{
                  'status': value['provider_status'] ?? value['event'],
                  'description': value['description'],
                  'timestamp': value['created_at'],
                };
              })
              .toList();
      if (!mounted) return;
      setState(() {
        _order = {
          ..._order,
          'status': row['status'],
          'paymentStatus': row['payment_status'],
          'completedAt': row['completed_at'],
          'carrier': row['carrier'],
          'trackingNumber': row['tracking_number'],
          'trackingUrl': row['tracking_url'],
          'shippingStatus': row['shipping_status'],
          'statusHistory': history,
          'shippingTimeline': shippingTimeline,
          'returnRequest': returns.firstOrNull,
          'reviewedProductIds': reviews,
        };
      });
    } on Exception catch (error, stackTrace) {
      debugPrint('Could not load the latest order status: $error\n$stackTrace');
      if (!mounted) return;
      setState(() => _actionError = 'Status pesanan gagal dimuat. Coba lagi.');
    }
  }

  @override
  void dispose() {
    final channel = _orderChannel;
    if (channel != null) unawaited(firebaseClient.removeChannel(channel));
    super.dispose();
  }

  String get _status => _order['status'] as String;
  bool get _isLocalOrder => _order['isLocalOrder'] == true;
  bool get _isBackendOrder => _order['isBackendOrder'] == true;
  bool get _isSample => _order['isSample'] == true;
  bool get _isDelivered => _status.toLowerCase().contains('selesai');
  bool get _isPendingPayment =>
      _status.toLowerCase().contains('menunggu pembayaran') ||
      _status.toLowerCase().contains('belum bayar');
  Map<String, dynamic>? get _returnRequest {
    final request = _order['returnRequest'];
    return request is Map ? Map<String, dynamic>.from(request) : null;
  }

  bool get _canRequestReturn {
    if (_isBackendOrder) {
      final completedAt = DateTime.tryParse(
        _order['completedAt']?.toString() ?? '',
      );
      final now = DateTime.now();
      return _isDelivered &&
          _returnRequest == null &&
          completedAt != null &&
          !now.isBefore(completedAt) &&
          !now.isAfter(completedAt.add(const Duration(days: 7)));
    }
    return _isLocalOrder && OrderStore.canRequestReturn(_order);
  }

  bool get _canRetryPayment => _isBackendOrder
      ? _isPendingPayment
      : _isLocalOrder &&
            (_isPendingPayment ||
                _status.toLowerCase().contains('gagal') ||
                _status.toLowerCase().contains('kedaluwarsa'));
  bool get _canCancelOrder => _isBackendOrder
      ? _isPendingPayment
      : _isLocalOrder &&
            (_isPendingPayment ||
                _status.toLowerCase().contains('gagal') ||
                _status.toLowerCase().contains('kedaluwarsa') ||
                _status.toLowerCase().contains('dikemas'));
  bool get _canAdvanceFulfillment =>
      _isLocalOrder &&
      (_status.toLowerCase().contains('dikemas') ||
          _status.toLowerCase().contains('dikirim'));
  bool get _canConfirmReceipt => _isBackendOrder && _status == 'Dikirim';

  Future<void> _writeProductReview(Map item) async {
    var selectedRating = 0;
    var comment = '';
    final imagePaths = <String>[];
    final review = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Ulas ${item['name'] ?? 'produk'}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Bagaimana pengalaman Anda berbelanja?'),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    5,
                    (index) => IconButton(
                      tooltip: 'Beri ${index + 1} bintang',
                      onPressed: () =>
                          setDialogState(() => selectedRating = index + 1),
                      icon: Icon(
                        index < selectedRating
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: AppColors.ratingStar,
                      ),
                    ),
                  ),
                ),
                ThemeStableInput(
                  child: TextField(
                    maxLength: 500,
                    maxLines: 4,
                    onChanged: (value) => comment = value,
                    decoration: const InputDecoration(
                      labelText: 'Ulasan (opsional)',
                      hintText: 'Ceritakan kualitas produk yang Anda terima',
                    ),
                  ),
                ),
                Text(
                  _isBackendOrder
                      ? 'Ulasan tersimpan di akun dan diverifikasi berdasarkan pesanan.'
                      : 'Ulasan demo tersimpan di perangkat.',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: imagePaths.length >= 3
                      ? null
                      : () async {
                          final images = await ImagePicker().pickMultiImage(
                            imageQuality: 80,
                            maxWidth: 1200,
                          );
                          if (images.isEmpty) return;
                          setDialogState(() {
                            imagePaths.addAll(
                              images.map((image) => image.path),
                            );
                            if (imagePaths.length > 3) {
                              imagePaths.removeRange(3, imagePaths.length);
                            }
                          });
                        },
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(
                    imagePaths.isEmpty
                        ? 'Tambah foto (maksimal 3)'
                        : '${imagePaths.length}/3 foto dipilih',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: selectedRating == 0
                  ? null
                  : () => Navigator.pop(dialogContext, {
                      'rating': selectedRating,
                      'comment': comment,
                      'imagePaths': List<String>.from(imagePaths),
                    }),
              child: const Text('Kirim ulasan'),
            ),
          ],
        ),
      ),
    );
    if (review == null || !mounted) return;

    setState(() {
      _isUpdating = true;
      _actionError = null;
    });
    try {
      final productId = item['productId'] as String;
      final rating = review['rating'] as int;
      final comment = review['comment'] as String;
      final reviewImagePaths =
          (review['imagePaths'] as List?)?.whereType<String>().toList() ??
          const <String>[];
      late Map<String, dynamic> updatedOrder;
      if (_isBackendOrder) {
        final user = firebaseClient.auth.currentUser;
        if (user == null) throw StateError('Sesi akun sudah berakhir.');
        final reviewId = const Uuid().v4();
        final uploadedPaths = await ReviewImageStore.upload(
          reviewId: reviewId,
          localPaths: reviewImagePaths,
        );
        try {
          await firebaseClient.from('reviews').insert({
            'id': reviewId,
            'order_id': _order['backendOrderId'],
            'product_id': productId,
            'user_id': user.id,
            'rating': rating,
            'comment': comment,
            'image_paths': uploadedPaths,
          });
        } catch (_) {
          await ReviewImageStore.remove(uploadedPaths);
          rethrow;
        }
        final reviewedIds = [
          ...(_order['reviewedProductIds'] as List? ?? const [])
              .whereType<String>(),
          productId,
        ];
        updatedOrder = {..._order, 'reviewedProductIds': reviewedIds};
      } else {
        await OrderStore.submitReview(
          orderId: widget.orderId,
          productId: productId,
          rating: rating,
          comment: comment,
        );
        final localOrder = OrderStore.orderFor(widget.orderId);
        if (localOrder == null) {
          throw Exception('Pesanan setelah ulasan tidak ditemukan.');
        }
        updatedOrder = localOrder;
      }
      if (!mounted) return;
      setState(() {
        _order = updatedOrder;
        _isUpdating = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isBackendOrder
                ? 'Ulasan berhasil dikirim.'
                : 'Ulasan demo tersimpan di perangkat.',
          ),
        ),
      );
    } on Exception catch (error) {
      _showReviewSaveError(error);
    } on StateError catch (error) {
      _showReviewSaveError(error);
    } on ArgumentError catch (error) {
      _showReviewSaveError(error);
    }
  }

  void _showReviewSaveError(Object error) {
    debugPrint('Could not save product review: $error');
    if (!mounted) return;
    setState(() {
      _isUpdating = false;
      _actionError = 'Ulasan tidak bisa disimpan. Coba lagi.';
    });
  }

  Widget _buildCustomerReviewsCard() {
    final itemsByProduct = <String, Map>{};
    for (final item
        in (_order['items'] as List? ?? const []).whereType<Map>()) {
      final productId = item['productId'];
      if (productId is String && productId.isNotEmpty) {
        itemsByProduct.putIfAbsent(productId, () => item);
      }
    }
    final reviewedProductIds =
        (_order['reviewedProductIds'] as List? ?? const []).whereType<String>();

    return Container(
      key: const ValueKey('tracking-customer-reviews-card'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ulasan pelanggan',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _isBackendOrder
                ? 'Beri penilaian untuk produk yang Anda terima. Ulasan hanya bisa dikirim untuk pesanan yang sudah selesai.'
                : 'Beri penilaian untuk produk yang Anda terima. Ulasan hanya tersimpan di perangkat dalam mode demo.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          for (final item in itemsByProduct.values) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item['name']?.toString() ?? 'Produk pesanan',
                        style: AppTypography.authFieldLabel.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if ((item['size']?.toString() ?? '').isNotEmpty ||
                          (item['color']?.toString() ?? '').isNotEmpty)
                        Text(
                          [
                            if ((item['size']?.toString() ?? '').isNotEmpty)
                              'Ukuran ${item['size']}',
                            if ((item['color']?.toString() ?? '').isNotEmpty)
                              'Warna ${item['color']}',
                          ].join(' • '),
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ),
                if (reviewedProductIds.contains(item['productId']))
                  Text(
                    'Sudah diulas',
                    style: TextStyle(
                      color: AppColors.successText,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                else
                  OutlinedButton(
                    onPressed: _isUpdating
                        ? null
                        : () => _writeProductReview(item),
                    child: const Text('Beri ulasan'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _advanceFulfillment() async {
    setState(() {
      _isUpdating = true;
      _actionError = null;
    });
    try {
      final order = await OrderStore.advanceFulfillment(widget.orderId);
      if (!mounted) return;
      setState(() {
        _order = order;
        _isUpdating = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _actionError = 'Status pesanan tidak bisa diperbarui. Coba lagi.';
      });
    } on StateError {
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _actionError = 'Status pesanan tidak bisa diperbarui. Coba lagi.';
      });
    }
  }

  Future<void> _confirmOrderReceived() async {
    final orderId = _order['backendOrderId'];
    if (!_canConfirmReceipt || orderId is! String || _isUpdating) return;
    setState(() {
      _isUpdating = true;
      _actionError = null;
    });
    try {
      await firebaseClient.rpc(
        'confirm_order_received',
        params: {'p_order_id': orderId},
      );
      if (!mounted) return;
      setState(() {
        _order = {
          ..._order,
          'status': 'Selesai',
          'completedAt': DateTime.now().toIso8601String(),
        };
        _isUpdating = false;
      });
    } on Exception catch (error, stackTrace) {
      debugPrint('Could not confirm order receipt: $error\n$stackTrace');
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _actionError = 'Konfirmasi penerimaan belum tersimpan. Coba lagi.';
      });
    }
  }

  Future<void> _cancelOrder() async {
    final shouldCancel = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialogAnimation(context),
      builder: (context) => AppMotion.dialogScaleTransition(
        AlertDialog(
          title: const Text('Batalkan pesanan?'),
          content: Text(
            _status.toLowerCase().contains('dikemas')
                ? 'Pesanan akan dibatalkan sebelum dikirim. Pengembalian dana belum bisa diproses lewat aplikasi.'
                : 'Pesanan ini akan dibatalkan dan tidak diteruskan ke proses berikutnya.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Kembali'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Batalkan pesanan'),
            ),
          ],
        ),
      ),
    );
    if (shouldCancel != true || !mounted) return;
    setState(() {
      _isUpdating = true;
      _actionError = null;
    });
    try {
      late Map<String, dynamic> order;
      if (_isBackendOrder) {
        if (_order['paymentMethod'] == 'COD (Bayar di Tempat)') {
          await firebaseClient.rpc(
            'cancel_pending_cod_order',
            params: {'p_order_id': _order['backendOrderId']},
          );
        } else {
          await firebaseClient.rpc(
            'cancel_pending_cod_order',
            params: {'p_order_id': _order['backendOrderId']},
          );
        }
        order = {..._order, 'status': 'Dibatalkan'};
      } else {
        order = await OrderStore.cancelOrder(widget.orderId);
      }
      if (!mounted) return;
      setState(() {
        _order = order;
        _isUpdating = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _actionError = 'Pesanan tidak bisa dibatalkan. Coba lagi.';
      });
    } on StateError {
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _actionError = 'Pesanan tidak bisa dibatalkan. Coba lagi.';
      });
    }
  }

  Future<void> _retryPayment() async {
    final items = (_order['items'] as List? ?? const [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    final total = _order['totalAmount'] as int? ?? 0;
    if (items.isEmpty || total <= 0) {
      setState(
        () => _actionError =
            'Rincian pembayaran pesanan ini tidak lengkap untuk dicoba ulang.',
      );
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (context) => PaymentGatewayScreen(
          totalAmount: total,
          subtotalAmount: _order['subtotalAmount'] as int? ?? total,
          shippingFee: _order['shippingFee'] as int? ?? 0,
          discountAmount: _order['discountAmount'] as int? ?? 0,
          voucherCode: _order['voucherCode'] as String? ?? 'Tanpa Voucher',
          paymentMethod: _order['paymentMethod'] as String? ?? 'GoPay / QRIS',
          userName: _order['recipientName'] as String? ?? '',
          userEmail: _order['recipientEmail'] as String? ?? '',
          recipientPhone: _order['recipientPhone'] as String? ?? '',
          shippingAddress: _order['shippingAddress'] as String? ?? '',
          accountScope: _order['ownerScope'] as String? ?? 'guest',
          orderItems: items,
          orderId: widget.orderId,
          useFirebaseBackend: _order['isBackendOrder'] == true,
          shippingQuoteId: _order['shippingQuoteId']?.toString(),
          shippingService: _order['shippingService']?.toString() ?? '',
          recipientPostalCode: _order['postalCode']?.toString() ?? '',
          onAddressChange: widget.onAddressChange,
          onPaymentConfirmed: widget.onOrderPaid == null
              ? null
              : () => widget.onOrderPaid!(Map<String, dynamic>.from(_order)),
        ),
      ),
    );
  }

  Future<void> _requestReturn() async {
    var reasonText = '';
    String? reasonError;
    final reason = await showDialog<String>(
      context: context,
      animationStyle: AppMotion.dialogAnimation(context),
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) =>
            AppMotion.dialogScaleTransition(
              AlertDialog(
                title: const Text('Ajukan retur'),
                content: ThemeStableInput(
                  child: TextField(
                    key: const ValueKey('return-reason-field'),
                    minLines: 3,
                    maxLines: 5,
                    maxLength: 300,
                    onChanged: (value) {
                      reasonText = value;
                      if (reasonError != null) {
                        setDialogState(() => reasonError = null);
                      }
                    },
                    decoration: InputDecoration(
                      labelText: 'Jelaskan kendala barang',
                      hintText: 'Minimal 10 karakter',
                      errorText: reasonError,
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Batal'),
                  ),
                  TextButton(
                    onPressed: () {
                      final normalizedReason = reasonText.trim();
                      if (normalizedReason.length < 10) {
                        setDialogState(
                          () => reasonError =
                              'Jelaskan alasan pengajuan minimal 10 karakter.',
                        );
                        return;
                      }
                      Navigator.pop(dialogContext, normalizedReason);
                    },
                    child: const Text('Kirim pengajuan'),
                  ),
                ],
              ),
            ),
      ),
    );
    if (reason == null || !mounted) return;
    if (!_isBackendOrder) {
      await _runReturnAction(
        () => OrderStore.requestReturn(widget.orderId, reason: reason),
      );
      return;
    }
    setState(() {
      _isUpdating = true;
      _actionError = null;
    });
    try {
      await firebaseClient.rpc(
        'request_order_return',
        params: {'p_order_id': _order['backendOrderId'], 'p_reason': reason},
      );
      if (!mounted) return;
      setState(() {
        _order = {
          ..._order,
          'returnRequest': {
            'reason': reason,
            'status': 'Menunggu Tinjauan',
            'created_at': DateTime.now().toIso8601String(),
          },
        };
        _isUpdating = false;
      });
    } on Exception catch (error, stackTrace) {
      debugPrint('Could not submit return request: $error\n$stackTrace');
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _actionError = 'Pengajuan retur belum tersimpan. Coba lagi.';
      });
    }
  }

  Future<void> _runReturnAction(
    Future<Map<String, dynamic>> Function() action,
  ) async {
    setState(() {
      _isUpdating = true;
      _actionError = null;
    });
    try {
      final order = await action();
      if (!mounted) return;
      setState(() {
        _order = order;
        _isUpdating = false;
      });
    } on ArgumentError catch (error) {
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _actionError = error.message?.toString() ?? 'Data retur tidak valid.';
      });
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _actionError = error.message.toString();
      });
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _actionError = 'Data retur lokal tidak valid: ${error.message}';
      });
    } on Exception catch (error) {
      debugPrint('Could not complete return action: $error');
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _actionError = 'Pengajuan retur tidak berhasil. Coba lagi.';
      });
    }
  }

  Widget _buildReturnCard() {
    final request = _returnRequest;
    final completedAt = DateTime.tryParse(
      _order['completedAt']?.toString() ?? '',
    );
    final deadline = _isBackendOrder
        ? completedAt?.add(const Duration(days: 7))
        : OrderStore.returnDeadlineFor(_order);
    final status = request?['status'] as String?;
    final reason = request?['reason'] as String?;
    final canRequest = _canRequestReturn;

    return Container(
      key: const ValueKey('tracking-return-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Retur dan pengembalian dana',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _isBackendOrder
                ? 'Ajukan retur maksimal 7 hari setelah pesanan selesai. Tim toko akan meninjau pengajuan dan memproses pengembalian dana.'
                : 'Ajukan retur maksimal 7 hari setelah pesanan diterima. Proses retur di halaman ini hanya simulasi.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          if (request != null) ...[
            const SizedBox(height: 8),
            Text(
              'Status: ${orderStatusLabel(status ?? '')}',
              style: TextStyle(
                color: AppColors.primaryText,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (reason != null) ...[
              const SizedBox(height: 2),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Text(
                  'Alasan: $reason',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            if (status == 'Menunggu Peninjauan (Simulasi)') ...[
              const SizedBox(height: 8),
              Text(
                'Perubahan status ini hanya tersimpan pada perangkat.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        textStyle: const TextStyle(fontSize: 13),
                      ),
                      onPressed: _isUpdating
                          ? null
                          : () => _runReturnAction(
                              () => OrderStore.resolveReturnRequest(
                                widget.orderId,
                                approved: true,
                              ),
                            ),
                      child: const Text('Setujui retur'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextButton(
                      style: TextButton.styleFrom(
                        textStyle: const TextStyle(fontSize: 13),
                      ),
                      onPressed: _isUpdating
                          ? null
                          : () => _runReturnAction(
                              () => OrderStore.resolveReturnRequest(
                                widget.orderId,
                                approved: false,
                              ),
                            ),
                      child: const Text('Tolak retur'),
                    ),
                  ),
                ],
              ),
            ] else if (status == 'Disetujui (Simulasi)') ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _isUpdating
                      ? null
                      : () => _runReturnAction(
                          () =>
                              OrderStore.markReturnItemReceived(widget.orderId),
                        ),
                  child: const Text('Simulasikan barang retur diterima'),
                ),
              ),
            ] else if (status == 'Barang Diterima (Simulasi)') ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _isUpdating
                      ? null
                      : () => _runReturnAction(
                          () => OrderStore.completeReturnRefund(widget.orderId),
                        ),
                  child: const Text('Simulasikan refund selesai'),
                ),
              ),
            ],
          ] else if (canRequest) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _isUpdating ? null : _requestReturn,
                child: const Text('Ajukan retur'),
              ),
            ),
          ] else if (deadline != null) ...[
            const SizedBox(height: 8),
            Text(
              'Batas pengajuan retur telah lewat.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }

  String _formatStatusTime(Object? timestamp) {
    final date = DateTime.tryParse(timestamp?.toString() ?? '');
    if (date == null) return _order['date'] as String? ?? '';
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} • $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final isDelivered = _isDelivered;
    final latitude = _order['recipientLatitude'];
    final longitude = _order['recipientLongitude'];
    final statusColor = isDelivered
        ? AppColors.successText
        : (_isPendingPayment ||
                  _status.toLowerCase().contains('gagal') ||
                  _status.toLowerCase().contains('kedaluwarsa')
              ? AppColors.warningText
              : AppColors.primary);
    final history = (_order['statusHistory'] as List? ?? const [])
        .map((event) => Map<String, dynamic>.from(event as Map))
        .toList()
        .reversed
        .toList();
    final shippingHistory = (_order['shippingTimeline'] as List? ?? const [])
        .map((event) => Map<String, dynamic>.from(event as Map));
    final timelineSteps =
        _isLocalOrder ? history : [...history, ...shippingHistory]
          ..sort((first, second) {
            final firstTime = DateTime.tryParse(
              first['timestamp']?.toString() ?? '',
            );
            final secondTime = DateTime.tryParse(
              second['timestamp']?.toString() ?? '',
            );
            return (secondTime ?? DateTime.fromMillisecondsSinceEpoch(0))
                .compareTo(firstTime ?? DateTime.fromMillisecondsSinceEpoch(0));
          });

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.appBarSurface,
        elevation: 0,
        centerTitle: true,
        toolbarHeight: AppBackButton.toolbarHeight,
        leadingWidth: AppBackButton.leadingWidth,
        title: Text(
          'Pesanan #${widget.orderId}',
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
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  key: const ValueKey('tracking-order-summary-card'),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.cardSurface,
                    borderRadius: BorderRadius.circular(AppRadii.card),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadii.control),
                        child: ProductImageView(
                          imageAsset:
                              _order['image'] as String? ?? widget.imageAsset,
                          semanticLabel:
                              _order['productName'] as String? ??
                              widget.productName,
                          width: 64,
                          height: 64,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final productName = Text(
                              _order['productName'] as String? ??
                                  widget.productName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            );
                            final orderStatus = Text(
                              orderStatusLabel(_status),
                              key: const ValueKey('tracking-order-status'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            );
                            final totalPrice = Text(
                              _order['totalPrice'] as String? ??
                                  widget.totalPrice,
                              style: TextStyle(
                                color: AppColors.priceText,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            );

                            if (constraints.maxWidth < 250) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  productName,
                                  const SizedBox(height: 4),
                                  totalPrice,
                                  const SizedBox(height: 4),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: orderStatus,
                                  ),
                                ],
                              );
                            }

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: productName),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Align(
                                        alignment: Alignment.topRight,
                                        child: orderStatus,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                totalPrice,
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  key: const ValueKey('tracking-address-card'),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.cardSurface,
                    borderRadius: BorderRadius.circular(AppRadii.card),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Alamat Tujuan Pengiriman',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _isSample
                            ? 'Penerima pesanan'
                            : _order['recipientName'] as String? ??
                                  widget.recipientName,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (!_isSample &&
                          (_order['recipientPhone'] as String? ?? '')
                              .isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          _order['recipientPhone'] as String,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 2),
                      Text(
                        _isSample
                            ? 'Alamat belum tersedia'
                            : _order['shippingAddress'] as String? ??
                                  widget.shippingAddress,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                          height: 1.3,
                        ),
                      ),
                      if (!_isSample &&
                          latitude is num &&
                          longitude is num) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Titik peta: ${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                      if (_order['shippingStatus'] is String &&
                          (_order['shippingStatus'] as String).isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Status kurir: ${_order['shippingStatus']}',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      if (_order['trackingNumber'] is String &&
                          (_order['trackingNumber'] as String).isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          '${_isBackendOrder ? 'Nomor resi' : 'Nomor resi simulasi'}: ${_order['trackingNumber']} • ${_order['carrier'] ?? 'Kurir Demo'}',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                        if (_order['trackingUrl'] is String &&
                            (_order['trackingUrl'] as String).isNotEmpty) ...[
                          const SizedBox(height: 4),
                          TextButton(
                            onPressed: () async {
                              final url = Uri.tryParse(
                                _order['trackingUrl'] as String,
                              );
                              if (url == null || !await canLaunchUrl(url)) {
                                if (mounted) {
                                  setState(
                                    () => _actionError =
                                        'Tautan pelacakan tidak bisa dibuka.',
                                  );
                                }
                                return;
                              }
                              await launchUrl(
                                url,
                                mode: LaunchMode.externalApplication,
                              );
                            },
                            child: const Text('Lacak pengiriman'),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
                if (_isLocalOrder) ...[
                  const SizedBox(height: 8),
                  _buildNotice(
                    'Mode simulasi: status pengiriman bisa diubah manual. Pesanan belum diteruskan ke kurir.',
                  ),
                ],
                if (_order['cancellationNote'] is String) ...[
                  const SizedBox(height: 12),
                  _buildNotice(_order['cancellationNote'] as String),
                ],
                if ((_isLocalOrder || _isBackendOrder) && _isDelivered) ...[
                  const SizedBox(height: 12),
                  _buildCustomerReviewsCard(),
                  const SizedBox(height: 12),
                  _buildReturnCard(),
                ],
                if (_actionError != null) ...[
                  const SizedBox(height: 12),
                  _buildNotice(_actionError!),
                ],
                const SizedBox(height: 16),
                Container(
                  key: const ValueKey('tracking-timeline-card'),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.cardSurface,
                    borderRadius: BorderRadius.circular(AppRadii.card),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isLocalOrder
                            ? 'Riwayat Status Pesanan'
                            : _isSample
                            ? 'Informasi Pengiriman'
                            : 'Status Logistik Pengiriman',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (timelineSteps.isEmpty)
                        Text(
                          'Belum ada pembaruan status.',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        )
                      else
                        ...timelineSteps.asMap().entries.map((entry) {
                          final index = entry.key;
                          final step = entry.value;
                          final isFirst = index == 0;
                          final isLast = index == timelineSteps.length - 1;
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Column(
                                children: [
                                  Container(
                                    width: 14,
                                    height: 14,
                                    decoration: BoxDecoration(
                                      color: isFirst
                                          ? AppColors.primary
                                          : AppColors.border,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  if (!isLast)
                                    Container(
                                      width: 2,
                                      height: 48,
                                      color: AppColors.border,
                                    ),
                                ],
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        orderStatusLabel(
                                          step['status'] as String? ?? '',
                                        ),
                                        style: TextStyle(
                                          color: isFirst
                                              ? AppColors.primary
                                              : AppColors.textPrimary,
                                          fontSize: 13,
                                          fontWeight: isFirst
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                      ),
                                      if (step['description'] is String) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          step['description'] as String,
                                          style: TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 2),
                                      Text(
                                        _formatStatusTime(step['timestamp']),
                                        style: TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          );
                        }),
                    ],
                  ),
                ),
                if (_canRetryPayment ||
                    _canCancelOrder ||
                    _canAdvanceFulfillment ||
                    _canConfirmReceipt)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Column(
                      children: [
                        if (_canRetryPayment)
                          SizedBox(
                            height: 48,
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _isUpdating ? null : _retryPayment,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryActionSurface,
                                foregroundColor: AppColors.primaryForeground,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.control,
                                  ),
                                ),
                              ),
                              child: const Text('Lanjutkan pembayaran'),
                            ),
                          ),
                        if (_canConfirmReceipt)
                          SizedBox(
                            height: 48,
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _isUpdating
                                  ? null
                                  : _confirmOrderReceived,
                              child: const Text('Konfirmasi pesanan diterima'),
                            ),
                          ),
                        if (_canAdvanceFulfillment)
                          SizedBox(
                            height: 48,
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _isUpdating
                                  ? null
                                  : _advanceFulfillment,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryActionSurface,
                                foregroundColor: AppColors.primaryForeground,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.control,
                                  ),
                                ),
                              ),
                              child: Text(
                                _status.toLowerCase().contains('dikemas')
                                    ? 'Simulasikan pesanan dikirim'
                                    : 'Simulasikan pesanan diterima',
                                style: AppTypography.authButtonLabel,
                              ),
                            ),
                          ),
                        if (_canCancelOrder)
                          TextButton(
                            onPressed: _isUpdating ? null : _cancelOrder,
                            child: const Text('Batalkan pesanan'),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNotice(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 13,
          height: 1.4,
        ),
      ),
    );
  }
}
