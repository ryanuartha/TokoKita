import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/order_store.dart';
import '../data/review_image_store.dart';
import '../data/supabase_client.dart';
import '../data/supabase_shipping_store.dart';
import '../models/product.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radii.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_bottom_sheet.dart';
import '../widgets/product_image_view.dart';
import '../widgets/standard_tap_target.dart';
import '../widgets/strikethrough_price_text.dart';
import 'payment_gateway_screen.dart';

class ProductDetailScreen extends StatefulWidget {
  const ProductDetailScreen({
    super.key,
    required this.product,
    required this.isFavorite,
    required this.onFavoriteToggle,
    required this.onAddToCart,
    this.onAddVariantToCart,
    this.isGuest = false,
    this.onBuyNowAuthGate,
    this.onAddressRequired,
    required this.userName,
    required this.userEmail,
    required this.shippingAddress,
    this.recipientPhone = '',
    this.recipientLatitude,
    this.recipientLongitude,
    this.recipientPostalCode = '',
    this.accountScope = 'guest',
    this.availableStock = 10,
  });

  final Product product;
  final bool isFavorite;
  final VoidCallback onFavoriteToggle;
  final bool Function(int quantity) onAddToCart;
  final bool Function(int quantity, String size, String color)?
  onAddVariantToCart;
  final bool isGuest;
  final VoidCallback? onBuyNowAuthGate;
  final Future<Map<String, String>?> Function()? onAddressRequired;
  final String userName;
  final String userEmail;
  final String shippingAddress;
  final String recipientPhone;
  final double? recipientLatitude;
  final double? recipientLongitude;
  final String recipientPostalCode;
  final String accountScope;
  final int availableStock;

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  static const double _maxContentWidth = 960;

  int _quantity = 1;
  String _selectedPaymentMethod = 'GoPay / QRIS';
  late bool _isFavorite;
  bool _isAddedToCart = false;
  bool _isLoadingCustomerReviews = true;
  String? _customerReviewsError;
  List<Map<String, dynamic>> _customerReviews = [];
  double? _remoteProductRating;
  int? _remoteProductReviewCount;
  late String _selectedSize;
  late String _selectedColor;
  late String _purchaseName;
  late String _purchasePhone;
  late String _purchaseAddress;
  double? _purchaseLatitude;
  double? _purchaseLongitude;
  late String _purchasePostalCode;

  @override
  void initState() {
    super.initState();
    _isFavorite = widget.isFavorite;
    _purchaseName = widget.userName;
    _purchasePhone = widget.recipientPhone;
    _purchaseAddress = widget.shippingAddress;
    _purchaseLatitude = widget.recipientLatitude;
    _purchaseLongitude = widget.recipientLongitude;
    _purchasePostalCode = widget.recipientPostalCode;
    _selectedSize = widget.product.availableSizes.contains('M')
        ? 'M'
        : widget.product.availableSizes.firstOrNull ?? '';
    _selectedColor = widget.product.availableColors.contains('Hitam')
        ? 'Hitam'
        : widget.product.availableColors.firstOrNull ?? '';
    _quantity = _selectedVariantStock > 0 ? 1 : 0;
    unawaited(_loadCustomerReviews());
  }

  int get _selectedVariantStock => widget.product.variantStocks.isEmpty
      ? widget.availableStock
      : widget.product.variantStockFor(_selectedSize, _selectedColor);

  void _selectVariant({String? size, String? color}) {
    setState(() {
      if (size != null) _selectedSize = size;
      if (color != null) _selectedColor = color;
      final stock = _selectedVariantStock;
      _quantity = stock == 0 ? 0 : _quantity.clamp(1, stock).toInt();
    });
  }

