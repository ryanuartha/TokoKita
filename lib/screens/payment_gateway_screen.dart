import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/order_store.dart';
import '../data/supabase_client.dart';
import '../data/supabase_shipping_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radii.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../widgets/app_back_button.dart';
import '../widgets/standard_tap_target.dart';
import 'address_management_screen.dart';
import 'order_success_screen.dart';

class PaymentGatewayScreen extends StatefulWidget {
  const PaymentGatewayScreen({
    super.key,
    required this.totalAmount,
    required this.paymentMethod,
    required this.userName,
    required this.userEmail,
    required this.shippingAddress,
    this.recipientPhone = '',
    this.accountScope = 'guest',
    this.subtotalAmount,
    this.shippingFee = 0,
    this.discountAmount = 0,
    this.voucherCode = 'Tanpa Voucher',
    this.orderItems = const [],
    this.orderId,
    this.onPaymentConfirmed,
    this.onAddressChange,
    this.recipientLatitude,
    this.recipientLongitude,
    this.recipientPostalCode = '',
    this.shippingQuoteId,
    this.shippingService = '',
    this.useSupabaseBackend = false,
  });

  final int totalAmount;
  final String paymentMethod;
  final String userName;
  final String userEmail;
  final String shippingAddress;
  final String recipientPhone;
  final String accountScope;
  final int? subtotalAmount;
  final int shippingFee;
  final int discountAmount;
  final String voucherCode;
  final List<Map<String, dynamic>> orderItems;
  final String? orderId;
  final Future<void> Function()? onPaymentConfirmed;
  final Future<Map<String, String>?> Function()? onAddressChange;
  final double? recipientLatitude;
  final double? recipientLongitude;
  final String recipientPostalCode;
  final String? shippingQuoteId;
  final String shippingService;
  final bool useSupabaseBackend;

  @override
  State<PaymentGatewayScreen> createState() => _PaymentGatewayScreenState();
}

class _PaymentGatewayScreenState extends State<PaymentGatewayScreen> {
  int _secondsRemaining = 300;
  Timer? _countdownTimer;
  bool _isVerifying = false;
  bool _isExpired = false;
  bool _isPaymentFailed = false;
  bool _isOrderReady = false;
  bool _isChangingAddress = false;
  String? _paymentError;
  late String _recipientName;
  late String _recipientPhone;
  late String _shippingAddress;
  late double? _recipientLatitude;
  late double? _recipientLongitude;
  late String _recipientPostalCode;
  String? _backendOrderId;
  String? _snapRedirectUrl;
  String? _backendStatus;
  int? _backendTotalAmount;
  late String _transactionId =
      widget.orderId ?? 'TK-${DateTime.now().microsecondsSinceEpoch}';
  late int _subtotalAmount;
  late int _shippingFee;
  late int _discountAmount;
  late int _totalAmount;
  late String _voucherCode;
  String? _shippingQuoteId;
  late String _shippingService;

  bool get isQris =>
      widget.paymentMethod.contains('QRIS') ||
      widget.paymentMethod.contains('GoPay');
  bool get isVirtualAccount => widget.paymentMethod.contains('Transfer');
  bool get isCreditCard =>
      widget.paymentMethod.contains('Kartu') ||
      widget.paymentMethod.contains('Kredit') ||
      widget.paymentMethod.contains('Debit');
  bool get isCod =>
      widget.paymentMethod.contains('COD') ||
      widget.paymentMethod.contains('Tempat');
  bool get _canChangeShippingAddress =>
      _isOrderReady &&
      !_isChangingAddress &&
      !_isVerifying &&
      !_isExpired &&
      !_isPaymentFailed;