  Future<void> _loadCustomerReviews() async {
    try {
      var localReviews = <Map<String, dynamic>>[];
      if (!isSupabaseConfigured) {
        await OrderStore.loadPersistedOrders(accountScope: widget.accountScope);
        localReviews = OrderStore.reviewsForProduct(widget.product.id);
      }
      var reviews = localReviews;
      if (isSupabaseConfigured) {
        final product = await supabaseClient
            .from('products')
            .select('rating, review_count')
            .eq('id', widget.product.id)
            .maybeSingle();
        final rows = await supabaseClient
            .from('reviews')
            .select('rating, comment, image_paths, created_at')
            .eq('product_id', widget.product.id)
            .order('created_at', ascending: false)
            .limit(30);
        reviews = [
          ...rows.map(
            (row) => <String, dynamic>{
              'rating': (row['rating'] as num).toInt(),
              'comment': row['comment'] as String? ?? '',
              'imagePaths':
                  (row['image_paths'] as List?)?.whereType<String>().toList() ??
                  const <String>[],
              'createdAt': row['created_at']?.toString(),
              'reviewerName': 'Pembeli terverifikasi',
              'isRemote': true,
            },
          ),
        ];
        if (mounted && product != null) {
          _remoteProductRating = (product['rating'] as num?)?.toDouble();
          _remoteProductReviewCount = (product['review_count'] as num?)
              ?.toInt();
        }
      }
      if (!mounted) return;
      setState(() {
        _customerReviews = reviews;
        _isLoadingCustomerReviews = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isLoadingCustomerReviews = false;
        _customerReviewsError = 'Ulasan gagal dimuat. Coba lagi.';
      });
    }
  }

  List<Map<String, dynamic>> get _localCustomerReviews =>
      _customerReviews.where((review) => review['isRemote'] != true).toList();

  int get _displayReviewCount =>
      (_remoteProductReviewCount ?? widget.product.reviewCount) +
      _localCustomerReviews.length;

  double get _displayRating {
    final catalogReviewCount =
        _remoteProductReviewCount ?? widget.product.reviewCount;
    final catalogRating = _remoteProductRating ?? widget.product.rating;
    if (_localCustomerReviews.isEmpty) return catalogRating;
    final existingRatingTotal = catalogRating * catalogReviewCount;
    final customerRatingTotal = _localCustomerReviews.fold<int>(
      0,
      (total, review) => total + (review['rating'] as int? ?? 0),
    );
    return (existingRatingTotal + customerRatingTotal) / _displayReviewCount;
  }

  void _showSnackBar(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    AppMotion.showSnackBar(context, SnackBar(content: Text(message)));
  }

  void _handleFavoriteTap() {
    setState(() {
      _isFavorite = !_isFavorite;
    });
    widget.onFavoriteToggle();
    _showSnackBar(
      _isFavorite ? 'Berhasil ditambahkan ke Favorit' : 'Dihapus dari Favorit',
    );
  }

  Widget _buildPaymentSummaryRow(
    String label,
    String value, {
    bool isTotal = false,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: isTotal ? AppColors.textPrimary : AppColors.textSecondary,
              fontSize: isTotal ? 14 : 12,
              fontWeight: isTotal ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: isTotal
              ? AppTypography.priceTag
              : TextStyle(color: AppColors.textPrimary, fontSize: 12),
        ),
      ],
    );
  }

  void _handleAddToCartTap() {
    if (_selectedVariantStock <= 0) {
      _showSnackBar('Stok produk sedang habis.');
      return;
    }
    if (_quantity > _selectedVariantStock) {
      _showSnackBar('Stok tersisa $_selectedVariantStock unit.');
      return;
    }
    final wasAdded =
        widget.onAddVariantToCart?.call(
          _quantity,
          _selectedSize,
          _selectedColor,
        ) ??
        widget.onAddToCart(_quantity);
    if (!wasAdded) return;
    setState(() => _isAddedToCart = true);
    _showSnackBar(
      '$_quantity x ${widget.product.name} ditambahkan ke keranjang',
    );
    Future.delayed(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _isAddedToCart = false);
    });
  }

  Future<void> _openCheckoutSheet() async {
    if (_selectedVariantStock <= 0) {
      _showSnackBar('Stok produk sedang habis.');
      return;
    }
    if (_quantity > _selectedVariantStock) {
      _showSnackBar('Stok tersisa $_selectedVariantStock unit.');
      return;
    }
    if (widget.isGuest) {
      final wasAdded =
          widget.onAddVariantToCart?.call(
            _quantity,
            _selectedSize,
            _selectedColor,
          ) ??
          widget.onAddToCart(_quantity);
      if (!wasAdded) return;
      _showSnackBar(
        'Produk dan variannya disimpan di keranjang. Masuk untuk melanjutkan checkout.',
      );
      widget.onBuyNowAuthGate?.call();
      return;
    }
    if (_purchaseName.trim().isEmpty ||
        _purchasePhone.trim().isEmpty ||
        _purchaseAddress.trim().isEmpty) {
      final address = await widget.onAddressRequired?.call();
      if (!mounted || address == null) return;
      setState(() {
        _purchaseName = address['name'] ?? '';
        _purchasePhone = address['phone'] ?? '';
        _purchaseAddress = address['address'] ?? '';
        _purchaseLatitude = double.tryParse(address['latitude'] ?? '');
        _purchaseLongitude = double.tryParse(address['longitude'] ?? '');
        _purchasePostalCode = address['postalCode'] ?? '';
      });
      if (_purchaseName.trim().isEmpty ||
          _purchasePhone.trim().isEmpty ||
          _purchaseAddress.trim().isEmpty) {
        return;
      }
    }
    if (isSupabaseConfigured &&
        !RegExp(r'^\d{5}$').hasMatch(_purchasePostalCode)) {
      _showSnackBar('Lengkapi kode pos alamat sebelum menghitung ongkir.');
      return;
    }
    final subtotal = widget.product.price * _quantity;
    List<Map<String, dynamic>> shippingQuotes = const [];
    if (isSupabaseConfigured) {
      try {
        shippingQuotes = await SupabaseShippingStore.loadRates(
          destinationPostalCode: _purchasePostalCode,
          items: [
            {
              'productId': widget.product.id,
              'quantity': _quantity,
              'size': _selectedSize,
              'color': _selectedColor,
            },
          ],
        );
      } on Exception catch (error) {
        if (mounted) _showSnackBar('Ongkir tidak bisa dihitung: $error');
        return;
      }
    }
    if (!mounted) return;
    var selectedShippingQuote = shippingQuotes.firstOrNull;
    final shippingFee =
        (selectedShippingQuote?['shipping_fee'] as num?)?.toInt() ?? 10000;
    const paymentOptions = [
      ('GoPay / QRIS', 'Pembayaran digital'),
      ('Transfer Bank BCA', 'Transfer bank'),
      ('COD (Bayar di Tempat)', 'Bayar tunai ke kurir'),
      ('Kartu Kredit / Debit', 'Pembayaran dengan kartu'),
    ];

    showAppBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final currentShippingFee =
              (selectedShippingQuote?['shipping_fee'] as num?)?.toInt() ??
              shippingFee;
          final currentTotalPrice = subtotal + currentShippingFee;
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.of(sheetContext).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Konfirmasi Pembayaran',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Tutup konfirmasi pembayaran',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(sheetContext),
                        ),
                      ],
                    ),
                    Divider(color: AppColors.border),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(AppRadii.control),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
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
                                  'Alamat: ${widget.userName}',
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.shippingAddress,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (shippingQuotes.isNotEmpty) ...[
                      DropdownButtonFormField<String>(
                        key: const ValueKey('product-shipping-quote-select'),
                        initialValue: selectedShippingQuote?['id']?.toString(),
                        decoration: const InputDecoration(
                          labelText: 'Pilih kurir dan layanan',
                        ),
                        items: shippingQuotes.map((quote) {
                          final fee = (quote['shipping_fee'] as num).toInt();
                          return DropdownMenuItem(
                            value: quote['id'].toString(),
                            child: Text(
                              '${quote['courier_name']} ${quote['service_name']} • ${_formatRupiah(fee)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (quoteId) {
                          final quote = shippingQuotes
                              .where((item) => item['id'].toString() == quoteId)
                              .firstOrNull;
                          if (quote == null) return;
                          setSheetState(() => selectedShippingQuote = quote);
                        },
                      ),
                      const SizedBox(height: 14),
                    ],
                    Text(
                      'Pilih Cara Bayar:',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...paymentOptions.map((option) {
                      final name = option.$1;
                      final description = option.$2;
                      final isSelected = _selectedPaymentMethod == name;

                      void selectPaymentMethod() {
                        setSheetState(() => _selectedPaymentMethod = name);
                      }

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Semantics(
                          button: true,
                          selected: isSelected,
                          label: '$name, $description',
                          onTap: selectPaymentMethod,
                          excludeSemantics: true,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(
                                AppRadii.card,
                              ),
                              onTap: selectPaymentMethod,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 56,
                                ),
                                child: Ink(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? AppColors.accentSoft
                                        : AppColors.cardSurface,
                                    borderRadius: BorderRadius.circular(
                                      AppRadii.card,
                                    ),
                                    border: Border.all(
                                      color: isSelected
                                          ? AppColors.borderFocused
                                          : AppColors.border,
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: AppColors.textPrimary,
                                                fontSize: 12,
                                                fontWeight: isSelected
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                              ),
                                            ),
                                            Text(
                                              description,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: AppColors.textSecondary,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Icon(
                                        isSelected
                                            ? Icons.check_circle_rounded
                                            : Icons
                                                  .radio_button_unchecked_rounded,
                                        color: isSelected
                                            ? AppColors.primary
                                            : AppColors.textSecondary,
                                        size: 18,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                    Column(
                      children: [
                        _buildPaymentSummaryRow(
                          'Subtotal produk',
                          _formatRupiah(subtotal),
                        ),
                        const SizedBox(height: 8),
                        _buildPaymentSummaryRow(
                          'Perkiraan ongkir',
                          _formatRupiah(currentShippingFee),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Divider(height: 1, color: AppColors.border),
                        ),
                        _buildPaymentSummaryRow(
                          'Total Tagihan',
                          _formatRupiah(currentTotalPrice),
                          isTotal: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: AppSpacing.ctaHeight,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (context) => PaymentGatewayScreen(
                                totalAmount: currentTotalPrice,
                                subtotalAmount: subtotal,
                                shippingFee: currentShippingFee,
                                shippingQuoteId: selectedShippingQuote?['id']
                                    ?.toString(),
                                shippingService:
                                    '${selectedShippingQuote?['courier_name'] ?? 'Kurir Demo'} ${selectedShippingQuote?['service_name'] ?? ''}'
                                        .trim(),
                                voucherCode: 'Tanpa Voucher',
                                paymentMethod: _selectedPaymentMethod,
                                userName: _purchaseName,
                                userEmail: widget.userEmail,
                                recipientPhone: _purchasePhone,
                                recipientLatitude: _purchaseLatitude,
                                recipientLongitude: _purchaseLongitude,
                                recipientPostalCode: _purchasePostalCode,
                                shippingAddress: _purchaseAddress,
                                accountScope: widget.accountScope,
                                useSupabaseBackend: isSupabaseConfigured,
                                onAddressChange: widget.onAddressRequired,
                                orderItems: [
                                  {
                                    'productId': widget.product.id,
                                    'initialStock': widget.product.initialStock,
                                    'name': widget.product.name,
                                    'price': widget.product.price,
                                    'quantity': _quantity,
                                    'image': widget.product.imageAsset,
                                    'size': _selectedSize,
                                    'color': _selectedColor,
                                  },
                                ],
                              ),
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryActionSurface,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadii.control,
                            ),
                          ),
                        ),
                        child: const Text(
                          'Lanjutkan Pembayaran',
                          style: AppTypography.authButtonLabel,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildVariantSection({
    required String title,
    required String selected,
    required List<String> options,
    required ValueChanged<String> onSelected,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 6,
          spacing: 8,
          children: [
            Text(
              title,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'Dipilih: $selected',
              style: TextStyle(
                color: AppColors.primaryText,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: options.map((option) {
            return _buildVariantChip(
              label: option,
              isSelected: selected == option,
              onTap: () => onSelected(option),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildVariantChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.control),
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppMotion.duration(context, AppMotion.colorTransition),
            curve: AppMotion.stateChangeCurve,
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: isSelected ? AppColors.accentSoft : AppColors.cardSurface,
              borderRadius: BorderRadius.circular(AppRadii.control),
              border: Border.all(
                color: isSelected ? AppColors.borderFocused : AppColors.border,
                width: 1,
              ),
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                style: TextStyle(
                  color: isSelected ? AppColors.primary : AppColors.textPrimary,
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final hasDiscount =
        product.originalPrice != null && product.originalPrice! > product.price;

    return Scaffold(
      backgroundColor: AppColors.background,
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        backgroundColor: AppColors.appBarSurface,
        elevation: 0,
        centerTitle: true,
        toolbarHeight: AppBackButton.toolbarHeight,
        leadingWidth: AppBackButton.leadingWidth,
        title: const Text(
          'Rincian Produk',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        leading: AppBackButton(
          onPressed: () => Navigator.pop(context),
          color: AppColors.appBarForeground,
        ),
        actions: [
          IconButton(
            tooltip: 'Bagikan produk',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            padding: const EdgeInsets.all(8),
            icon: Icon(Icons.share_outlined, color: AppColors.appBarForeground),
            onPressed: () {
              showAppBottomSheet(
                context: context,
                backgroundColor: AppColors.cardSurface,
                builder: (ctx) => Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Bagikan Produk',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildShareOption(
                            Icons.chat_bubble_rounded,
                            'WhatsApp',
                            AppColors.successText,
                            ctx,
                          ),
                          _buildShareOption(
                            Icons.copy_rounded,
                            'Salin Detail',
                            AppColors.primary,
                            ctx,
                          ),
                          _buildShareOption(
                            Icons.share_rounded,
                            'Lainnya',
                            AppColors.textSecondary,
                            ctx,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: _isFavorite ? 'Hapus dari Favorit' : 'Simpan ke Favorit',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            padding: const EdgeInsets.all(8),
            icon: AnimatedSwitcher(
              duration: AppMotion.duration(
                context,
                AppMotion.favoriteInteraction,
              ),
              switchInCurve: AppMotion.stateChangeCurve,
              switchOutCurve: AppMotion.stateChangeCurve,
              transitionBuilder: AppMotion.favoriteTransition,
              child: Icon(
                _isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                key: ValueKey<bool>(_isFavorite),
                color: _isFavorite
                    ? AppColors.accent
                    : AppColors.appBarForeground,
              ),
            ),
            onPressed: _handleFavoriteTap,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxContentWidth),
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 90),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  children: [
                    Container(
                      width: double.infinity,
                      color: AppColors.cardSurface,
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: HeroMode(
                          enabled: false,
                          child: Hero(
                            tag: 'product-image-${product.id}',
                            child: ProductImageView(
                              imageAsset: product.imageAsset,
                              semanticLabel: '${product.name}, foto produk',
                              category: product.category,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 12,
                      right: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.imageScrim.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                        ),
                        child: Text(
                          '1 / 1',
                          semanticsLabel: 'Foto 1 dari 1',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                Container(
                  key: const ValueKey('product-price-panel'),
                  color: AppColors.cardSurface,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Text(
                            product.formattedPrice,
                            style: TextStyle(
                              color: AppColors.priceText,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (hasDiscount &&
                              product.formattedOriginalPrice != null) ...[
                            StrikethroughPriceText(
                              text: product.formattedOriginalPrice!,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                              lineColor: AppColors.textSecondary,
                            ),
                            if (product.discountPercentage != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.discountYellow,
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.badge,
                                  ),
                                ),
                                child: Text(
                                  'Hemat ${product.discountPercentage}%',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.inputSurface,
                              borderRadius: BorderRadius.circular(
                                AppRadii.badge,
                              ),
                            ),
                            child: Text(
                              'Stok varian: $_selectedVariantStock unit',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(product.name, style: AppTypography.cardTitle),
                      const SizedBox(height: 12),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          if (_displayReviewCount > 0) ...[
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Transform.translate(
                                  offset: const Offset(0, -0.1),
                                  child: Icon(
                                    Icons.star_rounded,
                                    color: AppColors.ratingStar,
                                    size: 16,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _displayRating.toStringAsFixed(1),
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              '($_displayReviewCount ulasan)',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ] else
                            Text(
                              'Belum ada ulasan',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          Text(
                            '•',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                          Text(
                            product.soldCount > 0
                                ? '${product.soldCount}+ terjual'
                                : 'Belum terjual',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  key: const ValueKey('product-seller-panel'),
                  color: AppColors.cardSurface,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Container(
                        key: const ValueKey('product-seller-logo-circle'),
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.accentSoft,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.borderFocused,
                            width: 1,
                          ),
                        ),
                        child: Image.asset(
                          'assets/images/logo.png',
                          width: 28,
                          height: 28,
                          fit: BoxFit.contain,
                          color: AppColors.primary,
                          colorBlendMode: BlendMode.srcIn,
                          semanticLabel: 'Logo TokoKita',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TokoKita',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Produk milik dan dijual langsung oleh TokoKita',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  key: const ValueKey('product-fulfillment-panel'),
                  color: AppColors.cardSurface,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppColors.stockAvailableBg,
                              borderRadius: BorderRadius.circular(
                                AppRadii.control,
                              ),
                            ),
                            child: Icon(
                              Icons.local_shipping_outlined,
                              color: AppColors.successText,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Informasi Pengiriman',
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Perkiraan ongkir Rp10.000. Pilihan kurir dan biaya sebenarnya belum tersedia dalam mode demo.',
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppColors.stockAvailableBg,
                              borderRadius: BorderRadius.circular(
                                AppRadii.control,
                              ),
                            ),
                            child: Icon(
                              Icons.shield_outlined,
                              color: AppColors.primaryText,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Perlindungan Produk',
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Ajukan retur maksimal 7 hari setelah pesanan diterima. Pengajuan dari aplikasi belum diteruskan ke tim toko.',
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                if (product.availableSizes.isNotEmpty ||
                    product.availableColors.isNotEmpty)
                  Container(
                    color: AppColors.cardSurface,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (product.availableSizes.isNotEmpty)
                          _buildVariantSection(
                            title: 'Pilih Ukuran',
                            selected: _selectedSize,
                            options: product.availableSizes,
                            onSelected: (size) => _selectVariant(size: size),
                          ),
                        if (product.availableSizes.isNotEmpty &&
                            product.availableColors.isNotEmpty)
                          const SizedBox(height: 18),
                        if (product.availableColors.isNotEmpty)
                          _buildVariantSection(
                            title: 'Pilih Warna',
                            selected: _selectedColor,
                            options: product.availableColors,
                            onSelected: (color) => _selectVariant(color: color),
                          ),
                      ],
                    ),
                  ),
                if (product.availableSizes.isNotEmpty ||
                    product.availableColors.isNotEmpty)
                  const SizedBox(height: 8),
                Container(
                  key: const ValueKey('product-quantity-panel'),
                  color: AppColors.cardSurface,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Jumlah Pembelian',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        key: const ValueKey('product-quantity-stepper'),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned(
                              top: 6,
                              bottom: 6,
                              left: 0,
                              right: 0,
                              child: DecoratedBox(
                                key: const ValueKey(
                                  'product-quantity-stepper-surface',
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.inputSurface,
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.pill,
                                  ),
                                ),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Kurangi jumlah',
                                  constraints: const BoxConstraints.tightFor(
                                    width: 48,
                                    height: 48,
                                  ),
                                  style: IconButton.styleFrom(
                                    foregroundColor: AppColors.textSecondary,
                                    disabledForegroundColor:
                                        AppColors.textMuted,
                                    padding: EdgeInsets.zero,
                                  ),
                                  onPressed: _quantity > 1
                                      ? () => setState(() => _quantity--)
                                      : null,
                                  icon: const Icon(
                                    Icons.remove_rounded,
                                    size: 16,
                                  ),
                                ),
                                SizedBox(
                                  width: 24,
                                  child: AnimatedSwitcher(
                                    duration: AppMotion.duration(
                                      context,
                                      AppMotion.iconInteraction,
                                    ),
                                    switchInCurve: AppMotion.stateChangeCurve,
                                    switchOutCurve: AppMotion.stateChangeCurve,
                                    transitionBuilder: AppMotion.iconTransition,
                                    child: Text(
                                      '$_quantity',
                                      key: ValueKey(_quantity),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Tambah jumlah',
                                  constraints: const BoxConstraints.tightFor(
                                    width: 48,
                                    height: 48,
                                  ),
                                  style: IconButton.styleFrom(
                                    foregroundColor: AppColors.primaryText,
                                    padding: EdgeInsets.zero,
                                  ),
                                  onPressed: _quantity < _selectedVariantStock
                                      ? () => setState(() => _quantity++)
                                      : null,
                                  icon: const Icon(Icons.add_rounded, size: 16),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  key: const ValueKey('product-description-panel'),
                  color: AppColors.cardSurface,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Deskripsi Produk',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        product.detailDescription,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          height: 1.6,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Divider(
                    height: 1,
                    thickness: 1,
                    color: AppColors.border,
                  ),
                ),
                Container(
                  color: AppColors.cardSurface,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ulasan pembeli',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_isLoadingCustomerReviews)
                        Text(
                          'Memuat ulasan...',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        )
                      else if (_customerReviewsError != null)
                        Text(
                          _customerReviewsError!,
                          style: TextStyle(
                            color: AppColors.warningText,
                            fontSize: 12,
                          ),
                        )
                      else if (_customerReviews.isEmpty)
                        Text(
                          'Belum ada ulasan untuk produk ini.',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        )
                      else
                        ..._customerReviews.map(_buildCustomerReview),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: Container(
        key: const ValueKey('product-detail-action-bar'),
        decoration: BoxDecoration(
          color: AppColors.cardSurface,
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: SafeArea(
          bottom: true,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxContentWidth),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: 'Tambah ${widget.product.name} ke keranjang',
                        onTap: _selectedVariantStock > 0
                            ? _handleAddToCartTap
                            : null,
                        excludeSemantics: true,
                        child: StandardTapTarget(
                          onTap: _handleAddToCartTap,
                          child: Ink(
                            height: AppSpacing.ctaHeight,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: AppColors.cardSurface,
                              borderRadius: BorderRadius.circular(
                                AppRadii.control,
                              ),
                              border: Border.all(
                                color: _isAddedToCart
                                    ? AppColors.stockAvailableText
                                    : AppColors.borderFocused,
                                width: 1,
                              ),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    _isAddedToCart
                                        ? Icons.check_circle_rounded
                                        : Icons.add_shopping_cart_rounded,
                                    size: 18,
                                    color: _isAddedToCart
                                        ? AppColors.stockAvailableText
                                        : AppColors.primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    _isAddedToCart
                                        ? 'Ditambahkan'
                                        : '+ Keranjang',
                                    style: TextStyle(
                                      color: _isAddedToCart
                                          ? AppColors.stockAvailableText
                                          : AppColors.primary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: 'Beli ${widget.product.name} sekarang',
                        onTap: _selectedVariantStock > 0
                            ? _openCheckoutSheet
                            : null,
                        excludeSemantics: true,
                        child: StandardTapTarget(
                          onTap: _selectedVariantStock > 0
                              ? _openCheckoutSheet
                              : null,
                          child: Ink(
                            height: AppSpacing.ctaHeight,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: AppColors.primaryActionSurface,
                              borderRadius: BorderRadius.circular(
                                AppRadii.control,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                _selectedVariantStock > 0
                                    ? 'Beli Sekarang'
                                    : 'Stok Habis',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.authButtonLabel.copyWith(
                                  color: AppColors.primaryForeground,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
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

  Widget _buildShareOption(
    IconData icon,
    String label,
    Color color,
    BuildContext ctx,
  ) {
    return Semantics(
      button: true,
      label: 'Bagikan produk: $label',
      onTap: () => _handleShareOption(label, ctx),
      excludeSemantics: true,
      child: StandardTapTarget(
        onTap: () => _handleShareOption(label, ctx),
        borderRadius: BorderRadius.circular(AppRadii.control),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Ink(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleShareOption(
    String label,
    BuildContext sheetContext,
  ) async {
    final product = widget.product;
    final productUrl = isSupabaseConfigured
        ? '$supabaseUrl/functions/v1/product-share?id=${Uri.encodeComponent(product.id)}'
        : '';
    final message = [
      product.name,
      product.formattedPrice,
      product.category,
      product.detailDescription,
      if (productUrl.isNotEmpty)
        'Lihat produk: $productUrl'
      else
        'Produk ini dibagikan dari TokoKita dalam mode demo.',
    ].join('\n');

    Navigator.pop(sheetContext);
    try {
      if (label == 'Salin Detail') {
        await Clipboard.setData(ClipboardData(text: message));
        if (mounted) _showSnackBar('Rincian produk disalin.');
        return;
      }

      if (label == 'WhatsApp') {
        final launched = await launchUrl(
          Uri.https('wa.me', '/', {'text': message}),
          mode: LaunchMode.externalApplication,
        );
        if (!mounted) return;
        if (launched) {
          _showSnackBar('WhatsApp dibuka dengan rincian produk.');
        } else {
          await Clipboard.setData(ClipboardData(text: message));
          _showSnackBar(
            'WhatsApp tidak tersedia, jadi rincian produk sudah disalin.',
          );
        }
        return;
      }

      await SharePlus.instance.share(
        ShareParams(
          title: '${product.name} • TokoKita',
          subject: 'Produk TokoKita: ${product.name}',
          text: message,
        ),
      );
    } on PlatformException catch (error) {
      if (mounted) {
        _showSnackBar(error.message ?? 'Produk tidak bisa dibagikan.');
      }
    } on Exception {
      if (mounted) _showSnackBar('Produk tidak bisa dibagikan.');
    }
  }

  Widget _buildCustomerReview(Map<String, dynamic> review) {
    final rating = review['rating'] as int? ?? 0;
    final comment = review['comment'] as String? ?? '';
    final imagePaths =
        (review['imagePaths'] as List?)?.whereType<String>().toList() ??
        const <String>[];
    final createdAt = DateTime.tryParse(review['createdAt']?.toString() ?? '');
    final dateLabel = createdAt == null
        ? ''
        : '${createdAt.day}/${createdAt.month}/${createdAt.year}';

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  review['reviewerName'] as String? ?? 'Pembeli TokoKita',
                  style: AppTypography.authFieldLabel.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (dateLabel.isNotEmpty)
                Text(
                  dateLabel,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              ...List.generate(
                5,
                (index) => Icon(
                  index < rating
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  color: AppColors.ratingStar,
                  size: 15,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'Pembelian terverifikasi',
                style: TextStyle(
                  color: AppColors.successText,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (comment.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              comment,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
          if (imagePaths.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: imagePaths.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, index) => ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadii.control),
                  child: Image.network(
                    ReviewImageStore.publicUrl(imagePaths[index]),
                    width: 92,
                    height: 92,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      width: 92,
                      height: 92,
                      color: AppColors.inputSurface,
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
          Divider(height: 20, color: AppColors.border),
        ],
      ),
    );
  }

  static String _formatRupiah(int value) {
    final valStr = value.toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${valStr.replaceAllMapped(reg, (m) => '${m[1]}.')}';
  }
}