  @override
  void initState() {
    super.initState();
    _recipientName = widget.userName;
    _recipientPhone = widget.recipientPhone;
    _shippingAddress = widget.shippingAddress;
    _recipientLatitude = widget.recipientLatitude;
    _recipientLongitude = widget.recipientLongitude;
    _recipientPostalCode = widget.recipientPostalCode;
    _subtotalAmount = widget.subtotalAmount ?? widget.totalAmount;
    _shippingFee = widget.shippingFee;
    _discountAmount = widget.discountAmount;
    _totalAmount = widget.totalAmount;
    _voucherCode = widget.voucherCode;
    _shippingQuoteId = widget.shippingQuoteId;
    _shippingService = widget.shippingService;
    if (!isCod && !widget.useSupabaseBackend) _startCountdown();
    if (widget.orderItems.isEmpty) {
      _isOrderReady = true;
    } else {
      _initializeOrder();
    }
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _secondsRemaining = 300;
    _isExpired = false;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining > 1) {
        setState(() => _secondsRemaining--);
      } else {
        setState(() {
          _secondsRemaining = 0;
          _isExpired = true;
        });
        _countdownTimer?.cancel();
        unawaited(_persistExpiry());
      }
    });
  }

  Future<void> _initializeOrder() async {
    try {
      if (_subtotalAmount + _shippingFee - _discountAmount != _totalAmount) {
        throw ArgumentError(
          'Total pembayaran tidak sesuai dengan subtotal, ongkir, dan diskon.',
        );
      }
      if (widget.useSupabaseBackend) {
        if (!isSupabaseConfigured) {
          throw StateError('Konfigurasi backend Supabase belum tersedia.');
        }
        if (supabaseClient.auth.currentUser == null) {
          throw StateError('Masuk ke akun sebelum membuat pesanan.');
        }
        final existingOrder = await supabaseClient
            .from('orders')
            .select('id, status, total')
            .eq('order_code', _transactionId)
            .maybeSingle();
        if (existingOrder != null) {
          _backendOrderId = existingOrder['id'] as String;
          _backendStatus = existingOrder['status'] as String?;
          _backendTotalAmount = (existingOrder['total'] as num?)?.toInt();
          if (_backendStatus != 'Belum Bayar') {
            throw StateError('Pesanan ini tidak lagi menunggu pembayaran.');
          }
        } else {
          if (_shippingQuoteId == null) {
            throw StateError(
              'Pilih layanan pengiriman sebelum membuat pesanan.',
            );
          }
          final orderId = await supabaseClient.rpc(
            'create_pending_order',
            params: {
              'p_order_code': _transactionId,
              'p_payment_method': widget.paymentMethod,
              'p_voucher_code': _voucherCode,
              'p_shipping_fee': _shippingFee,
              'p_discount_amount': _discountAmount,
              'p_shipping_address': {
                'name': _recipientName,
                'phone': _recipientPhone,
                'address': _shippingAddress,
                'postal_code': _recipientPostalCode,
                'latitude': _recipientLatitude,
                'longitude': _recipientLongitude,
              },
              'p_items': [
                for (final item in widget.orderItems)
                  {
                    'product_id': item['productId'],
                    'quantity': item['quantity'],
                    'selected_size': item['size'] ?? '',
                    'selected_color': item['color'] ?? '',
                  },
              ],
              'p_shipping_quote_id': _shippingQuoteId,
            },
          );
          _backendOrderId = orderId.toString();
          _backendStatus = 'Belum Bayar';
          final createdOrder = await supabaseClient
              .from('orders')
              .select('total')
              .eq('id', _backendOrderId!)
              .single();
          _backendTotalAmount = (createdOrder['total'] as num).toInt();
        }

        if (!isCod) {
          final response = await supabaseClient.functions.invoke(
            'create-snap-transaction',
            body: {'order_code': _transactionId},
          );
          final data = response.data;
          if (data is! Map ||
              data['redirect_url'] is! String ||
              data['snap_token'] is! String) {
            throw const FormatException(
              'Respons pembayaran Midtrans tidak valid.',
            );
          }
          _snapRedirectUrl = data['redirect_url'] as String;
        }
      } else {
        final initialStock = <String, int>{
          for (final item in widget.orderItems)
            if (item['productId'] is String)
              item['productId'] as String: item['initialStock'] is int
                  ? item['initialStock'] as int
                  : OrderStore.defaultInitialStock,
        };
        await OrderStore.loadPersistedOrders(
          initialStock: initialStock,
          accountScope: widget.accountScope,
        );
        if (widget.orderId != null) {
          await OrderStore.retryPayment(_transactionId);
        } else {
          await OrderStore.createPendingOrder(
            orderId: _transactionId,
            subtotalAmount: _subtotalAmount,
            shippingFee: _shippingFee,
            discountAmount: _discountAmount,
            voucherCode: _voucherCode,
            paymentMethod: widget.paymentMethod,
            recipientName: _recipientName,
            recipientPhone: _recipientPhone,
            recipientEmail: widget.userEmail,
            shippingAddress: _shippingAddress,
            items: widget.orderItems,
            recipientLatitude: _recipientLatitude,
            recipientLongitude: _recipientLongitude,
            expiresInSeconds: isCod ? null : 300,
          );
        }
      }
      if (!mounted) return;
      setState(() => _isOrderReady = true);
    } on Exception {
      if (!mounted) return;
      setState(
        () =>
            _paymentError = 'Pesanan belum dapat disiapkan. Silakan coba lagi.',
      );
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() => _paymentError = error.message.toString());
    }
  }

  Future<Map<String, String>?> _openAddressManagement() async {
    if (widget.onAddressChange != null) {
      return widget.onAddressChange!();
    }

    Map<String, String>? selectedAddress;
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (context) => AddressManagementScreen(
          initialPrimaryAddress: _shippingAddress,
          userScope: widget.accountScope,
          onPrimaryAddressChanged: (address) => selectedAddress = address,
        ),
      ),
    );
    return selectedAddress;
  }

  Future<Map<String, dynamic>?> _selectShippingQuote(
    List<Map<String, dynamic>> quotes,
  ) async {
    if (quotes.isEmpty) return null;
    var selectedId = quotes.first['id'].toString();
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final selected = quotes
              .where((quote) => quote['id'].toString() == selectedId)
              .first;
          final quoteFee = (selected['shipping_fee'] as num).toInt();
          return AlertDialog(
            title: const Text('Pilih layanan pengiriman'),
            content: DropdownButtonFormField<String>(
              initialValue: selectedId,
              isExpanded: true,
              items: quotes.map((quote) {
                final fee = (quote['shipping_fee'] as num).toInt();
                return DropdownMenuItem(
                  value: quote['id'].toString(),
                  child: Text(
                    '${quote['courier_name']} ${quote['service_name']} • ${_formatRupiah(fee)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (value) {
                if (value != null) {
                  setDialogState(() => selectedId = value);
                }
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Batal'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogContext, selected),
                child: Text('Pakai ${_formatRupiah(quoteFee)}'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _replaceBackendOrderForAddress({
    required String recipientName,
    required String recipientPhone,
    required String shippingAddress,
    required String postalCode,
    required double? latitude,
    required double? longitude,
  }) async {
    final quotes = await SupabaseShippingStore.loadRates(
      destinationPostalCode: postalCode,
      items: widget.orderItems,
    );
    final quote = await _selectShippingQuote(quotes);
    if (quote == null || !mounted) {
      if (mounted) setState(() => _isChangingAddress = false);
      return;
    }

    var freeShipping = false;
    if (_voucherCode.isNotEmpty && _voucherCode != 'Tanpa Voucher') {
      final voucher = await supabaseClient
          .from('vouchers')
          .select('discount_type')
          .eq('code', _voucherCode.toUpperCase())
          .maybeSingle();
      freeShipping = voucher?['discount_type'] == 'free_shipping';
    }
    if (!mounted) return;
    final actualQuoteFee = (quote['shipping_fee'] as num).toInt();
    final shippingFee = freeShipping ? 0 : actualQuoteFee;
    final total = _subtotalAmount + shippingFee - _discountAmount;
    final shouldReplace = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Gunakan alamat baru?'),
        content: Text(
          'Pesanan lama akan dibatalkan dan dibuat ulang dengan '
          '${quote['courier_name']} ${quote['service_name']}. '
          'Total baru ${_formatRupiah(total)}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Kembali'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ganti alamat dan tarif'),
          ),
        ],
      ),
    );
    if (shouldReplace != true || !mounted) {
      if (mounted) setState(() => _isChangingAddress = false);
      return;
    }

    final previousOrderCode = _transactionId;
    if (isCod) {
      await supabaseClient.rpc(
        'cancel_pending_cod_order',
        params: {'p_order_id': _backendOrderId},
      );
    } else {
      await supabaseClient.functions.invoke(
        'cancel-snap-transaction',
        body: {'order_code': previousOrderCode},
      );
    }

    _transactionId = 'TK-${DateTime.now().microsecondsSinceEpoch}';
    _recipientName = recipientName;
    _recipientPhone = recipientPhone;
    _shippingAddress = shippingAddress;
    _recipientPostalCode = postalCode;
    _recipientLatitude = latitude;
    _recipientLongitude = longitude;
    _shippingQuoteId = quote['id']?.toString();
    _shippingService = '${quote['courier_name']} ${quote['service_name']}'
        .trim();
    _shippingFee = shippingFee;
    _totalAmount = total;
    _backendOrderId = null;
    _backendStatus = null;
    _backendTotalAmount = null;
    _snapRedirectUrl = null;
    _isOrderReady = false;
    _isExpired = false;
    _isPaymentFailed = false;
    if (mounted) {
      setState(() {
        _paymentError = null;
      });
    }
    await _initializeOrder();
    if (!mounted) return;
    if (!_isOrderReady) {
      throw StateError(_paymentError ?? 'Pesanan baru belum dapat disiapkan.');
    }
    setState(() => _isChangingAddress = false);
  }

  Future<void> _changeShippingAddress() async {
    if (!_canChangeShippingAddress) return;
    setState(() {
      _isChangingAddress = true;
      _paymentError = null;
    });

    try {
      final address = await _openAddressManagement();
      if (!mounted) return;
      if (address == null) {
        setState(() => _isChangingAddress = false);
        return;
      }
      final recipientName = address['name']?.trim() ?? '';
      final recipientPhone = address['phone']?.trim() ?? '';
      final shippingAddress = address['address']?.trim() ?? '';
      final recipientLatitude = double.tryParse(address['latitude'] ?? '');
      final recipientLongitude = double.tryParse(address['longitude'] ?? '');
      final recipientPostalCode = address['postalCode']?.trim() ?? '';
      if (recipientName.isEmpty || shippingAddress.isEmpty) {
        throw ArgumentError('Nama penerima dan alamat wajib diisi.');
      }
      if (widget.useSupabaseBackend &&
          !RegExp(r'^\d{5}$').hasMatch(recipientPostalCode)) {
        throw ArgumentError('Alamat harus memiliki kode pos 5 digit.');
      }
      final existingOrder = OrderStore.orderFor(_transactionId);
      if (widget.useSupabaseBackend && _backendOrderId != null) {
        await _replaceBackendOrderForAddress(
          recipientName: recipientName,
          recipientPhone: recipientPhone,
          shippingAddress: shippingAddress,
          postalCode: recipientPostalCode,
          latitude: recipientLatitude,
          longitude: recipientLongitude,
        );
        if (!mounted) return;
        if (widget.onAddressChange == null) return;
        return;
      } else if (existingOrder != null) {
        await OrderStore.updatePendingOrderShippingAddress(
          orderId: _transactionId,
          recipientName: recipientName,
          recipientPhone: recipientPhone,
          shippingAddress: shippingAddress,
          recipientLatitude: recipientLatitude,
          recipientLongitude: recipientLongitude,
        );
      }
      if (!mounted) return;
      setState(() {
        _recipientName = recipientName;
        _recipientPhone = recipientPhone;
        _shippingAddress = shippingAddress;
        _recipientLatitude = recipientLatitude;
        _recipientLongitude = recipientLongitude;
        _recipientPostalCode = recipientPostalCode;
        _isChangingAddress = false;
      });
    } on ArgumentError {
      if (!mounted) return;
      setState(() {
        _isChangingAddress = false;
        _paymentError =
            'Alamat pesanan belum dapat diperbarui. Silakan coba lagi.';
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isChangingAddress = false;
        _paymentError =
            'Alamat pesanan belum dapat diperbarui. Silakan coba lagi.';
      });
    } on StateError {
      if (!mounted) return;
      setState(() {
        _isChangingAddress = false;
        _paymentError =
            'Alamat pesanan belum dapat diperbarui. Silakan coba lagi.';
      });
    }
  }

  Future<void> _persistExpiry() async {
    try {
      if (_isOrderReady && !widget.useSupabaseBackend) {
        await OrderStore.expirePayment(_transactionId);
      }
    } on Exception {
      if (mounted) {
        setState(
          () => _paymentError = 'Sesi pembayaran belum dapat diperbarui.',
        );
      }
    } on StateError {
      if (mounted) {
        setState(
          () => _paymentError = 'Sesi pembayaran belum dapat diperbarui.',
        );
      }
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  String _formatTime(int seconds) {
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$secs';
  }

  static String _formatRupiah(int value) {
    final valStr = value.toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${valStr.replaceAllMapped(reg, (m) => '${m[1]}.')}';
  }

  Future<void> _handleVerifyPayment() async {
    if (_isVerifying || _isExpired || !_isOrderReady) return;
    setState(() {
      _isVerifying = true;
      _paymentError = null;
    });
    if (widget.useSupabaseBackend) {
      try {
        if (isCod) {
          await supabaseClient.rpc(
            'confirm_cod_order',
            params: {'p_order_id': _backendOrderId},
          );
          _backendStatus = 'Dikemas';
        } else {
          final response = await supabaseClient.functions.invoke(
            'sync-midtrans-status',
            body: {'order_code': _transactionId},
          );
          final data = response.data;
          if (data is! Map || data['status'] is! String) {
            throw const FormatException('Status pembayaran tidak valid.');
          }
          _backendStatus = data['status'] as String;
          if (_backendStatus != 'Dikemas') {
            if (!mounted) return;
            setState(() {
              _isVerifying = false;
              _paymentError = _backendStatus == 'Belum Bayar'
                  ? 'Pembayaran belum terkonfirmasi. Selesaikan pembayaran di Midtrans lalu periksa kembali.'
                  : _backendStatus == 'Perlu Penanganan'
                  ? 'Pembayaran terkonfirmasi, tetapi stok pesanan perlu diperiksa oleh toko. Hubungi layanan pelanggan dengan nomor pesanan ini.'
                  : 'Status pembayaran: $_backendStatus.';
            });
            return;
          }
        }
        await widget.onPaymentConfirmed?.call();
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(
            builder: (context) => OrderSuccessScreen(
              totalAmount: _backendTotalAmount ?? widget.totalAmount,
              paymentMethod: widget.paymentMethod,
              userName: _recipientName,
              userEmail: widget.userEmail,
              orderId: _transactionId,
              isBackendOrder: true,
            ),
          ),
        );
      } on Exception {
        if (!mounted) return;
        setState(() {
          _isVerifying = false;
          _paymentError = isCod
              ? 'Stok mungkin berubah. Pesanan COD belum dikonfirmasi; silakan coba lagi atau hubungi toko.'
              : 'Status pesanan belum dapat dikonfirmasi. Silakan coba lagi.';
        });
      } on StateError {
        if (!mounted) return;
        setState(() {
          _isVerifying = false;
          _paymentError =
              'Status pesanan belum dapat dikonfirmasi. Silakan coba lagi.';
        });
      }
      return;
    }
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    if (_isExpired) {
      setState(() => _isVerifying = false);
      return;
    }

    try {
      if (_isPaymentFailed) {
        await OrderStore.retryPayment(_transactionId);
      }
      await OrderStore.completeDemoPayment(_transactionId);
      await widget.onPaymentConfirmed?.call();
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (context) => OrderSuccessScreen(
            totalAmount: _backendTotalAmount ?? widget.totalAmount,
            paymentMethod: widget.paymentMethod,
            userName: _recipientName,
            userEmail: widget.userEmail,
            orderId: _transactionId,
          ),
        ),
      );
    } on InsufficientStockException {
      if (!mounted) return;
      setState(() {
        _isVerifying = false;
        _paymentError = 'Stok produk berubah. Periksa kembali keranjang Anda.';
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isVerifying = false;
        _paymentError = 'Pesanan belum dapat dikonfirmasi. Silakan coba lagi.';
      });
    } on StateError {
      if (!mounted) return;
      setState(() {
        _isVerifying = false;
        _paymentError = 'Pesanan belum dapat dikonfirmasi. Silakan coba lagi.';
      });
    }
  }

  Future<void> _simulatePaymentFailure() async {
    if (!_isOrderReady || _isVerifying || _isExpired || isCod) return;
    try {
      await OrderStore.markPaymentFailed(_transactionId);
      if (!mounted) return;
      setState(() {
        _isPaymentFailed = true;
        _paymentError =
            'Pembayaran belum berhasil. Anda dapat mencoba kembali.';
      });
    } on Exception {
      if (!mounted) return;
      setState(
        () => _paymentError = 'Status pembayaran belum dapat diperbarui.',
      );
    } on StateError {
      if (!mounted) return;
      setState(
        () => _paymentError = 'Status pembayaran belum dapat diperbarui.',
      );
    }
  }

  Future<void> _retryPayment() async {
    if (_isVerifying || !_isOrderReady) return;
    try {
      if (widget.useSupabaseBackend) {
        final response = await supabaseClient.functions.invoke(
          'create-snap-transaction',
          body: {'order_code': _transactionId},
        );
        final data = response.data;
        if (data is! Map || data['redirect_url'] is! String) {
          throw const FormatException(
            'Respons pembayaran Midtrans tidak valid.',
          );
        }
        setState(() {
          _snapRedirectUrl = data['redirect_url'] as String;
          _isPaymentFailed = false;
          _paymentError = null;
        });
        await _openSnapCheckout();
        return;
      }
      await OrderStore.retryPayment(_transactionId);
      if (!mounted) return;
      setState(() {
        _isPaymentFailed = false;
        _paymentError = null;
      });
      if (!isCod) _startCountdown();
    } on InsufficientStockException {
      if (!mounted) return;
      setState(
        () => _paymentError =
            'Stok produk berubah. Periksa kembali keranjang Anda.',
      );
    } on Exception {
      if (!mounted) return;
      setState(
        () => _paymentError =
            'Pembayaran belum dapat disiapkan. Silakan coba lagi.',
      );
    } on StateError {
      if (!mounted) return;
      setState(
        () => _paymentError =
            'Pembayaran belum dapat disiapkan. Silakan coba lagi.',
      );
    }
  }

  Future<void> _openSnapCheckout() async {
    final url = Uri.tryParse(_snapRedirectUrl ?? '');
    if (url == null ||
        url.scheme != 'https' ||
        url.host != 'app.sandbox.midtrans.com') {
      setState(() => _paymentError = 'Tautan pembayaran Midtrans tidak valid.');
      return;
    }
    final opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      setState(
        () => _paymentError =
            'Halaman pembayaran tidak dapat dibuka di perangkat ini.',
      );
    }
  }

  Future<void> _cancelOrder() async {
    if (!_isOrderReady || _isVerifying) return;
    final shouldCancel = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialogAnimation(context),
      builder: (context) => AppMotion.dialogScaleTransition(
        AlertDialog(
          title: const Text('Batalkan pesanan?'),
          content: const Text(
            'Pesanan ini akan dibatalkan. Anda dapat membuat pesanan baru kapan saja.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Kembali'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Batalkan'),
            ),
          ],
        ),
      ),
    );
    if (shouldCancel != true || !mounted) return;
    try {
      if (widget.useSupabaseBackend && _backendOrderId != null) {
        if (isCod) {
          await supabaseClient.rpc(
            'cancel_pending_cod_order',
            params: {'p_order_id': _backendOrderId},
          );
        } else {
          await supabaseClient.functions.invoke(
            'cancel-snap-transaction',
            body: {'order_code': _transactionId},
          );
        }
      } else {
        await OrderStore.cancelOrder(_transactionId);
      }
      if (mounted) Navigator.pop(context);
    } on Exception {
      if (!mounted) return;
      setState(
        () => _paymentError =
            'Pesanan belum dapat dibatalkan. Silakan coba lagi.',
      );
    } on StateError {
      if (!mounted) return;
      setState(
        () => _paymentError =
            'Pesanan belum dapat dibatalkan. Silakan coba lagi.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryActionSurface,
        elevation: 0,
        centerTitle: true,
        toolbarHeight: AppBackButton.toolbarHeight,
        leadingWidth: AppBackButton.leadingWidth,
        title: Text(
          'Konfirmasi Pembayaran',
          style: TextStyle(
            color: AppColors.primaryForeground,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: AppBackButton(
          onPressed: () => Navigator.pop(context),
          color: AppColors.primaryForeground,
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              key: const ValueKey('payment-total-banner'),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              decoration: BoxDecoration(color: AppColors.primaryActionSurface),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(
                              isCod
                                  ? Icons.local_shipping_rounded
                                  : Icons.bolt_rounded,
                              color: AppColors.primaryForeground,
                              size: 20,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                isCod ? 'TOTAL PESANAN • COD' : 'TOTAL PESANAN',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.primaryForeground,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!isCod)
                        Row(
                          children: [
                            Icon(
                              Icons.timer_outlined,
                              size: 14,
                              color: AppColors.primaryForeground,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _formatTime(_secondsRemaining),
                              style: TextStyle(
                                color: AppColors.primaryForeground,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _formatRupiah(_backendTotalAmount ?? widget.totalAmount),
                    style: TextStyle(
                      color: AppColors.primaryForeground,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
            ),

            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Container(
                  key: const ValueKey('payment-confirmation-card'),
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.cardSurface,
                    borderRadius: BorderRadius.circular(AppRadii.card),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.accentSoft,
                          borderRadius: BorderRadius.circular(AppRadii.control),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              color: AppColors.primaryText,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isCod
                                    ? 'MODE SIMULASI: pesanan COD hanya mengubah status dan stok lokal. Tidak ada kurir yang menerima pesanan.'
                                    : 'MODE SIMULASI: konfirmasi di bawah mencatat pembayaran berhasil secara lokal. Tidak ada uang yang diproses.',
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 12,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_isExpired) ...[
                        const SizedBox(height: 12),
                        _buildInlineNotice(
                          'Waktu konfirmasi berakhir. Mulai kembali atau batalkan pesanan ini.',
                          isError: true,
                        ),
                      ],
                      if (_paymentError != null) ...[
                        const SizedBox(height: 12),
                        _buildInlineNotice(_paymentError!, isError: true),
                      ],
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(AppRadii.card),
                        ),
                        child: TextButton(
                          key: const ValueKey('payment-shipping-address'),
                          onPressed: _canChangeShippingAddress
                              ? _changeShippingAddress
                              : null,
                          style: TextButton.styleFrom(
                            alignment: Alignment.centerLeft,
                            foregroundColor: AppColors.textPrimary,
                            minimumSize: Size.zero,
                            padding: const EdgeInsets.all(12),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppRadii.card,
                              ),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.location_on_outlined,
                                color: AppColors.primaryText,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Dikirim kepada $_recipientName',
                                      style: TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (_recipientPhone.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        _recipientPhone,
                                        style: TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 4),
                                    Text(
                                      _shippingAddress,
                                      style: TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 12,
                                        height: 1.4,
                                      ),
                                    ),
                                    if (_shippingService.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        'Kurir: $_shippingService',
                                        style: TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              _isChangingAddress
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        color: AppColors.primary,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.edit_outlined,
                                          color: AppColors.primaryText,
                                          size: 16,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Ubah',
                                          style: TextStyle(
                                            color: AppColors.primaryText,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (widget.useSupabaseBackend) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(AppRadii.card),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            children: [
                              Icon(
                                isCod
                                    ? Icons.local_shipping_rounded
                                    : Icons.lock_outline_rounded,
                                size: 36,
                                color: AppColors.primaryText,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                isCod ? 'Pesanan COD' : 'Pembayaran aman melalui Midtrans Sandbox',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                isCod
                                    ? 'Pesanan akan dikonfirmasi ke sistem toko. Pembayaran dilakukan saat barang diterima.'
                                    : 'Lanjutkan ke halaman Midtrans untuk membayar dengan ${widget.paymentMethod}. Status pesanan hanya berubah setelah dikonfirmasi server.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else if (isQris) ...[
                        Container(
                          width: 220,
                          decoration: BoxDecoration(
                            color: AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(AppRadii.card),
                            border: Border.all(color: AppColors.border),
                          ),
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'QRIS',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primaryText,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.background,
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.badge,
                                      ),
                                    ),
                                    child: Text(
                                      'STANDAR',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Pembayaran QRIS',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              Divider(height: 12, color: AppColors.border),
                              Container(
                                width: 150,
                                height: 150,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.control,
                                  ),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.control,
                                  ),
                                  child: CustomPaint(painter: QrisPainter()),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'QR SIMULASI',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryText,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'QR ini hanya ilustrasi dan tidak dapat dipindai. Gunakan tombol simulasi di bawah untuk menguji alur pesanan.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ] else if (isVirtualAccount) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(AppRadii.card),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    widget.paymentMethod,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  Icon(
                                    Icons.account_balance_rounded,
                                    color: AppColors.primaryText,
                                    size: 20,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Nomor VA DEMO-${_transactionId.substring(0, min(8, _transactionId.length))} (simulasi). Jangan gunakan untuk transfer.',
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Tidak ada rekening bank atau transaksi nyata yang dibuat.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ] else if (isCreditCard) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(AppRadii.card),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Kartu Kredit / Debit',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  Icon(
                                    Icons.credit_card_rounded,
                                    color: AppColors.primaryText,
                                    size: 20,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Kartu DEMO • Tidak ada data kartu yang diminta atau disimpan.',
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Gunakan tombol simulasi untuk menguji status berhasil atau gagal. Tidak ada tagihan yang dibuat.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ] else ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(AppRadii.card),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.local_shipping_rounded,
                                size: 40,
                                color: AppColors.successText,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Pesanan COD (Bayar di Tempat)',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Pesanan dicatat sebagai COD simulasi. Tidak ada kurir yang menerima atau menagih pesanan ini.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 16),
                      Divider(color: AppColors.border),
                      const SizedBox(height: 12),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              'Nomor pesanan: $_transactionId',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'Salin nomor pesanan',
                            constraints: const BoxConstraints.tightFor(
                              width: AppSpacing.iconTapTarget,
                              height: AppSpacing.iconTapTarget,
                            ),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: _transactionId),
                              );
                              AppMotion.showSnackBar(
                                context,
                                const SnackBar(
                                  content: Text('ID Transaksi disalin!'),
                                ),
                              );
                            },
                            icon: Icon(
                              Icons.copy_rounded,
                              size: 14,
                              color: AppColors.primaryText,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.cardSurface,
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: SafeArea(
          bottom: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StandardTapTarget(
                      onTap: _isVerifying || _isExpired
                          ? null
                          : !_isOrderReady
                          ? widget.useSupabaseBackend && _paymentError != null
                                ? _initializeOrder
                                : null
                          : widget.useSupabaseBackend && !isCod
                          ? _openSnapCheckout
                          : _handleVerifyPayment,
                      child: Ink(
                        key: const ValueKey('payment-confirm-cta'),
                        height: AppSpacing.ctaHeight,
                        decoration: BoxDecoration(
                          color: AppColors.primaryActionSurface,
                          borderRadius: BorderRadius.circular(AppRadii.control),
                        ),
                        child: Center(
                          child: _isVerifying
                              ? SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    color: AppColors.primaryForeground,
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : Text(
                                  !_isOrderReady
                                      ? _paymentError == null
                                            ? 'Menyiapkan pesanan...'
                                            : widget.useSupabaseBackend
                                            ? 'Coba siapkan pembayaran lagi'
                                            : 'Pesanan belum siap'
                                      : _isExpired
                                      ? 'Waktu pembayaran habis'
                                      : _isPaymentFailed
                                      ? 'Coba pembayaran lagi'
                                      : isCod
                                      ? widget.useSupabaseBackend
                                            ? 'Konfirmasi pesanan COD'
                                            : 'Konfirmasi pesanan COD (simulasi)'
                                      : widget.useSupabaseBackend
                                      ? 'Buka pembayaran Midtrans'
                                      : 'Simulasikan pembayaran berhasil',
                                  style: AppTypography.authButtonLabel.copyWith(
                                    color: AppColors.primaryForeground,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    if (_isExpired && _isOrderReady)
                      TextButton(
                        onPressed: _retryPayment,
                        child: const Text('Mulai konfirmasi baru'),
                      ),
                    if (widget.useSupabaseBackend && !isCod && _isOrderReady)
                      TextButton(
                        onPressed: _isVerifying ? null : _handleVerifyPayment,
                        child: const Text('Saya sudah membayar · Cek status'),
                      ),
                    if (!widget.useSupabaseBackend &&
                        !isCod &&
                        !_isExpired &&
                        !_isPaymentFailed &&
                        _isOrderReady)
                      TextButton(
                        onPressed: _isVerifying
                            ? null
                            : _simulatePaymentFailure,
                        child: const Text('Simulasikan pembayaran gagal'),
                      ),
                    if (_isOrderReady && !_isVerifying)
                      TextButton(
                        onPressed: _cancelOrder,
                        child: const Text('Batalkan pesanan'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInlineNotice(String message, {required bool isError}) {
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
          color: isError ? AppColors.errorText : AppColors.textPrimary,
          fontSize: 12,
          height: 1.4,
        ),
      ),
    );
  }
}

class QrisPainter extends CustomPainter {
  QrisPainter()
    : _foreground = AppColors.textPrimary,
      _background = AppColors.cardSurface;

  final Color _foreground;
  final Color _background;

  @override
  void paint(Canvas canvas, Size size) {
    final foregroundPaint = Paint()
      ..color = _foreground
      ..style = PaintingStyle.fill;

    final backgroundPaint = Paint()
      ..color = _background
      ..style = PaintingStyle.fill;

    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      backgroundPaint,
    );

    const int count = 29;
    final double cellSize = size.width / count;
    final Random rand = Random(42);

    for (int y = 0; y < count; y++) {
      for (int x = 0; x < count; x++) {
        bool isFinderTopLeft = x < 7 && y < 7;
        bool isFinderTopRight = x >= count - 7 && y < 7;
        bool isFinderBottomLeft = x < 7 && y >= count - 7;
        bool isCenterLogoZone = x >= 11 && x <= 17 && y >= 11 && y <= 17;

        if (!isFinderTopLeft &&
            !isFinderTopRight &&
            !isFinderBottomLeft &&
            !isCenterLogoZone) {
          if (rand.nextDouble() > 0.48) {
            canvas.drawRect(
              Rect.fromLTWH(x * cellSize, y * cellSize, cellSize, cellSize),
              foregroundPaint,
            );
          }
        }
      }
    }

    void drawFinderPattern(double startX, double startY) {
      canvas.drawRect(
        Rect.fromLTWH(startX, startY, cellSize * 7, cellSize * 7),
        foregroundPaint,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          startX + cellSize,
          startY + cellSize,
          cellSize * 5,
          cellSize * 5,
        ),
        backgroundPaint,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          startX + cellSize * 2,
          startY + cellSize * 2,
          cellSize * 3,
          cellSize * 3,
        ),
        foregroundPaint,
      );
    }

    drawFinderPattern(0, 0);
    drawFinderPattern(size.width - cellSize * 7, 0);
    drawFinderPattern(0, size.height - cellSize * 7);

    final double centerX = size.width / 2;
    final double centerY = size.height / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(centerX, centerY),
          width: cellSize * 6,
          height: cellSize * 6,
        ),
        const Radius.circular(4),
      ),
      backgroundPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(centerX, centerY),
          width: cellSize * 5,
          height: cellSize * 5,
        ),
        const Radius.circular(3),
      ),
      foregroundPaint,
    );
  }

  @override
  bool shouldRepaint(covariant QrisPainter oldDelegate) =>
      oldDelegate._foreground != _foreground ||
      oldDelegate._background != _background;
}
