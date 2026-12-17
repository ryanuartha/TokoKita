import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/order_store.dart';
import '../data/push_notification_service.dart';
import '../data/firebase_client.dart';
import '../data/firebase_profile_avatar_store.dart';
import '../data/firebase_promotion_store.dart';
import '../data/firebase_recently_viewed_store.dart';
import '../data/firebase_shipping_store.dart';
import '../data/local_session_store.dart';
import '../data/product_data.dart' as catalog_seed;
import '../data/local_visual_search.dart';
import '../models/cart_line.dart';
import '../models/product.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radii.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/app_theme_controller.dart';
import '../widgets/app_bottom_sheet.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/product_image_view.dart';
import '../widgets/product_card_grid.dart';
import '../widgets/product_rating_summary.dart';
import '../widgets/standard_tap_target.dart';
import '../widgets/strikethrough_price_text.dart';
import '../widgets/theme_stable_input.dart';
import 'account_settings_screen.dart';
import 'address_management_screen.dart';
import 'chat_admin_screen.dart';
import 'help_center_screen.dart';
import 'notification_screen.dart';
import 'firebase_notification_screen.dart';
import 'order_history_screen.dart';
import 'payment_gateway_screen.dart';
import 'payment_methods_screen.dart';
import 'product_detail_screen.dart';
import 'welcome_screen.dart';

enum _HomeProductSort {
  recommended,
  bestSelling,
  highestRated,
  priceLowToHigh,
  priceHighToLow,
}

class _ProfileScrollBehavior extends MaterialScrollBehavior {
  const _ProfileScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

class ProductDashboard extends StatefulWidget {
  const ProductDashboard({
    super.key,
    required this.userName,
    this.userEmail = 'ravel@tokokita.id',
    this.isGuest = false,
    this.initialProductId,
  });

  final String userName;
  final String userEmail;
  final bool isGuest;
  final String? initialProductId;

  @override
  State<ProductDashboard> createState() => _ProductDashboardState();
}

class _ProductDashboardState extends State<ProductDashboard>
    with WidgetsBindingObserver {
  static const double _homePageInset = 16;
  static const double _homeSectionGap = 12;
  static const double _homeItemGap = 6;
  static const double _homeGridGap = 12;
  static const double _homeMaxProductCardExtent = 240;
  static const double _homeMaxContentWidth = 960;
  static const double _homeMaxPromoBannerWidth = 800;
  static const double _homeCtaHeight = 48;
  static const double _promoBannerAspectRatio = 1119 / 488;
  static const Duration _promoAutoAdvanceInterval = Duration(seconds: 5);
  static const int _maxRecentProductCount = 8;
  static const int _demoShippingFee = 10000;
  static const String _favoriteProductIdsPrefsKey = 'favorite_product_ids';
  static const String _recentProductIdsPrefsKey = 'recent_product_ids';

  final PageController _promoPageController = PageController();
  final ValueNotifier<int> _currentPromoIndexNotifier = ValueNotifier<int>(0);
  final ScrollController _homeScrollController = ScrollController();
  final GlobalKey<RefreshIndicatorState> _homeRefreshIndicatorKey =
      GlobalKey<RefreshIndicatorState>();
  int get _currentPromoIndex => _currentPromoIndexNotifier.value;
  Timer? _countdownTimer;
  Timer? _promoTimer;
  int _flashSaleSeconds = 6128;
  bool _isAppInForeground = true;

  String _searchQuery = '';
  String? _photoSearchPath;
  List<String>? _photoSearchProductIds;
  bool _isSearchingByPhoto = false;
  int _currentNavIndex = 0;
  _HomeProductSort _homeProductSort = _HomeProductSort.recommended;
  final _searchController = TextEditingController();

  final Set<String> _favoriteProductIds = {};
  final Set<String> _pendingUnfavoriteIds = {};
  final List<String> _recentProductIds = [];
  final Set<String> _pendingRemoveCartIds = {};
  final Set<String> _cartAddedAnimIds = {};
  final Map<CartLine, int> _cartItemQuantities = {};
  final Set<CartLine> _cartItemChecked = {};
  final Set<CartLine> _cartEditSelected = {};
  bool _isEditingCart = false;
  bool _isCartCheckoutDetailsExpanded = false;
  bool _hasUnreadNotifications = false;
  Map<String, int> _backendOrderStatusCounts = {};
  bool _isCatalogLoading = false;
  String? _catalogLoadError;
  List<Map<String, dynamic>>? _remotePromotions;
  List<Map<String, dynamic>>? _remoteVouchers;
  String? _commerceContentError;
  String _selectedPaymentMethod = 'GoPay / QRIS';
  String _selectedVoucherCode = 'Tanpa Voucher';
  Map<String, String>? _selectedAddress;

  String _selectedCategory = 'Semua';
  String? _selectedProductBadge;
  int? _homeMinimumPrice;
  int? _homeMaximumPrice;
  double _homeMinimumRating = 0;
  bool _homeOnlyInStock = false;

  late String _profileName;
  late String _profileEmail;
  String? _profileImageUrl;
  String? _remoteProfileAvatarPath;
  late List<Product> _catalogProducts;
  final math.Random _homeRandom = math.Random();
  List<String>? _homeRecommendedProductIds;
  late Future<void> _localProductStateLoad;
  final List<RealtimeChannel> _realtimeChannels = [];
  Timer? _backendRefreshTimer;

  String get _accountScope =>
      widget.isGuest ? 'guest' : widget.userEmail.trim().toLowerCase();
  bool get _hasAuthenticatedBackend =>
      !widget.isGuest &&
      isFirebaseConfigured &&
      firebaseClient.auth.currentUser != null;
  String get _favoriteProductIdsStorageKey =>
      '${_favoriteProductIdsPrefsKey}_${Uri.encodeComponent(_accountScope)}';
  String get _recentProductIdsStorageKey =>
      '${_recentProductIdsPrefsKey}_${Uri.encodeComponent(_accountScope)}';
  String get _cartStorageKey => widget.isGuest
      ? 'guest_cart'
      : 'cart_v1_${Uri.encodeComponent(_accountScope)}';
  String get _paymentMethodStorageKey =>
      LocalSessionStore.paymentMethodKey(_accountScope);
  String get _notificationLastSeenKey =>
      'notifications_last_seen_${Uri.encodeComponent(_accountScope)}';
  String get _selectedShippingAddress => _selectedAddress?['address'] ?? '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _profileName = widget.userName;
    _profileEmail = widget.userEmail;
    _catalogProducts = isFirebaseConfigured
        ? <Product>[]
        : List<Product>.from(catalog_seed.products);
    if (!isFirebaseConfigured) {
      _randomizeHomeRecommendedProducts();
    }
    _loadProfileFromPrefs();
    _loadGuestCartFromPrefs();
    _localProductStateLoad = _loadLocalProductState();
    _subscribeToBackendUpdates();
    unawaited(_loadRemotePromotions());
    unawaited(
      _loadRemoteCatalog().then((loaded) async {
        await _loadLocalOrders();
        if (loaded) await _openInitialProduct();
      }),
    );
    _startCountdownTimer();
    _startPromoTimer();
  }

  Future<void> _openInitialProduct() async {
    final productId = widget.initialProductId;
    if (productId == null || productId.isEmpty) return;
    await _localProductStateLoad;
    if (!mounted) return;
    final product = _catalogProducts.where((item) => item.id == productId);
    if (product.isEmpty) return;
    await _openProductDetail(product.first);
  }

  void _subscribeToBackendUpdates() {
    if (!isFirebaseConfigured) return;
    final catalogChannel = firebaseClient
        .channel('catalog-products')
        .onFirestoreChanges(
          event: FirestoreChangeEvent.all,
          schema: 'public',
          table: 'products',
          callback: (_) => _scheduleBackendRefresh(catalog: true),
        )
        .subscribe();
    final promotionChannel = firebaseClient
        .channel('catalog-promotions')
        .onFirestoreChanges(
          event: FirestoreChangeEvent.all,
          schema: 'public',
          table: 'promotions',
          callback: (_) => _scheduleBackendRefresh(promotions: true),
        )
        .onFirestoreChanges(
          event: FirestoreChangeEvent.all,
          schema: 'public',
          table: 'vouchers',
          callback: (_) => _scheduleBackendRefresh(promotions: true),
        )
        .subscribe();
    _realtimeChannels
      ..add(catalogChannel)
      ..add(promotionChannel);
    if (_hasAuthenticatedBackend) {
      final userId = firebaseClient.auth.currentUser!.id;
      final commerceChannel = firebaseClient
          .channel('commerce-state:$userId')
          .onFirestoreChanges(
            event: FirestoreChangeEvent.all,
            schema: 'public',
            table: 'cart_items',
            filter: FirestoreChangeFilter(
              type: FirestoreChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (_) => unawaited(_syncRemoteCart()),
          )
          .onFirestoreChanges(
            event: FirestoreChangeEvent.all,
            schema: 'public',
            table: 'favorites',
            filter: FirestoreChangeFilter(
              type: FirestoreChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (_) => unawaited(_syncRemoteFavorites()),
          )
          .subscribe();
      _realtimeChannels.add(commerceChannel);
      final orderChannel = firebaseClient
          .channel('order-summary:$userId')
          .onFirestoreChanges(
            event: FirestoreChangeEvent.all,
            schema: 'public',
            table: 'orders',
            filter: FirestoreChangeFilter(
              type: FirestoreChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (_) {
              unawaited(_loadBackendOrderCounts());
              unawaited(_refreshNotificationStatus());
            },
          )
          .subscribe();
      final notificationChannel = firebaseClient
          .channel('notification-summary:$userId')
          .onFirestoreChanges(
            event: FirestoreChangeEvent.all,
            schema: 'public',
            table: 'notifications',
            filter: FirestoreChangeFilter(
              type: FirestoreChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (_) => unawaited(_refreshNotificationStatus()),
          )
          .subscribe();
      _realtimeChannels
        ..add(orderChannel)
        ..add(notificationChannel);
    }
  }

  void _scheduleBackendRefresh({
    bool catalog = false,
    bool promotions = false,
  }) {
    _backendRefreshTimer?.cancel();
    _backendRefreshTimer = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      if (catalog) unawaited(_loadRemoteCatalog());
      if (promotions) unawaited(_loadRemotePromotions());
    });
  }

  Future<void> _syncRemoteCart() async {
    if (!_hasAuthenticatedBackend) return;
    try {
      final rows = await firebaseClient
          .from('cart_items')
          .select('product_id, quantity, selected_size, selected_color');
      final quantities = <CartLine, int>{
        for (final row in rows)
          CartLine(
            productId: row['product_id'] as String,
            size: row['selected_size'] as String? ?? '',
            color: row['selected_color'] as String? ?? '',
          ): (row['quantity'] as num)
              .toInt(),
      };
      if (!mounted) return;
      setState(() {
        _cartItemQuantities
          ..clear()
          ..addAll(quantities);
        _cartItemChecked
          ..retainAll(quantities.keys)
          ..addAll(quantities.keys);
        _cartEditSelected.retainAll(quantities.keys);
        if (quantities.isEmpty) _isEditingCart = false;
      });
      await _normalizeCartVariantSelections();
    } on Exception catch (error) {
      if (mounted) _showSnackBar('Keranjang belum tersinkron: $error');
    }
  }

  Future<void> _syncRemoteFavorites() async {
    if (!_hasAuthenticatedBackend) return;
    try {
      final rows = await firebaseClient.from('favorites').select('product_id');
      if (!mounted) return;
      setState(() {
        _favoriteProductIds
          ..clear()
          ..addAll(rows.map((row) => row['product_id'] as String));
      });
    } on Exception catch (error) {
      if (mounted) _showSnackBar('Favorit belum tersinkron: $error');
    }
  }

  Future<bool> _loadRemoteCatalog() async {
    if (!isFirebaseConfigured) {
      return true;
    }

    if (mounted) {
      setState(() {
        _isCatalogLoading = true;
        _catalogLoadError = null;
      });
    }
    try {
      var rows = await firebaseClient
          .from('products')
          .select(
            '*, product_variants(id, sku, selected_size, selected_color, stock, is_active)',
          )
          .eq('is_active', true)
          .order('id');
      if (rows.isEmpty && await firebaseClient.rpc('is_app_admin') == true) {
        await firebaseClient.rpc('seed_sample_catalog');
        rows = await firebaseClient
            .from('products')
            .select()
            .eq('is_active', true)
            .order('id');
      }
      if (rows.isEmpty) {
        throw StateError('Katalog Firebase belum memiliki produk aktif.');
      }
      final remoteProducts = rows.map((row) {
        final availableSizes = row['available_sizes'] is List
            ? List<String>.from(row['available_sizes'] as List)
                  .map((size) => size.trim())
                  .where((size) => size.isNotEmpty)
                  .toList()
            : <String>[];
        final availableColors = row['available_colors'] is List
            ? List<String>.from(row['available_colors'] as List)
                  .map((color) => color.trim())
                  .where((color) => color.isNotEmpty)
                  .toList()
            : <String>[];
        final productVariants = (row['product_variants'] as List? ?? const [])
            .whereType<Map>()
            .where((variant) => variant['is_active'] == true)
            .toList();
        if (availableSizes.isEmpty) {
          availableSizes.addAll(
            productVariants
                .map(
                  (variant) =>
                      (variant['selected_size'] as String? ?? '').trim(),
                )
                .where((size) => size.isNotEmpty)
                .toSet(),
          );
        }
        if (availableColors.isEmpty) {
          availableColors.addAll(
            productVariants
                .map(
                  (variant) =>
                      (variant['selected_color'] as String? ?? '').trim(),
                )
                .where((color) => color.isNotEmpty)
                .toSet(),
          );
        }
        if (availableSizes.isEmpty) {
          availableSizes.add(Product.defaultVariantSize);
        }
        if (availableColors.isEmpty) {
          availableColors.add(Product.defaultVariantColor);
        }
        final defaultSize = availableSizes.contains('M')
            ? 'M'
            : availableSizes.first;
        final defaultColor = availableColors.contains('Hitam')
            ? 'Hitam'
            : availableColors.first;
        final variantStocks = <String, int>{};
        for (final variant in productVariants) {
          final variantSize = (variant['selected_size'] as String? ?? '')
              .trim();
          final variantColor = (variant['selected_color'] as String? ?? '')
              .trim();
          variantStocks[Product.variantStockKey(
                variantSize.isEmpty ? defaultSize : variantSize,
                variantColor.isEmpty ? defaultColor : variantColor,
              )] =
              (variant['stock'] as num?)?.toInt() ?? 0;
        }
        return Product(
          id: row['id'] as String,
          name: row['name'] as String,
          category: row['category'] as String,
          imageAsset: _resolveCatalogImagePath(
            row['image_path'] as String? ?? '',
          ),
          description: row['description'] as String? ?? '',
          detailDescription: row['detail_description'] as String? ?? '',
          price: (row['price'] as num).toInt(),
          originalPrice: (row['original_price'] as num?)?.toInt(),
          rating: (row['rating'] as num?)?.toDouble() ?? 0,
          reviewCount: (row['review_count'] as num?)?.toInt() ?? 0,
          soldCount: (row['sold_count'] as num?)?.toInt() ?? 0,
          initialStock: (row['stock'] as num?)?.toInt() ?? 0,
          badge: row['badge'] as String?,
          availableSizes: availableSizes,
          availableColors: availableColors,
          variantStocks: variantStocks,
        );
      }).toList();
      if (!mounted) return false;
      setState(() {
        _catalogProducts = remoteProducts;
        _randomizeHomeRecommendedProducts();
        _catalogLoadError = null;
        _isCatalogLoading = false;
      });
      await _normalizeCartVariantSelections();
      _localProductStateLoad = _loadLocalProductState();
      await _localProductStateLoad;
      return true;
    } on Exception {
      if (!mounted) return false;
      setState(() {
        _catalogLoadError = 'Katalog belum tersinkron dengan server.';
        _isCatalogLoading = false;
      });
      _showSnackBar('Katalog tidak bisa dimuat. Coba muat ulang.');
      return false;
    } on StateError {
      if (!mounted) return false;
      setState(() {
        _catalogLoadError = 'Katalog belum tersinkron dengan server.';
        _isCatalogLoading = false;
      });
      _showSnackBar('Katalog tidak bisa dimuat. Coba muat ulang.');
      return false;
    }
  }

  String _resolveCatalogImagePath(String imagePath) {
    if (imagePath.isEmpty || imagePath.startsWith('assets/')) {
      return imagePath;
    }
    final imageUri = Uri.tryParse(imagePath);
    if (imageUri != null &&
        imageUri.hasAuthority &&
        (imageUri.scheme == 'http' || imageUri.scheme == 'https')) {
      return imagePath;
    }
    return firebaseClient.storage
        .from('product-images')
        .getPublicUrl(imagePath);
  }

  Future<void> _loadRemotePromotions() async {
    if (!isFirebaseConfigured) return;
    try {
      final results = await Future.wait([
        FirebasePromotionStore.loadPromotions(),
        FirebasePromotionStore.loadVouchers(),
      ]);
      final activeVoucherCodes = results[1]
          .map((voucher) => voucher['code'])
          .whereType<String>()
          .toSet();
      final promotions = results[0]
          .where(
            (promotion) =>
                promotion['voucher_code'] == null ||
                activeVoucherCodes.contains(promotion['voucher_code']),
          )
          .toList();
      if (!mounted) return;
      if (promotions.isEmpty ||
          _currentPromoIndexNotifier.value >= promotions.length) {
        _currentPromoIndexNotifier.value = 0;
        if (_promoPageController.hasClients) {
          _promoPageController.jumpToPage(0);
        }
      }
      setState(() {
        _remotePromotions = promotions;
        _remoteVouchers = results[1];
        _commerceContentError = null;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _commerceContentError = error.toString();
      });
      _showSnackBar('Promo dan voucher belum tersinkron ke server.');
    }
  }

  Future<void> _loadLocalOrders() async {
    if (_hasAuthenticatedBackend) {
      await _loadBackendOrderCounts();
      await _refreshNotificationStatus();
      return;
    }
    if (isFirebaseConfigured) {
      if (mounted) setState(() => _backendOrderStatusCounts = {});
      return;
    }

    try {
      await OrderStore.loadPersistedOrders(
        initialStock: {
          for (final product in _catalogProducts)
            product.id: product.initialStock,
        },
        accountScope: _accountScope,
      );
      if (mounted) setState(() {});
      await _refreshNotificationStatus();
    } catch (_) {
      if (mounted) _showSnackBar('Riwayat pesanan tidak bisa dimuat.');
    }
  }

  Future<void> _loadBackendOrderCounts() async {
    if (!_hasAuthenticatedBackend) return;
    try {
      final rows = await firebaseClient.from('orders').select('status');
      final counts = <String, int>{};
      for (final row in rows) {
        final status = row['status']?.toString() ?? '';
        if (status.isNotEmpty) {
          counts.update(status, (count) => count + 1, ifAbsent: () => 1);
        }
      }
      if (mounted) setState(() => _backendOrderStatusCounts = counts);
    } on Exception catch (error) {
      if (mounted) _showSnackBar('Status pesanan belum tersinkron: $error');
    }
  }

  Future<void> _loadProfileFromPrefs() async {
    final currentUser = isFirebaseConfigured && !widget.isGuest
        ? firebaseClient.auth.currentUser
        : null;
    if (isFirebaseConfigured && currentUser == null) {
      if (!mounted) return;
      setState(() {
        _profileName = widget.userName;
        _profileEmail = '';
        _profileImageUrl = null;
        _remoteProfileAvatarPath = null;
        _selectedAddress = null;
        _selectedPaymentMethod = 'GoPay / QRIS';
      });
      return;
    }
    try {
      final prefs = isFirebaseConfigured
          ? null
          : await SharedPreferences.getInstance();
      final email = widget.isGuest
          ? ''
          : currentUser?.email ??
                prefs?.getString('user_email') ??
                widget.userEmail;
      final addressScope = Uri.encodeComponent(_accountScope);
      final rawAddresses = widget.isGuest || isFirebaseConfigured
          ? null
          : prefs?.getString('shipping_addresses_v1_$addressScope');
      final primaryAddress = widget.isGuest || isFirebaseConfigured
          ? null
          : prefs?.getString('primary_shipping_address_$addressScope');
      Map<String, String>? selectedAddress;
      Map<String, dynamic>? remoteProfile;
      String? remoteAvatarPath;
      String? remoteAvatarUrl;
      String? avatarSyncError;
      if (currentUser != null) {
        remoteProfile = await firebaseClient
            .from('profiles')
            .select('full_name, avatar_path')
            .eq('id', currentUser.id)
            .maybeSingle();
        remoteAvatarPath = remoteProfile?['avatar_path']?.toString();
        if (remoteAvatarPath != null && remoteAvatarPath.isNotEmpty) {
          try {
            remoteAvatarUrl = await FirebaseProfileAvatarStore.signedUrl(
              remoteAvatarPath,
            );
          } on Exception {
            avatarSyncError =
                'Foto profil dari akun tidak bisa dimuat. Coba muat ulang.';
          }
        }
        final remoteAddress = await firebaseClient
            .from('addresses')
            .select(
              'id, label, recipient_name, phone, address, postal_code, latitude, longitude, is_primary',
            )
            .eq('user_id', currentUser.id)
            .order('is_primary', ascending: false)
            .order('created_at')
            .limit(1)
            .maybeSingle();
        if (remoteAddress != null) {
          selectedAddress = {
            'id': remoteAddress['id'].toString(),
            'label': remoteAddress['label']?.toString() ?? '',
            'name': remoteAddress['recipient_name']?.toString() ?? '',
            'phone': remoteAddress['phone']?.toString() ?? '',
            'address': remoteAddress['address']?.toString() ?? '',
            'postalCode': remoteAddress['postal_code']?.toString() ?? '',
            'latitude': remoteAddress['latitude']?.toString() ?? '',
            'longitude': remoteAddress['longitude']?.toString() ?? '',
            'isPrimary': remoteAddress['is_primary'] == true ? 'true' : 'false',
          };
        }
      }

      if (!isFirebaseConfigured &&
          selectedAddress == null &&
          rawAddresses != null &&
          rawAddresses.isNotEmpty) {
        final decodedAddresses = jsonDecode(rawAddresses);
        if (decodedAddresses is! List) {
          throw const FormatException('Data alamat tidak valid.');
        }
        final addresses = decodedAddresses
            .whereType<Map>()
            .map((address) {
              return <String, String>{
                for (final key in [
                  'label',
                  'name',
                  'phone',
                  'address',
                  'postalCode',
                  'latitude',
                  'longitude',
                ])
                  key: address[key]?.toString() ?? '',
                'isPrimary': address['isPrimary']?.toString() ?? 'false',
              };
            })
            .where((address) {
              return address['name']!.trim().isNotEmpty &&
                  address['phone']!.trim().isNotEmpty &&
                  address['address']!.trim().isNotEmpty;
            })
            .toList();
        if (addresses.isNotEmpty) {
          for (final address in addresses) {
            if (address['address'] == primaryAddress ||
                address['isPrimary'] == 'true') {
              selectedAddress = address;
              break;
            }
          }
          selectedAddress ??= addresses.first;
        }
      }
      if (!mounted) return;
      setState(() {
        _profileName = widget.isGuest
            ? widget.userName
            : remoteProfile?['full_name']?.toString().trim().isNotEmpty == true
            ? remoteProfile!['full_name'].toString()
            : isFirebaseConfigured
            ? widget.userName
            : prefs?.getString(
                    LocalSessionStore.profileNameKey(_accountScope),
                  ) ??
                  widget.userName;
        _profileEmail = email;
        _profileImageUrl = remoteAvatarUrl;
        _remoteProfileAvatarPath = remoteAvatarPath;
        _selectedAddress = selectedAddress;
        _selectedPaymentMethod = isFirebaseConfigured
            ? 'GoPay / QRIS'
            : prefs?.getString(_paymentMethodStorageKey) ?? 'GoPay / QRIS';
      });
      if (avatarSyncError != null && mounted) {
        _showSnackBar(avatarSyncError);
      }
    } on Exception {
      if (!mounted) return;
      setState(() => _selectedAddress = null);
      _showSnackBar('Profil tidak bisa dimuat. Coba lagi.');
    }
  }

  Future<void> _loadGuestCartFromPrefs() async {
    if (isFirebaseConfigured && !_hasAuthenticatedBackend) {
      if (mounted) {
        setState(() {
          _cartItemQuantities.clear();
          _cartItemChecked.clear();
        });
      }
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_hasAuthenticatedBackend) {
        final user = firebaseClient.auth.currentUser!;
        final rows = await firebaseClient
            .from('cart_items')
            .select('product_id, quantity, selected_size, selected_color');
        final quantities = <CartLine, int>{
          for (final row in rows)
            CartLine(
              productId: row['product_id'] as String,
              size: row['selected_size'] as String? ?? '',
              color: row['selected_color'] as String? ?? '',
            ): (row['quantity'] as num)
                .toInt(),
        };
        final migrationKey = 'remote_cart_migrated_${user.id}';
        final hasMigrated = prefs.getBool(migrationKey) ?? false;
        if (!hasMigrated && quantities.isEmpty) {
          quantities.addAll(
            _decodeCartQuantities(prefs.getString(_cartStorageKey)),
          );
        }

        final guestCart = prefs.getString('guest_cart');
        if (guestCart != null && guestCart.isNotEmpty) {
          for (final entry in _decodeCartQuantities(guestCart).entries) {
            quantities.update(
              entry.key,
              (quantity) => quantity + entry.value,
              ifAbsent: () => entry.value,
            );
          }
        }
        if (quantities.length > 50) {
          throw StateError(
            'Keranjang akun melebihi batas 50 varian. Hapus beberapa produk lalu coba lagi.',
          );
        }
        if (guestCart != null && guestCart.isNotEmpty ||
            !hasMigrated && quantities.isNotEmpty) {
          await _replaceRemoteCart(quantities);
        }
        if (guestCart != null && guestCart.isNotEmpty) {
          final removed = await prefs.remove('guest_cart');
          if (!removed) {
            throw StateError('Keranjang tamu belum dapat dipindahkan ke akun.');
          }
        }
        await prefs.setBool(migrationKey, true);
        if (!mounted) return;
        setState(() {
          _cartItemQuantities
            ..clear()
            ..addAll(quantities);
          _cartItemChecked
            ..clear()
            ..addAll(quantities.keys);
        });
        await _normalizeCartVariantSelections();
        return;
      }

      var rawCart = prefs.getString(_cartStorageKey);
      final guestCart = prefs.getString('guest_cart');
      if (!widget.isGuest && guestCart != null && guestCart.isNotEmpty) {
        final mergedQuantities = <CartLine, int>{
          ..._decodeCartQuantities(rawCart),
        };
        for (final entry in _decodeCartQuantities(guestCart).entries) {
          mergedQuantities.update(
            entry.key,
            (quantity) => quantity + entry.value,
            ifAbsent: () => entry.value,
          );
        }
        if (mergedQuantities.length > 50) {
          throw Exception(
            'Keranjang tamu tidak dapat digabung karena batasnya 50 varian.',
          );
        }
        final mergedCart = jsonEncode(
          mergedQuantities.entries
              .map((entry) => entry.key.toJson(entry.value))
              .toList(),
        );
        final saved = await prefs.setString(_cartStorageKey, mergedCart);
        if (!saved) throw Exception('Keranjang gagal digabung ke akun.');
        final removed = await prefs.remove('guest_cart');
        if (!removed) {
          throw Exception('Keranjang tamu belum dapat dibersihkan.');
        }
        rawCart = mergedCart;
      }
      if (rawCart == null || rawCart.isEmpty) return;

      final loadedQuantities = _decodeCartQuantities(rawCart);
      if (!mounted) return;
      setState(() {
        _cartItemQuantities
          ..clear()
          ..addAll(loadedQuantities);
        _cartItemChecked
          ..clear()
          ..addAll(loadedQuantities.keys);
      });
      await _normalizeCartVariantSelections();
    } on Exception catch (error) {
      if (mounted) {
        _showSnackBar(error.toString().replaceFirst('Exception: ', ''));
      }
    } on StateError catch (error) {
      if (mounted) _showSnackBar(error.message.toString());
    }
  }

  Future<void> _replaceRemoteCart(Map<CartLine, int> quantities) async {
    await firebaseClient.rpc(
      'replace_user_cart',
      params: {
        'p_items': [
          for (final entry in quantities.entries)
            {
              'product_id': entry.key.productId,
              'quantity': entry.value,
              'selected_size': entry.key.size,
              'selected_color': entry.key.color,
            },
        ],
      },
    );
  }

  Map<CartLine, int> _decodeCartQuantities(String? rawCart) {
    if (rawCart == null || rawCart.isEmpty) return {};
    final decoded = jsonDecode(rawCart);
    if (decoded is! List) {
      throw const FormatException('Data keranjang lokal tidak valid.');
    }
    final quantities = <CartLine, int>{};
    for (final item in decoded) {
      if (item is! Map || quantities.length >= 50) continue;
      final line = CartLine.fromJson(item);
      final quantity = int.tryParse(item['qty']?.toString() ?? '');
      if (line != null && quantity != null && quantity > 0) {
        quantities.update(
          line,
          (existing) => existing + quantity,
          ifAbsent: () => quantity,
        );
      }
    }
    return quantities;
  }

  Future<void> _loadLocalProductState() async {
    if (isFirebaseConfigured && !_hasAuthenticatedBackend) {
      if (!mounted) return;
      setState(() {
        _favoriteProductIds.clear();
        _recentProductIds.clear();
      });
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final knownProductIds = _catalogProducts
        .map((product) => product.id)
        .toSet();
    var favoriteIds = (prefs.getStringList(_favoriteProductIdsStorageKey) ?? [])
        .where(knownProductIds.contains)
        .toSet();
    final cachedFavoriteIds = Set<String>.from(favoriteIds);
    if (_hasAuthenticatedBackend) {
      try {
        final rows = await firebaseClient
            .from('favorites')
            .select('product_id');
        favoriteIds = rows
            .map((row) => row['product_id'] as String)
            .where(knownProductIds.contains)
            .toSet();
        final userId = firebaseClient.auth.currentUser!.id;
        final migrationKey = 'remote_favorites_migrated_$userId';
        final hasMigrated = prefs.getBool(migrationKey) ?? false;
        if (!hasMigrated) {
          favoriteIds.addAll(cachedFavoriteIds);
          favoriteIds.addAll(
            (prefs.getStringList('favorite_product_ids_guest') ?? []).where(
              knownProductIds.contains,
            ),
          );
          await firebaseClient.rpc(
            'replace_user_favorites',
            params: {'p_product_ids': favoriteIds.toList()},
          );
          await prefs.remove('favorite_product_ids_guest');
          await prefs.setBool(migrationKey, true);
        }
      } on Exception catch (error) {
        if (mounted) {
          _showSnackBar('Favorit belum tersinkron: $error');
        }
      }
    }
    var recentIds = (prefs.getStringList(_recentProductIdsStorageKey) ?? [])
        .where(knownProductIds.contains)
        .toSet()
        .take(_maxRecentProductCount)
        .toList();
    if (_hasAuthenticatedBackend && !_isCatalogLoading) {
      try {
        final remoteRecentIds =
            (await FirebaseRecentlyViewedStore.loadProductIds())
                .where(knownProductIds.contains)
                .toList();
        final userId = firebaseClient.auth.currentUser!.id;
        final migrationKey = 'remote_recent_products_migrated_$userId';
        final hasMigrated = prefs.getBool(migrationKey) ?? false;
        if (hasMigrated) {
          recentIds = remoteRecentIds;
        } else {
          final guestRecentIds =
              (prefs.getStringList('recent_product_ids_guest') ?? []).where(
                knownProductIds.contains,
              );
          recentIds = {
            ...recentIds,
            ...guestRecentIds,
            ...remoteRecentIds,
          }.take(_maxRecentProductCount).toList();
          await FirebaseRecentlyViewedStore.replaceProductIds(recentIds);
          await prefs.setBool(migrationKey, true);
          await prefs.remove('recent_product_ids_guest');
        }
      } on Exception catch (error) {
        if (mounted) {
          _showSnackBar('Riwayat produk belum tersinkron: $error');
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _favoriteProductIds
        ..clear()
        ..addAll(favoriteIds);
      _recentProductIds
        ..clear()
        ..addAll(recentIds);
    });
  }

  Future<void> _persistFavoriteProductIds() async {
    await _persistFavoriteProductIdsAndReport();
  }

  Future<bool> _persistFavoriteProductIdsAndReport() async {
    final favoriteIds = _favoriteProductIds.toList();
    if (_hasAuthenticatedBackend) {
      try {
        await firebaseClient.rpc(
          'replace_user_favorites',
          params: {'p_product_ids': favoriteIds},
        );
        return true;
      } on Exception catch (error) {
        if (mounted) _showSnackBar('Favorit belum tersinkron ke akun: $error');
        return false;
      }
    }
    if (isFirebaseConfigured) return false;
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setStringList(
      _favoriteProductIdsStorageKey,
      favoriteIds,
    );
    if (!saved && mounted) {
      _showSnackBar('Perubahan favorit belum tersimpan.');
    }
    return saved;
  }

  Future<void> _persistRecentProductIds() async {
    if (_hasAuthenticatedBackend) {
      try {
        await FirebaseRecentlyViewedStore.replaceProductIds(_recentProductIds);
      } on Exception catch (error) {
        if (mounted) _showSnackBar('Riwayat belum tersinkron ke akun: $error');
      }
      return;
    }
    if (isFirebaseConfigured) return;
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setStringList(
      _recentProductIdsStorageKey,
      _recentProductIds,
    );
    if (!saved && mounted) {
      _showSnackBar('Riwayat produk belum tersimpan.');
    }
  }

  Future<void> _saveGuestCartToPrefs() async {
    if (_hasAuthenticatedBackend) {
      try {
        await _replaceRemoteCart(_cartItemQuantities);
      } on Exception catch (error) {
        if (mounted) {
          _showSnackBar('Keranjang belum tersinkron ke akun: $error');
        }
      }
      return;
    }
    if (isFirebaseConfigured) return;
    final prefs = await SharedPreferences.getInstance();
    final cart = _cartItemQuantities.entries
        .where((entry) => entry.value > 0)
        .take(50)
        .map((entry) => entry.key.toJson(entry.value))
        .toList();
    final saved = await prefs.setString(_cartStorageKey, jsonEncode(cart));
    if (!saved && mounted) {
      _showSnackBar('Keranjang belum tersimpan.');
    }
  }

  void _openAuthGate({String? message}) {
    showAppBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                Icons.lock_outline_rounded,
                color: AppColors.primary,
                size: 44,
              ),
              const SizedBox(height: 8),
              Text(
                'Masuk untuk melanjutkan',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                message ?? 'Masuk atau daftar agar keranjang dan pesanan tersimpan bersama akun Anda.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                key: const ValueKey('auth-gate-primary-cta'),
                onPressed: () async {
                  Navigator.pop(ctx);
                  await Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const WelcomeScreen(),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryActionSurface,
                  foregroundColor: AppColors.primaryForeground,
                  overlayColor: AppColors.textPrimary.withValues(alpha: 0.6),
                  elevation: 0,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                ),
                child: Text(
                  'Masuk',
                  style: AppTypography.authButtonLabel.copyWith(
                    color: AppColors.primaryForeground,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  overlayColor: AppColors.textPrimary.withValues(alpha: 0.6),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Nanti saja'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdownTimer?.cancel();
    _promoTimer?.cancel();
    _backendRefreshTimer?.cancel();
    for (final channel in _realtimeChannels) {
      unawaited(firebaseClient.removeChannel(channel));
    }
    _promoPageController.dispose();
    _currentPromoIndexNotifier.dispose();
    _homeScrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppInForeground = state == AppLifecycleState.resumed;
    if (_isAppInForeground) {
      _startCountdownTimer();
      _startPromoTimer();
    } else {
      _countdownTimer?.cancel();
      _promoTimer?.cancel();
    }
  }

  int get _totalCartCount =>
      _cartItemQuantities.values.fold(0, (sum, count) => sum + count);

  int _availableStock(
    String productId, {
    required int initialStock,
    String size = '',
    String color = '',
  }) {
    if (isFirebaseConfigured) {
      final product = _catalogProducts
          .where((item) => item.id == productId)
          .firstOrNull;
      if (product == null || product.variantStocks.isEmpty) return 0;
      return product.variantStockFor(size, color);
    }
    return OrderStore.stockFor(productId, initialStock: initialStock);
  }

  int _orderCountByStatus(String status) => _hasAuthenticatedBackend
      ? _backendOrderStatusCounts[status] ?? 0
      : isFirebaseConfigured
      ? 0
      : OrderStore.getCountByStatus(status);

  double _averageProductRating(Product product) => _hasAuthenticatedBackend
      ? product.rating
      : isFirebaseConfigured
      ? product.rating
      : OrderStore.averageRatingForProduct(
          product.id,
          catalogRating: product.rating,
          catalogReviewCount: product.reviewCount,
        );

  List<Product> get _favoriteProducts {
    return _catalogProducts
        .where((product) => _favoriteProductIds.contains(product.id))
        .toList();
  }

  bool _isProductFavorite(String productId) {
    return _favoriteProductIds.contains(productId) &&
        !_pendingUnfavoriteIds.contains(productId);
  }

  List<MapEntry<CartLine, int>> get _cartProducts {
    final List<MapEntry<CartLine, int>> list = [];
    for (final entry in _cartItemQuantities.entries) {
      final match = _catalogProducts.where((p) => p.id == entry.key.productId);
      if (match.isNotEmpty && entry.value > 0) {
        list.add(MapEntry(entry.key, entry.value));
      }
    }
    return list;
  }

  int get _cartTotalPrice {
    int total = 0;
    for (final item in _cartProducts) {
      if (_cartItemChecked.contains(item.key)) {
        final product = _catalogProducts.firstWhere(
          (product) => product.id == item.key.productId,
        );
        total += product.price * item.value;
      }
    }
    return total;
  }

  CartLine _defaultCartLine(Product product) => CartLine(
    productId: product.id,
    size: product.sizeOptions.contains('M') ? 'M' : product.sizeOptions.first,
    color: product.colorOptions.contains('Hitam')
        ? 'Hitam'
        : product.colorOptions.first,
  );

  String _cartLineWidgetKey(Product product, CartLine line) {
    final hasOnlyDefaultVariant =
        product.sizeOptions.length == 1 &&
        product.sizeOptions.single == Product.defaultVariantSize &&
        product.colorOptions.length == 1 &&
        product.colorOptions.single == Product.defaultVariantColor;
    return hasOnlyDefaultVariant ? product.id : line.displayKey;
  }

  Future<void> _normalizeCartVariantSelections() async {
    if (!mounted || _catalogProducts.isEmpty || _cartItemQuantities.isEmpty) {
      return;
    }

    final normalizedQuantities = <CartLine, int>{};
    final normalizedLines = <CartLine, CartLine>{};
    var changed = false;
    for (final entry in _cartItemQuantities.entries) {
      final product = _catalogProducts
          .where((product) => product.id == entry.key.productId)
          .firstOrNull;
      if (product == null) {
        normalizedLines[entry.key] = entry.key;
        normalizedQuantities.update(
          entry.key,
          (quantity) => quantity + entry.value,
          ifAbsent: () => entry.value,
        );
        continue;
      }

      final defaultLine = _defaultCartLine(product);
      final line = CartLine(
        productId: entry.key.productId,
        size: product.sizeOptions.contains(entry.key.size)
            ? entry.key.size
            : defaultLine.size,
        color: product.colorOptions.contains(entry.key.color)
            ? entry.key.color
            : defaultLine.color,
      );
      normalizedLines[entry.key] = line;
      changed = changed || line != entry.key;
      normalizedQuantities.update(
        line,
        (quantity) => quantity + entry.value,
        ifAbsent: () => entry.value,
      );
    }
    if (!changed || !mounted) return;

    final checkedLines = <CartLine>{
      for (final line in _cartItemChecked) normalizedLines[line] ?? line,
    };
    setState(() {
      _cartItemQuantities
        ..clear()
        ..addAll(normalizedQuantities);
      _cartItemChecked
        ..clear()
        ..addAll(checkedLines);
    });
    await _saveGuestCartToPrefs();
  }

  bool get _hasActiveHomeFilters =>
      _homeMinimumPrice != null ||
      _homeMaximumPrice != null ||
      _homeMinimumRating > 0 ||
      _homeOnlyInStock ||
      _selectedCategory != 'Semua' ||
      _selectedProductBadge != null;

  bool _hasProductVariants(Product product) =>
      product.sizeOptions.isNotEmpty || product.colorOptions.isNotEmpty;

  Future<CartLine?> _showVariantPicker(
    Product product, {
    CartLine? initialLine,
  }) {
    final defaultLine = _defaultCartLine(product);
    var selectedSize =
        initialLine != null && product.sizeOptions.contains(initialLine.size)
        ? initialLine.size
        : defaultLine.size;
    var selectedColor =
        initialLine != null && product.colorOptions.contains(initialLine.color)
        ? initialLine.color
        : defaultLine.color;

    return showAppBottomSheet<CartLine>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pilih varian',
                    style: AppTypography.sectionTitle.copyWith(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    product.name,
                    style: AppTypography.authSecondary.copyWith(
                      color: AppColors.textSecondaryHighContrast,
                    ),
                  ),
                  if (product.sizeOptions.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(
                      'Ukuran',
                      style: AppTypography.cardTitle.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: product.sizeOptions.map((size) {
                        final isSelected = size == selectedSize;
                        return ChoiceChip(
                          key: ValueKey('variant-size-$size'),
                          label: Text(size),
                          selected: isSelected,
                          onSelected: (_) =>
                              setSheetState(() => selectedSize = size),
                          selectedColor: AppColors.selectedCategorySurface,
                          labelStyle: TextStyle(
                            color: isSelected
                                ? AppColors.primaryText
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                          side: BorderSide(color: AppColors.border),
                        );
                      }).toList(),
                    ),
                  ],
                  if (product.colorOptions.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(
                      'Warna',
                      style: AppTypography.cardTitle.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: product.colorOptions.map((color) {
                        final isSelected = color == selectedColor;
                        return ChoiceChip(
                          key: ValueKey('variant-color-$color'),
                          label: Text(color),
                          selected: isSelected,
                          onSelected: (_) =>
                              setSheetState(() => selectedColor = color),
                          selectedColor: AppColors.selectedCategorySurface,
                          labelStyle: TextStyle(
                            color: isSelected
                                ? AppColors.primaryText
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                          side: BorderSide(color: AppColors.border),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: AppSpacing.ctaHeight,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(
                        sheetContext,
                        CartLine(
                          productId: product.id,
                          size: selectedSize,
                          color: selectedColor,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryActionSurface,
                        foregroundColor: AppColors.primaryForeground,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadii.control),
                        ),
                      ),
                      child: const Text('Gunakan varian ini'),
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

  Future<void> _addFavoriteProductToCart(Product product) async {
    final selectedLine = _hasProductVariants(product)
        ? await _showVariantPicker(product)
        : _defaultCartLine(product);
    if (!mounted || selectedLine == null) return;
    if (!_addToCart(product.id, 1, selectedLine.size, selectedLine.color)) {
      return;
    }

    setState(() => _cartAddedAnimIds.add(product.id));
    _showSnackBar('${product.name} berhasil ditambah ke keranjang');
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _cartAddedAnimIds.remove(product.id));
    });
  }

  Future<void> _editCartItemVariant(Product product, CartLine line) async {
    final selectedLine = await _showVariantPicker(product, initialLine: line);
    if (!mounted || selectedLine == null || selectedLine == line) return;

    final quantity = _cartItemQuantities[line] ?? 0;
    if (quantity == 0) return;
    final mergedQuantity = quantity + (_cartItemQuantities[selectedLine] ?? 0);
    final wasSelected = _cartItemChecked.contains(line);
    final wasEditSelected = _cartEditSelected.contains(line);

    setState(() {
      _cartItemQuantities.remove(line);
      _cartItemQuantities[selectedLine] = mergedQuantity;
      _cartItemChecked.remove(line);
      _cartEditSelected.remove(line);
      if (wasSelected) _cartItemChecked.add(selectedLine);
      if (wasEditSelected) _cartEditSelected.add(selectedLine);
    });
    await _saveGuestCartToPrefs();
    if (mounted) _showSnackBar('Varian keranjang berhasil diperbarui.');
  }

  Future<void> _toggleFavorite(String productId) async {
    if (isFirebaseConfigured && !_hasAuthenticatedBackend) {
      _openAuthGate(
        message: 'Masuk untuk menyimpan produk ke favorit akun Anda.',
      );
      return;
    }
    await _localProductStateLoad;
    if (!mounted) return;

    final isFavBefore = _favoriteProductIds.contains(productId);
    if (isFavBefore) {
      setState(() {
        _pendingUnfavoriteIds.add(productId);
      });
      Future.delayed(const Duration(milliseconds: 120), () {
        if (mounted) {
          setState(() {
            _favoriteProductIds.remove(productId);
            _pendingUnfavoriteIds.remove(productId);
          });
          unawaited(_persistFavoriteProductIds());
        }
      });
      _showSnackBar('Dihapus dari Favorit');
    } else {
      setState(() {
        _favoriteProductIds.add(productId);
      });
      unawaited(_persistFavoriteProductIds());
      _showSnackBar('Berhasil ditambahkan ke Favorit');
    }
  }

  bool _addToCart(
    String productId, [
    int quantity = 1,
    String size = '',
    String color = '',
  ]) {
    if (isFirebaseConfigured && !_hasAuthenticatedBackend) {
      _openAuthGate(message: 'Masuk untuk menyimpan keranjang ke akun Anda.');
      return false;
    }
    final product = _catalogProducts.firstWhere((item) => item.id == productId);
    final line = CartLine(productId: productId, size: size, color: color);
    final stock = _availableStock(
      productId,
      initialStock: product.initialStock,
      size: size,
      color: color,
    );
    if (_cartItemQuantities.length >= 50 &&
        !_cartItemQuantities.containsKey(line)) {
      _showSnackBar('Maksimal 50 varian produk unik dalam keranjang.');
      return false;
    }
    final currentLineQuantity = _cartItemQuantities[line] ?? 0;
    if (stock <= currentLineQuantity) {
      _showSnackBar('Stok ${product.name} sudah mencapai batas.');
      return false;
    }
    final acceptedQuantity = quantity > stock - currentLineQuantity
        ? stock - currentLineQuantity
        : quantity;
    setState(() {
      _cartItemQuantities[line] = currentLineQuantity + acceptedQuantity;
      _cartItemChecked.add(line);
    });
    unawaited(_saveGuestCartToPrefs());
    if (acceptedQuantity < quantity) {
      _showSnackBar(
        'Jumlah disesuaikan dengan stok tersisa: ${stock - currentLineQuantity} unit.',
      );
    }
    return true;
  }

  void _updateCartQuantity(CartLine line, int delta) {
    final productId = line.productId;
    final current = _cartItemQuantities[line] ?? 0;
    final newQty = current + delta;
    if (delta > 0) {
      final product = _catalogProducts.firstWhere(
        (item) => item.id == productId,
      );
      final stock = _availableStock(
        productId,
        initialStock: product.initialStock,
        size: line.size,
        color: line.color,
      );
      if (newQty > stock) {
        _showSnackBar('Stok ${product.name} tersisa $stock unit.');
        return;
      }
    }
    if (newQty <= 0) {
      _removeCartItem(line);
      return;
    }
    setState(() {
      _cartItemQuantities[line] = newQty;
    });
    unawaited(_saveGuestCartToPrefs());
  }

  bool _canIncreaseCartLine(CartLine line) {
    final product = _catalogProducts.firstWhere(
      (item) => item.id == line.productId,
    );
    return (_cartItemQuantities[line] ?? 0) <
        _availableStock(
          product.id,
          initialStock: product.initialStock,
          size: line.size,
          color: line.color,
        );
  }

  void _removeCartItem(CartLine line) {
    if (_cartItemQuantities.containsKey(line)) {
      setState(() {
        _pendingRemoveCartIds.add(line.displayKey);
      });
      Future.delayed(const Duration(milliseconds: 120), () {
        if (mounted) {
          setState(() {
            _cartItemQuantities.remove(line);
            _pendingRemoveCartIds.remove(line.displayKey);
            _cartItemChecked.remove(line);
            _cartEditSelected.remove(line);
            if (_cartItemQuantities.isEmpty) _isEditingCart = false;
          });
          unawaited(_saveGuestCartToPrefs());
        }
      });
    }
  }

  void _toggleCartEditing() {
    if (_cartProducts.isEmpty) return;
    setState(() {
      _isEditingCart = !_isEditingCart;
      _cartEditSelected.clear();
      _isCartCheckoutDetailsExpanded = false;
    });
  }

  void _toggleCartEditSelectAll() {
    final lines = _cartProducts.map((entry) => entry.key).toSet();
    setState(() {
      if (_cartEditSelected.containsAll(lines)) {
        _cartEditSelected.clear();
      } else {
        _cartEditSelected
          ..clear()
          ..addAll(lines);
      }
    });
  }

  void _toggleCartCheckoutSelectAll() {
    final lines = _cartProducts.map((entry) => entry.key).toSet();
    setState(() {
      if (_cartItemChecked.containsAll(lines)) {
        _cartItemChecked.clear();
      } else {
        _cartItemChecked
          ..clear()
          ..addAll(lines);
      }
    });
  }

  Future<void> _deleteSelectedCartItems() async {
    final selectedLines = _cartEditSelected
        .where(_cartItemQuantities.containsKey)
        .toList();
    if (selectedLines.isEmpty) return;

    setState(() {
      for (final line in selectedLines) {
        _cartItemQuantities.remove(line);
        _cartItemChecked.remove(line);
        _pendingRemoveCartIds.remove(line.displayKey);
      }
      _cartEditSelected.clear();
      if (_cartItemQuantities.isEmpty) _isEditingCart = false;
    });
    await _saveGuestCartToPrefs();
    if (mounted) {
      _showSnackBar(
        selectedLines.length == 1
            ? 'Produk dihapus dari keranjang.'
            : '${selectedLines.length} produk dihapus dari keranjang.',
      );
    }
  }

  Future<void> _moveSelectedCartItemsToFavorites() async {
    if (isFirebaseConfigured && !_hasAuthenticatedBackend) {
      _openAuthGate(
        message: 'Masuk untuk memindahkan produk ke Favorit akun Anda.',
      );
      return;
    }

    final selectedLines = _cartEditSelected
        .where(_cartItemQuantities.containsKey)
        .toList();
    if (selectedLines.isEmpty) return;

    await _localProductStateLoad;
    if (!mounted) return;

    final previousFavoriteIds = Set<String>.from(_favoriteProductIds);
    final productIds = selectedLines.map((line) => line.productId).toSet();
    setState(() => _favoriteProductIds.addAll(productIds));
    if (!await _persistFavoriteProductIdsAndReport()) {
      if (mounted) {
        setState(() {
          _favoriteProductIds
            ..clear()
            ..addAll(previousFavoriteIds);
        });
      }
      return;
    }
    if (!mounted) return;

    setState(() {
      for (final line in selectedLines) {
        _cartItemQuantities.remove(line);
        _cartItemChecked.remove(line);
        _pendingRemoveCartIds.remove(line.displayKey);
      }
      _cartEditSelected.clear();
      if (_cartItemQuantities.isEmpty) _isEditingCart = false;
    });
    await _saveGuestCartToPrefs();
    if (mounted) {
      _showSnackBar(
        productIds.length == 1
            ? 'Produk dipindahkan ke Favorit.'
            : '${productIds.length} produk dipindahkan ke Favorit.',
      );
    }
  }

  Future<void> _confirmDeleteAllCartItems() async {
    if (_cartItemQuantities.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const ValueKey('cart-delete-all-dialog'),
        title: const Text('Hapus semua produk?'),
        content: const Text('Semua produk akan dihapus dari keranjang.'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              animationDuration: Duration.zero,
              overlayColor: Colors.transparent,
              splashFactory: NoSplash.splashFactory,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.control),
              ),
            ),
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          TextButton(
            key: const ValueKey('cart-delete-all-confirm'),
            style: TextButton.styleFrom(
              animationDuration: Duration.zero,
              overlayColor: Colors.transparent,
              splashFactory: NoSplash.splashFactory,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.control),
              ),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus semua'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _cartItemQuantities.clear();
      _cartItemChecked.clear();
      _cartEditSelected.clear();
      _pendingRemoveCartIds.clear();
      _isEditingCart = false;
    });
    await _saveGuestCartToPrefs();
    if (mounted) _showSnackBar('Semua produk dihapus dari keranjang.');
  }

  Future<void> _openProductDetail(Product product) async {
    await _localProductStateLoad;
    if (!mounted) return;

    if (!isFirebaseConfigured || _hasAuthenticatedBackend) {
      _recentProductIds.remove(product.id);
      _recentProductIds.insert(0, product.id);
      if (_recentProductIds.length > _maxRecentProductCount) {
        _recentProductIds.removeRange(
          _maxRecentProductCount,
          _recentProductIds.length,
        );
      }
      setState(() {});
      unawaited(_persistRecentProductIds());
    }

    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) => ProductDetailScreen(
          product: product,
          isFavorite: _isProductFavorite(product.id),
          onFavoriteToggle: () => _toggleFavorite(product.id),
          onAddToCart: (qty) => _addToCart(
            product.id,
            qty,
            _defaultCartLine(product).size,
            _defaultCartLine(product).color,
          ),
          onAddVariantToCart: (qty, size, color) =>
              _addToCart(product.id, qty, size, color),
          availableStock: _availableStock(
            product.id,
            initialStock: product.initialStock,
            size: _defaultCartLine(product).size,
            color: _defaultCartLine(product).color,
          ),
          isGuest: widget.isGuest,
          onBuyNowAuthGate: () => _openAuthGate(
            message: 'Produk dan variannya sudah disimpan di keranjang. Masuk atau daftar untuk melanjutkan checkout.',
          ),
          onAddressRequired: () => _openAddressManagement(),
          userName: _selectedAddress?['name'] ?? '',
          userEmail: _profileEmail,
          shippingAddress: _selectedShippingAddress,
          recipientPhone: _selectedAddress?['phone'] ?? '',
          recipientLatitude: double.tryParse(
            _selectedAddress?['latitude'] ?? '',
          ),
          recipientLongitude: double.tryParse(
            _selectedAddress?['longitude'] ?? '',
          ),
          recipientPostalCode: _selectedAddress?['postalCode'] ?? '',
          accountScope: _accountScope,
        ),
      ),
    ).then((_) {
      if (!mounted) return;
      setState(() {});
      unawaited(_refreshNotificationStatus());
    });
  }

  Future<Map<String, String>?> _openAddressManagement() async {
    if (isFirebaseConfigured && !_hasAuthenticatedBackend) {
      _openAuthGate(
        message: 'Masuk untuk mengelola alamat pengiriman akun Anda.',
      );
      return null;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (context) => AddressManagementScreen(
          initialPrimaryAddress: _selectedShippingAddress,
          userScope: _accountScope,
          onPrimaryAddressChanged: (address) {
            if (!mounted) return;
            setState(() => _selectedAddress = address);
          },
        ),
      ),
    );
    return _selectedAddress;
  }

  void _showSnackBar(String message) {
    AppMotion.showSnackBar(context, SnackBar(content: Text(message)));
  }

  void _openPhotoSearchOptions() {
    showAppBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Cari dengan foto',
                style: AppTypography.sectionTitle.copyWith(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.camera_alt_outlined,
                  color: AppColors.primaryText,
                ),
                title: Text(
                  'Ambil foto',
                  style: TextStyle(color: AppColors.textPrimary),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _pickPhotoSearchImage(ImageSource.camera);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.photo_library_outlined,
                  color: AppColors.primary,
                ),
                title: Text(
                  'Pilih dari galeri',
                  style: TextStyle(color: AppColors.textPrimary),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _pickPhotoSearchImage(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickPhotoSearchImage(ImageSource source) async {
    try {
      final image = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
      );
      if (image == null || !mounted) return;

      setState(() {
        _photoSearchPath = image.path;
        _photoSearchProductIds = null;
        _isSearchingByPhoto = true;
        _searchQuery = '';
        _searchController.clear();
        _selectedCategory = 'Semua';
        _selectedProductBadge = null;
        _homeProductSort = _HomeProductSort.recommended;
        _homeMinimumPrice = null;
        _homeMaximumPrice = null;
        _homeMinimumRating = 0;
        _homeOnlyInStock = false;
        _currentNavIndex = 0;
      });

      final matches = await LocalVisualSearch.findSimilarProducts(
        imageBytes: await image.readAsBytes(),
        products: _catalogProducts,
      );
      if (!mounted) return;
      setState(() {
        _photoSearchProductIds = matches.map((product) => product.id).toList();
        _isSearchingByPhoto = false;
      });
      _showSnackBar('Ditemukan ${matches.length} produk mirip secara visual.');
    } on PlatformException catch (error) {
      if (!mounted) return;

      setState(() {
        _photoSearchPath = null;
        _photoSearchProductIds = null;
        _isSearchingByPhoto = false;
      });
      final sourceName = source == ImageSource.camera ? 'kamera' : 'galeri';
      AppMotion.showSnackBar(
        context,
        SnackBar(
          content: Text(error.message ?? 'Tidak dapat membuka $sourceName.'),
        ),
      );
    } on Exception {
      if (!mounted) return;
      setState(() {
        _photoSearchPath = null;
        _photoSearchProductIds = null;
        _isSearchingByPhoto = false;
      });
      _showSnackBar('Foto tidak bisa dianalisis. Coba pilih foto lain.');
    }
  }

  void _openProfilePhotoPicker() {
    showAppBottomSheet(
      context: context,
      backgroundColor: AppColors.cardSurface,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            24,
            24,
            MediaQuery.of(ctx).padding.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ubah Foto Profil',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: Icon(
                    Icons.camera_alt_rounded,
                    color: AppColors.primary,
                  ),
                  title: Text(
                    'Ambil Foto dari Kamera',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w500,
                      fontSize: 13,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(_pickAndCropProfileImage(ImageSource.camera));
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.photo_library_rounded,
                    color: AppColors.primary,
                  ),
                  title: Text(
                    'Pilih dari Galeri',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w500,
                      fontSize: 13,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(_pickAndCropProfileImage(ImageSource.gallery));
                  },
                ),
                if (_profileImageUrl != null)
                  ListTile(
                    leading: Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.accent,
                    ),
                    title: Text(
                      'Hapus Foto Profil',
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 13,
                        color: AppColors.accent,
                      ),
                    ),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await _removeProfileImage();
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndCropProfileImage(ImageSource source) async {
    try {
      final currentUser = isFirebaseConfigured
          ? firebaseClient.auth.currentUser
          : null;
      if (currentUser == null) {
        if (isFirebaseConfigured) {
          _openAuthGate(
            message: 'Masuk untuk menyimpan foto profil di akun Anda.',
          );
        } else {
          _showSnackBar(
            'Masuk ke akun Firebase untuk memperbarui foto profil.',
          );
        }
        return;
      }
      final image = await ImagePicker().pickImage(source: source);
      if (image == null || !mounted) return;

      final croppedImage = await ImageCropper().cropImage(
        sourcePath: image.path,
        maxWidth: 512,
        maxHeight: 512,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 85,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Sesuaikan Foto Profil',
            toolbarColor: AppColors.appBarSurface,
            toolbarWidgetColor: AppColors.appBarForeground,
            activeControlsWidgetColor: AppColors.primaryActionSurface,
            cropStyle: CropStyle.circle,
            lockAspectRatio: true,
            initAspectRatio: CropAspectRatioPreset.square,
            aspectRatioPresets: [CropAspectRatioPreset.square],
          ),
          IOSUiSettings(
            title: 'Sesuaikan Foto Profil',
            cropStyle: CropStyle.circle,
            aspectRatioLockEnabled: true,
            resetAspectRatioEnabled: false,
            aspectRatioPickerButtonHidden: true,
            aspectRatioPresets: [CropAspectRatioPreset.square],
          ),
        ],
      );
      if (croppedImage == null || !mounted) return;

      final avatarPath = await FirebaseProfileAvatarStore.upload(
        File(croppedImage.path),
      );
      final avatarUrl = await FirebaseProfileAvatarStore.signedUrl(avatarPath);

      if (!mounted) return;
      setState(() {
        _remoteProfileAvatarPath = avatarPath;
        _profileImageUrl = avatarUrl;
      });
      AppMotion.showSnackBar(
        context,
        const SnackBar(content: Text('Foto profil berhasil diperbarui.')),
      );
    } on MissingPluginException catch (error, stackTrace) {
      debugPrint(
        'The profile photo cropper is not registered: '
        '$error\n$stackTrace',
      );
      if (!mounted) return;
      AppMotion.showSnackBar(
        context,
        const SnackBar(
          content: Text(
            'Fitur potong foto belum aktif. Pasang ulang aplikasi versi terbaru, lalu coba lagi.',
          ),
        ),
      );
    } on PlatformException catch (error) {
      if (!mounted) return;
      AppMotion.showSnackBar(
        context,
        SnackBar(
          content: Text(error.message ?? 'Tidak dapat memproses foto profil.'),
        ),
      );
    } on Exception catch (error, stackTrace) {
      debugPrint('Could not update the profile image: $error\n$stackTrace');
      if (!mounted) return;
      AppMotion.showSnackBar(
        context,
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  Future<void> _removeProfileImage() async {
    try {
      if (!isFirebaseConfigured || firebaseClient.auth.currentUser == null) {
        _openAuthGate(message: 'Masuk untuk mengubah foto profil akun Anda.');
        return;
      }
      await FirebaseProfileAvatarStore.remove(_remoteProfileAvatarPath);
      if (!mounted) return;
      setState(() {
        _profileImageUrl = null;
        _remoteProfileAvatarPath = null;
      });
      _showSnackBar('Foto profil berhasil dihapus.');
    } on Exception {
      if (!mounted) return;
      _showSnackBar('Foto profil tidak bisa dihapus. Coba lagi.');
    }
  }

  Future<void> _refreshNotificationStatus() async {
    try {
      if (_hasAuthenticatedBackend) {
        final unread = await firebaseClient
            .from('notifications')
            .select('id')
            .isFilter('read_at', null)
            .limit(1);
        if (mounted) {
          setState(() => _hasUnreadNotifications = unread.isNotEmpty);
        }
        return;
      }
      if (isFirebaseConfigured) {
        if (mounted) setState(() => _hasUnreadNotifications = false);
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      final lastSeen = DateTime.tryParse(
        prefs.getString(_notificationLastSeenKey) ?? '',
      );
      final hasUnread = OrderStore.orders.any((order) {
        final histories = <List>[
          if (order['statusHistory'] is List) order['statusHistory'] as List,
          if (order['returnRequest'] is Map &&
              (order['returnRequest'] as Map)['history'] is List)
            (order['returnRequest'] as Map)['history'] as List,
        ];
        return histories.any(
          (history) => history.any((event) {
            if (event is! Map) return false;
            final timestamp = DateTime.tryParse(
              event['timestamp']?.toString() ?? '',
            );
            return timestamp != null &&
                (lastSeen == null || timestamp.isAfter(lastSeen));
          }),
        );
      });
      if (mounted) setState(() => _hasUnreadNotifications = hasUnread);
    } on Exception {
      if (mounted) _showSnackBar('Pembaruan pesanan tidak bisa dimuat.');
    }
  }

  Future<void> _openNotificationSheet() async {
    if (_hasAuthenticatedBackend) {
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              FirebaseNotificationScreen(accountScope: _accountScope),
        ),
      );
      if (mounted) unawaited(_refreshNotificationStatus());
      return;
    }
    if (isFirebaseConfigured) {
      _openAuthGate(message: 'Masuk untuk melihat notifikasi akun Anda.');
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = await prefs.setString(
        _notificationLastSeenKey,
        DateTime.now().toIso8601String(),
      );
      if (!saved && mounted) {
        _showSnackBar('Status notifikasi tidak bisa diperbarui.');
      } else if (mounted) {
        setState(() => _hasUnreadNotifications = false);
      }
    } on Exception {
      if (mounted) {
        _showSnackBar('Status notifikasi tidak bisa diperbarui.');
      }
    }
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => NotificationScreen(
          orders: OrderStore.orders
              .map((order) => Map<String, dynamic>.from(order))
              .toList(),
        ),
      ),
    ).then((_) {
      if (!mounted) return;
      unawaited(_refreshNotificationStatus());
    });
  }

  Map<String, dynamic>? _remoteVoucherForCode(String code) {
    for (final voucher in _remoteVouchers ?? const <Map<String, dynamic>>[]) {
      if (voucher['code'] == code) return voucher;
    }
    return null;
  }

  int _discountForVoucher(
    String code, {
    required String paymentMethod,
    required int subtotal,
  }) {
    if (_remoteVouchers != null) {
      final voucher = _remoteVoucherForCode(code);
      if (voucher == null ||
          subtotal < (voucher['minimum_subtotal'] as num).toInt() ||
          (voucher['applicable_payment_method'] != null &&
              voucher['applicable_payment_method'] != paymentMethod)) {
        return 0;
      }
      final value = (voucher['discount_value'] as num).toInt();
      final amount = switch (voucher['discount_type']) {
        'fixed' => value,
        'percent' => subtotal * value ~/ 100,
        _ => 0,
      };
      final maximum = (voucher['maximum_discount'] as num?)?.toInt();
      return amount.clamp(0, math.min(maximum ?? subtotal, subtotal)).toInt();
    }
    return switch (code) {
      'DISKON50' => 15000,
      'BEBASONGKIR' || 'FREEONGKIR50K' => 0,
      'PROMOAKHIRTAHUN' || 'TOKOFLASH70' => 25000,
      'PAYDAYGOPAY' when paymentMethod == 'GoPay / QRIS' => 25000,
      'TECHFAIR0' || 'SUPERBRANDDEAL' => 15000,
      _ => 0,
    };
  }

  int _shippingFeeForVoucher(
    String code, {
    required int subtotal,
    required String paymentMethod,
    int baseShippingFee = _demoShippingFee,
  }) {
    if (_remoteVouchers != null) {
      final voucher = _remoteVoucherForCode(code);
      if (voucher == null ||
          subtotal < (voucher['minimum_subtotal'] as num).toInt() ||
          (voucher['applicable_payment_method'] != null &&
              voucher['applicable_payment_method'] != paymentMethod)) {
        return baseShippingFee;
      }
      return voucher['discount_type'] == 'free_shipping' ? 0 : baseShippingFee;
    }
    return switch (code) {
      'BEBASONGKIR' || 'FREEONGKIR50K' => 0,
      _ => baseShippingFee,
    };
  }

  Widget _buildCheckoutPriceRow(
    String label,
    String amount, {
    bool isTotal = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: isTotal
                ? AppTypography.bodyRegular.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  )
                : AppTypography.authSecondary.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          amount,
          style: isTotal
              ? AppTypography.priceTag
              : AppTypography.authSecondary.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w500,
                ),
        ),
      ],
    );
  }

  Future<void> _openCheckoutModal() async {
    if (_isCatalogLoading || _catalogLoadError != null) {
      _showSnackBar(
        'Sinkronkan katalog dengan server sebelum melanjutkan checkout.',
      );
      return;
    }
    if (isFirebaseConfigured &&
        (_remotePromotions == null || _remoteVouchers == null)) {
      await _loadRemotePromotions();
      if (!mounted) return;
      if (_commerceContentError != null ||
          _remotePromotions == null ||
          _remoteVouchers == null) {
        _showSnackBar('Checkout menunggu promo dan voucher tersinkron.');
        return;
      }
    }
    if (_cartProducts.isEmpty) {
      _showSnackBar('Keranjang Anda masih kosong.');
      return;
    }
    if (_cartItemChecked.isEmpty || _cartTotalPrice == 0) {
      _showSnackBar('Pilih produk yang ingin Anda beli.');
      return;
    }
    final unavailableLine = _cartItemChecked.where((line) {
      final product = _catalogProducts.firstWhere(
        (item) => item.id == line.productId,
      );
      return (_cartItemQuantities[line] ?? 0) >
          _availableStock(
            product.id,
            initialStock: product.initialStock,
            size: line.size,
            color: line.color,
          );
    }).firstOrNull;
    if (unavailableLine != null) {
      final product = _catalogProducts.firstWhere(
        (item) => item.id == unavailableLine.productId,
      );
      final stock = _availableStock(
        product.id,
        initialStock: product.initialStock,
        size: unavailableLine.size,
        color: unavailableLine.color,
      );
      _showSnackBar('Stok SKU ${product.name} tersisa $stock unit.');
      return;
    }
    if (widget.isGuest) {
      _openAuthGate(
        message: 'Masuk atau daftar untuk menyimpan keranjang dan melanjutkan checkout.',
      );
      return;
    }
    if (_selectedAddress == null) {
      _showSnackBar(
        'Tambahkan alamat pengiriman sebelum melanjutkan checkout.',
      );
      _openAddressSheet();
      return;
    }
    if (isFirebaseConfigured &&
        !RegExp(r'^\d{5}$').hasMatch(_selectedAddress?['postalCode'] ?? '')) {
      _showSnackBar('Lengkapi kode pos alamat sebelum menghitung ongkir.');
      _openAddressSheet();
      return;
    }

    final total = _cartTotalPrice;
    final checkedCartLines = List<CartLine>.unmodifiable(_cartItemChecked);
    final orderItems = checkedCartLines.map((line) {
      final product = _catalogProducts.firstWhere(
        (item) => item.id == line.productId,
      );
      return <String, dynamic>{
        'productId': product.id,
        'initialStock': product.initialStock,
        'name': product.name,
        'price': product.price,
        'quantity': _cartItemQuantities[line] ?? 0,
        'image': product.imageAsset,
        'size': line.size,
        'color': line.color,
      };
    }).toList();

    List<Map<String, dynamic>> shippingQuotes = const [];
    if (isFirebaseConfigured) {
      try {
        shippingQuotes = await FirebaseShippingStore.loadRates(
          destinationPostalCode: _selectedAddress?['postalCode'] ?? '',
          items: orderItems,
        );
      } on Exception catch (error) {
        if (mounted) _showSnackBar('Ongkir tidak bisa dihitung: $error');
        return;
      }
    }
    if (!mounted) return;
    var selectedShippingQuote = shippingQuotes.firstOrNull;
    var quotedPostalCode = _selectedAddress?['postalCode'] ?? '';
    String? shippingRateError;

    showAppBottomSheet(
      context: context,
      backgroundColor: AppColors.cardSurface,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final quoteShippingFee =
                (selectedShippingQuote?['shipping_fee'] as num?)?.toInt() ??
                _demoShippingFee;
            final voucherItems = <DropdownMenuItem<String>>[
              const DropdownMenuItem(
                value: 'Tanpa Voucher',
                child: Text(
                  'Tanpa voucher',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ];
            if (_remoteVouchers != null) {
              voucherItems.addAll(
                _remoteVouchers!.map(
                  (voucher) => DropdownMenuItem(
                    value: voucher['code'] as String,
                    child: Text(
                      '${voucher['code']} • ${voucher['description']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
              );
            } else {
              voucherItems.addAll(const [
                DropdownMenuItem(
                  value: 'DISKON50',
                  child: Text(
                    'DISKON50 • Hemat Rp15.000',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                DropdownMenuItem(
                  value: 'BEBASONGKIR',
                  child: Text(
                    'BEBASONGKIR • Gratis ongkir',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                DropdownMenuItem(
                  value: 'PROMOAKHIRTAHUN',
                  child: Text(
                    'PROMOAKHIRTAHUN • Hemat Rp25.000',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ]);
            }
            final availableVoucherCodes = voucherItems
                .map((item) => item.value)
                .whereType<String>()
                .toSet();
            final voucherCodeForCheckout =
                availableVoucherCodes.contains(_selectedVoucherCode)
                ? _selectedVoucherCode
                : 'Tanpa Voucher';
            final discountAmount = _discountForVoucher(
              voucherCodeForCheckout,
              paymentMethod: _selectedPaymentMethod,
              subtotal: total,
            ).clamp(0, total).toInt();
            final shippingFee = _shippingFeeForVoucher(
              voucherCodeForCheckout,
              subtotal: total,
              paymentMethod: _selectedPaymentMethod,
              baseShippingFee: quoteShippingFee,
            );
            final selectedVoucher = _remoteVoucherForCode(
              voucherCodeForCheckout,
            );
            final finalTotal = total + shippingFee - discountAmount;
            final paymentOptions = [
              {'name': 'GoPay / QRIS', 'desc': 'Bayar dengan GoPay atau QRIS'},
              {
                'name': 'Transfer Bank BCA',
                'desc': 'Transfer melalui Bank BCA',
              },
              {
                'name': 'COD (Bayar di Tempat)',
                'desc': 'Bayar saat pesanan diterima',
              },
              {
                'name': 'Kartu Kredit / Debit',
                'desc': 'Bayar dengan kartu kredit atau debit',
              },
            ];

            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 20,
                  bottom:
                      MediaQuery.of(ctx).viewInsets.bottom +
                      MediaQuery.of(ctx).padding.bottom +
                      20,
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
                              'Ringkasan belanja',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Tutup checkout',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                      Divider(color: AppColors.border),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(AppRadii.card),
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
                                    'Alamat pengiriman',
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${_selectedAddress?['name'] ?? ''} • ${_selectedAddress?['phone'] ?? ''}',
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _selectedShippingAddress,
                                    style: TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 13,
                                      height: 1.4,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(48, 48),
                                      padding: EdgeInsets.zero,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          AppRadii.control,
                                        ),
                                      ),
                                      alignment: Alignment.centerLeft,
                                    ),
                                    onPressed: () async {
                                      await Navigator.push<void>(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              AddressManagementScreen(
                                                initialPrimaryAddress:
                                                    _selectedShippingAddress,
                                                userScope: _accountScope,
                                                onPrimaryAddressChanged:
                                                    (address) {
                                                      if (mounted) {
                                                        setState(
                                                          () =>
                                                              _selectedAddress =
                                                                  address,
                                                        );
                                                      }
                                                    },
                                              ),
                                        ),
                                      );
                                      if (isFirebaseConfigured &&
                                          (_selectedAddress?['postalCode'] ??
                                                  '') !=
                                              quotedPostalCode) {
                                        try {
                                          final updatedQuotes =
                                              await FirebaseShippingStore.loadRates(
                                                destinationPostalCode:
                                                    _selectedAddress?['postalCode'] ??
                                                    '',
                                                items: orderItems,
                                              );
                                          shippingQuotes = updatedQuotes;
                                          selectedShippingQuote =
                                              updatedQuotes.firstOrNull;
                                          quotedPostalCode =
                                              _selectedAddress?['postalCode'] ??
                                              '';
                                          shippingRateError = null;
                                        } on Exception catch (error) {
                                          shippingQuotes = const [];
                                          selectedShippingQuote = null;
                                          shippingRateError =
                                              'Ongkir tidak bisa dihitung: $error';
                                        }
                                      }
                                      if (ctx.mounted) {
                                        setSheetState(() {});
                                      }
                                    },
                                    child: const Text('Ubah alamat'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Pilih metode pembayaran',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Column(
                        children: paymentOptions.map((opt) {
                          final name = opt['name'] as String;
                          final desc = opt['desc'] as String;
                          final isSelected = _selectedPaymentMethod == name;

                          void selectPaymentMethod() {
                            setSheetState(() {
                              _selectedPaymentMethod = name;
                            });
                          }

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Semantics(
                              button: true,
                              selected: isSelected,
                              label: '$name, $desc',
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
                                      minHeight: 64,
                                    ),
                                    child: Ink(
                                      key: ValueKey(
                                        'checkout-payment-option-$name',
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? AppColors.accentSoft
                                            : AppColors.background,
                                        borderRadius: BorderRadius.circular(
                                          AppRadii.card,
                                        ),
                                        border: isSelected
                                            ? Border.all(
                                                color: AppColors.borderFocused,
                                                width: 1,
                                              )
                                            : null,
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
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color:
                                                        AppColors.textPrimary,
                                                    fontSize: 14,
                                                    fontWeight: isSelected
                                                        ? FontWeight.w700
                                                        : FontWeight.w500,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  desc,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color:
                                                        AppColors.textSecondary,
                                                    fontSize: 13,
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
                                            size: 20,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      if (shippingQuotes.isNotEmpty) ...[
                        Text(
                          'Pilih kurir dan layanan:',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ThemeStableInput(
                          child: DropdownButtonFormField<String>(
                            key: const ValueKey('cart-shipping-quote-select'),
                            initialValue: selectedShippingQuote?['id']
                                ?.toString(),
                            isExpanded: true,
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: AppColors.inputSurface,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadii.control,
                                ),
                              ),
                            ),
                            items: shippingQuotes.map((quote) {
                              final fee = (quote['shipping_fee'] as num)
                                  .toInt();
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
                                  .where(
                                    (item) => item['id'].toString() == quoteId,
                                  )
                                  .firstOrNull;
                              if (quote != null) {
                                setSheetState(
                                  () => selectedShippingQuote = quote,
                                );
                              }
                            },
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      Text(
                        'Pilih Voucher:',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ThemeStableInput(
                        child: DropdownButtonFormField<String>(
                          initialValue: voucherCodeForCheckout,
                          isExpanded: true,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: AppColors.inputSurface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                AppRadii.control,
                              ),
                            ),
                          ),
                          items: voucherItems,
                          onChanged: (val) {
                            if (val != null) {
                              setSheetState(() {
                                _selectedVoucherCode = val;
                              });
                            }
                          },
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        shippingQuotes.isNotEmpty
                            ? 'Tarif pengiriman ini simulasi dan tidak membuat pesanan ke kurir. Voucher gratis ongkir menghapus biaya yang dibayar.'
                            : isFirebaseConfigured
                            ? 'Tarif pengiriman akan dihitung dari kode pos tujuan.'
                            : 'Ongkir simulasi Rp10.000 per pesanan.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                      if (shippingRateError != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          shippingRateError!,
                          style: TextStyle(
                            color: AppColors.errorText,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      if (selectedVoucher != null &&
                          selectedVoucher['applicable_payment_method'] !=
                              null &&
                          selectedVoucher['applicable_payment_method'] !=
                              _selectedPaymentMethod) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Voucher ini hanya berlaku untuk '
                          '${selectedVoucher['applicable_payment_method']}.',
                          style: TextStyle(
                            color: AppColors.warningText,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      if (selectedVoucher != null &&
                          total <
                              (selectedVoucher['minimum_subtotal'] as num)
                                  .toInt()) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Minimum belanja voucher ini '
                          '${_formatRupiah((selectedVoucher['minimum_subtotal'] as num).toInt())}.',
                          style: TextStyle(
                            color: AppColors.warningText,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      _buildCheckoutPriceRow(
                        'Subtotal produk',
                        _formatRupiah(total),
                      ),
                      if (discountAmount > 0) ...[
                        const SizedBox(height: 8),
                        _buildCheckoutPriceRow(
                          'Potongan voucher',
                          '-${_formatRupiah(discountAmount)}',
                        ),
                      ],
                      const SizedBox(height: 8),
                      _buildCheckoutPriceRow(
                        shippingFee == 0 ? 'Ongkir (gratis)' : 'Ongkir',
                        _formatRupiah(shippingFee),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Divider(height: 1, color: AppColors.border),
                      ),
                      _buildCheckoutPriceRow(
                        'Total pembayaran',
                        _formatRupiah(finalTotal),
                        isTotal: true,
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: AppSpacing.ctaHeight,
                        child: ElevatedButton(
                          onPressed: () {
                            if (isFirebaseConfigured &&
                                selectedShippingQuote == null) {
                              _showSnackBar(
                                shippingRateError ?? 'Pilih layanan pengiriman sebelum melanjutkan.',
                              );
                              return;
                            }
                            if (selectedVoucher != null &&
                                (total <
                                        (selectedVoucher['minimum_subtotal']
                                                as num)
                                            .toInt() ||
                                    (selectedVoucher['applicable_payment_method'] !=
                                            null &&
                                        selectedVoucher['applicable_payment_method'] !=
                                            _selectedPaymentMethod))) {
                              _showSnackBar(
                                'Voucher belum memenuhi syarat checkout.',
                              );
                              return;
                            }
                            if (_selectedAddress == null) {
                              _showSnackBar(
                                'Pilih alamat pengiriman sebelum melanjutkan.',
                              );
                              return;
                            }
                            final selectedPaymentMethod =
                                _selectedPaymentMethod;
                            final voucherCodeToApply = _selectedVoucherCode =
                                voucherCodeForCheckout;
                            Navigator.pop(ctx);
                            Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (context) => PaymentGatewayScreen(
                                  totalAmount: finalTotal,
                                  subtotalAmount: total,
                                  shippingFee: shippingFee,
                                  discountAmount: discountAmount,
                                  voucherCode: voucherCodeToApply,
                                  paymentMethod: selectedPaymentMethod,
                                  userName: _selectedAddress?['name'] ?? '',
                                  recipientPhone:
                                      _selectedAddress?['phone'] ?? '',
                                  recipientLatitude: double.tryParse(
                                    _selectedAddress?['latitude'] ?? '',
                                  ),
                                  recipientLongitude: double.tryParse(
                                    _selectedAddress?['longitude'] ?? '',
                                  ),
                                  recipientPostalCode:
                                      _selectedAddress?['postalCode'] ?? '',
                                  shippingQuoteId: selectedShippingQuote?['id']
                                      ?.toString(),
                                  shippingService:
                                      '${selectedShippingQuote?['courier_name'] ?? 'Kurir Demo'} ${selectedShippingQuote?['service_name'] ?? ''}'
                                          .trim(),
                                  userEmail: _profileEmail,
                                  shippingAddress: _selectedShippingAddress,
                                  accountScope: _accountScope,
                                  orderItems: orderItems,
                                  useFirebaseBackend: isFirebaseConfigured,
                                  onAddressChange: _openAddressManagement,
                                  onPaymentConfirmed: () async {
                                    await _clearPurchasedItems(
                                      checkedCartLines,
                                    );
                                  },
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
                          child: Text(
                            'Lanjutkan pembayaran',
                            style: AppTypography.authButtonLabel.copyWith(
                              color: AppColors.primaryForeground,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openOrderHistorySheet() {
    if (widget.isGuest || isFirebaseConfigured && !_hasAuthenticatedBackend) {
      _openAuthGate(
        message: 'Masuk untuk melihat riwayat dan status pesanan Anda.',
      );
      return;
    }
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (context) => OrderHistoryScreen(
          accountScope: _accountScope,
          onOrderPaid: _handlePaidOrderCartCleanup,
          onAddressChange: _openAddressManagement,
        ),
      ),
    ).then((_) {
      if (!mounted) return;
      setState(() {});
      unawaited(_refreshNotificationStatus());
    });
  }

  Future<void> _handlePaidOrderCartCleanup(Map<String, dynamic> order) async {
    final items = order['items'] as List? ?? const [];
    final purchasedLines = items
        .whereType<Map>()
        .map(CartLine.fromJson)
        .whereType<CartLine>()
        .toList();
    await _clearPurchasedItems(purchasedLines);
  }

  Future<void> _clearPurchasedItems(Iterable<CartLine> purchasedLines) async {
    if (!mounted) return;
    setState(() {
      for (final line in purchasedLines) {
        _cartItemQuantities.remove(line);
        _cartItemChecked.remove(line);
        _cartEditSelected.remove(line);
      }
      if (_cartItemQuantities.isEmpty) _isEditingCart = false;
    });
    await _saveGuestCartToPrefs();
    if (!widget.isGuest && isFirebaseConfigured) {
      await _loadRemoteCatalog();
    }
  }

  void _openAddressSheet() {
    if (widget.isGuest || isFirebaseConfigured && !_hasAuthenticatedBackend) {
      _openAuthGate();
      return;
    }
    unawaited(_openAddressManagement());
  }

  void _openPaymentMethodsSheet() {
    if (widget.isGuest || isFirebaseConfigured && !_hasAuthenticatedBackend) {
      _openAuthGate();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) => PaymentMethodsScreen(
          initialMethod: _selectedPaymentMethod,
          accountScope: _accountScope,
          onMethodSelected: (method) {
            if (!mounted) return;
            setState(() => _selectedPaymentMethod = method);
          },
        ),
      ),
    );
  }

  void _openHelpCenterSheet() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) => HelpCenterScreen(accountScope: _accountScope),
      ),
    );
  }

  void _openChatAdminScreen() {
    if (isFirebaseConfigured && !_hasAuthenticatedBackend) {
      _openAuthGate(message: 'Masuk untuk menghubungi petugas melalui chat.');
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) => ChatAdminScreen(accountScope: _accountScope),
      ),
    );
  }

  void _openAccountSettingsSheet() {
    if (widget.isGuest || isFirebaseConfigured && !_hasAuthenticatedBackend) {
      _openAuthGate();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) => AccountSettingsScreen(
          accountScope: _accountScope,
          initialName: _profileName,
          userEmail: _profileEmail,
        ),
      ),
    ).then((_) => _loadProfileFromPrefs());
  }

  PreferredSizeWidget _buildTopBar() {
    if (_currentNavIndex == 0) {
      final cartCountLabel = _totalCartCount > 99 ? '99+' : '$_totalCartCount';

      return PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: 64,
          backgroundColor: AppColors.appBarSurface,
          elevation: 0,
          titleSpacing: _homePageInset,
          title: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Image.asset(
                'assets/images/logo.png',
                key: const ValueKey('home-brand-logo'),
                width: 33,
                height: 33,
                fit: BoxFit.contain,
                color: AppColors.appBarForeground,
                colorBlendMode: BlendMode.srcIn,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Transform.translate(
                  offset: const Offset(0, 4.2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Transform.translate(
                        offset: const Offset(0, -3),
                        child: Text(
                          'Halo, $_profileName 👋',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.sectionTitle.copyWith(
                            fontSize: 16,
                            height: 1.2,
                            color: AppColors.appBarForeground,
                          ),
                        ),
                      ),
                      Transform.translate(
                        offset: const Offset(0, -2),
                        child: Text(
                          'Temukan kebutuhan Anda di TokoKita.',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.authSupporting.copyWith(
                            fontSize: 13,
                            height: 1.2,
                            color: AppColors.appBarForeground.withValues(
                              alpha: 0.82,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          actions: [
            if (widget.isGuest) _buildThemeToggle(),
            IconButton(
              tooltip: 'Notifikasi',
              onPressed: _openNotificationSheet,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: const EdgeInsets.all(8),
              icon: Stack(
                children: [
                  Icon(
                    Icons.notifications_outlined,
                    color: AppColors.appBarForeground,
                    size: 24,
                  ),
                  Positioned(
                    right: 2,
                    top: 2,
                    child: AnimatedSwitcher(
                      duration: AppMotion.duration(
                        context,
                        AppMotion.iconInteraction,
                      ),
                      switchInCurve: AppMotion.stateChangeCurve,
                      switchOutCurve: AppMotion.stateChangeCurve,
                      transitionBuilder: AppMotion.iconTransition,
                      child: _hasUnreadNotifications
                          ? Container(
                              key: const ValueKey('notification-badge-active'),
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: AppColors.alertBadgeRed,
                                shape: BoxShape.circle,
                              ),
                            )
                          : const SizedBox.shrink(
                              key: ValueKey('notification-badge-empty'),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: _totalCartCount == 0
                  ? 'Buka keranjang'
                  : 'Buka keranjang, $_totalCartCount barang',
              onPressed: () => setState(() => _currentNavIndex = 2),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: const EdgeInsets.all(8),
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    Icons.shopping_cart_outlined,
                    color: AppColors.appBarForeground,
                    size: 24,
                  ),
                  Positioned(
                    right: -9,
                    top: -8,
                    child: AnimatedSwitcher(
                      duration: AppMotion.duration(
                        context,
                        AppMotion.cartFeedback,
                      ),
                      switchInCurve: AppMotion.stateChangeCurve,
                      switchOutCurve: AppMotion.stateChangeCurve,
                      transitionBuilder: AppMotion.iconTransition,
                      child: _totalCartCount > 0
                          ? Container(
                              key: ValueKey('cart-badge-$cartCountLabel'),
                              constraints: const BoxConstraints(
                                minWidth: 22,
                                minHeight: 16,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.alertBadgeRed,
                                borderRadius: BorderRadius.circular(
                                  AppRadii.badge,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: ExcludeSemantics(
                                child: Text(
                                  cartCountLabel,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: AppColors.logoutForeground,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    height: 1,
                                  ),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(
                              key: ValueKey('cart-badge-empty'),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    } else if (_currentNavIndex == 1) {
      return PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: 64,
          backgroundColor: AppColors.appBarSurface,
          elevation: 0,
          titleSpacing: 16,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Produk Favorit Saya',
                style: TextStyle(
                  color: AppColors.appBarForeground,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${_favoriteProducts.length} produk tersimpan',
                style: TextStyle(
                  color: AppColors.appBarForeground.withValues(alpha: 0.82),
                  fontSize: 13,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Buka keranjang',
              onPressed: () => setState(() => _currentNavIndex = 2),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: const EdgeInsets.all(8),
              icon: Icon(
                Icons.shopping_bag_outlined,
                color: AppColors.appBarForeground,
                size: 24,
              ),
            ),
          ],
        ),
      );
    } else if (_currentNavIndex == 2) {
      return PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: 64,
          backgroundColor: AppColors.appBarSurface,
          elevation: 0,
          titleSpacing: 16,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Keranjang Belanja',
                style: TextStyle(
                  color: AppColors.appBarForeground,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$_totalCartCount barang di keranjang',
                style: TextStyle(
                  color: AppColors.appBarForeground.withValues(alpha: 0.82),
                  fontSize: 13,
                ),
              ),
            ],
          ),
          actions: _cartProducts.isEmpty
              ? const []
              : [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: TextButton(
                      key: const ValueKey('cart-edit-toggle'),
                      onPressed: _toggleCartEditing,
                      style: TextButton.styleFrom(
                        animationDuration: Duration.zero,
                        foregroundColor: AppColors.appBarForeground,
                        minimumSize: const Size(56, 48),
                        padding: EdgeInsets.zero,
                        alignment: Alignment.centerRight,
                        overlayColor: Colors.transparent,
                        splashFactory: NoSplash.splashFactory,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadii.control),
                        ),
                      ),
                      child: Text(
                        _isEditingCart ? 'Selesai' : 'Edit',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
        ),
      );
    } else {
      return PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: 64,
          backgroundColor: AppColors.appBarSurface,
          elevation: 0,
          titleSpacing: 16,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Profil Saya',
                style: TextStyle(
                  color: AppColors.appBarForeground,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Kelola akun dan pesanan Anda',
                style: AppTypography.authSecondary.copyWith(
                  color: AppColors.appBarForeground.withValues(alpha: 0.82),
                ),
              ),
            ],
          ),
          actions: [_buildThemeToggle()],
        ),
      );
    }
  }

  Widget _buildThemeToggle() {
    final isDarkMode = AppThemeController.instance.isDarkMode;
    return IconButton(
      tooltip: isDarkMode ? 'Gunakan mode terang' : 'Gunakan mode gelap',
      onPressed: () => _setDarkMode(!isDarkMode),
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      padding: const EdgeInsets.all(8),
      icon: Icon(
        isDarkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        color: AppColors.appBarForeground,
        size: 24,
      ),
    );
  }

  void _startCountdownTimer() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || !_isAppInForeground || _currentNavIndex != 0) return;
      if (_flashSaleSeconds > 0) {
        _flashSaleSeconds--;
      }
    });
  }

  void _startPromoTimer() {
    _promoTimer?.cancel();
    _promoTimer = Timer.periodic(_promoAutoAdvanceInterval, (timer) {
      if (!mounted || !_isAppInForeground || _currentNavIndex != 0) return;
      if (ModalRoute.of(context)?.isCurrent == false) return;
      if (AppMotion.reduceMotion(context)) return;
      if (!_promoPageController.hasClients || _promoList.length < 2) return;

      final nextIndex = (_currentPromoIndex + 1) % _promoList.length;
      _promoPageController.animateToPage(
        nextIndex,
        duration: AppMotion.bannerTransition,
        curve: AppMotion.stateChangeCurve,
      );
    });
  }

  List<String> get _formattedCountdown {
    final h = (_flashSaleSeconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((_flashSaleSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (_flashSaleSeconds % 60).toString().padLeft(2, '0');
    return [h, m, s];
  }

  List<Map<String, dynamic>> get _promoList {
    final countdown = _formattedCountdown;
    final countdownStr = '${countdown[0]}:${countdown[1]}:${countdown[2]}';
    final fallbackGradient = AppColors.promoGradientColors;

    final localPromotions = [
      {
        'id': 'promo_flash',
        'tag': '12.12 BIG SALE',
        'headline': 'Hemat Rp25.000',
        'sub': 'Berakhir dalam $countdownStr',
        'badge': 'Hemat Rp25rb',
        'cta': 'Belanja sekarang',
        'hasCountdown': true,
        'voucherCode': 'TOKOFLASH70',
        'terms': 'Potongan Rp25.000 berlaku untuk satu transaksi tanpa minimum belanja.',
        'image': 'assets/images/1212-elektronik.svg',
        'imageAlignment': Alignment.center,
        'gradient': fallbackGradient,
        'accentColor': AppColors.darkAccent,
        'textColor': AppColors.darkTextPrimary,
        'badgeBg': AppColors.primaryActionSurface,
        'ornament': '12.12',
      },
      {
        'id': 'promo_ongkir',
        'tag': 'GRATIS ONGKIR',
        'headline': 'Gratis Ongkir',
        'sub': 'Hadiah Natal • Ongkir Rp0',
        'badge': 'Ongkir Rp0',
        'cta': 'Klaim voucher',
        'hasCountdown': false,
        'voucherCode': 'FREEONGKIR50K',
        'terms': 'Voucher menghapus ongkir sebesar Rp10.000 pada pesanan ini.',
        'image': 'assets/images/natal-hadiah.svg',
        'imageAlignment': Alignment.center,
        'gradient': fallbackGradient,
        'accentColor': AppColors.darkAccent,
        'textColor': AppColors.darkTextPrimary,
        'badgeBg': AppColors.successSurface,
        'ornament': 'christmas',
      },
      {
        'id': 'promo_payday',
        'tag': 'NATAL • GOPAY & QRIS',
        'headline': 'Bonus Natal Rp25rb',
        'sub': 'Hemat pakai GoPay atau QRIS',
        'badge': 'Hemat Rp25rb',
        'cta': 'Pakai voucher',
        'hasCountdown': false,
        'voucherCode': 'PAYDAYGOPAY',
        'terms': 'Potongan Rp25.000 berlaku saat Anda memilih GoPay atau QRIS sebagai metode pembayaran.',
        'image': 'assets/images/natal-aksesoris.svg',
        'imageAlignment': Alignment.center,
        'gradient': fallbackGradient,
        'accentColor': AppColors.darkAccent,
        'textColor': AppColors.darkTextPrimary,
        'badgeBg': AppColors.primaryActionSurface,
        'ornament': 'christmas',
      },
      {
        'id': 'promo_tech',
        'tag': 'TAHUN BARU • GADGET',
        'headline': 'Hemat Rp15rb untuk Gadget',
        'sub': 'Promo Tahun Baru produk pilihan',
        'badge': 'Hemat Rp15rb',
        'cta': 'Cek katalog',
        'hasCountdown': false,
        'voucherCode': 'TECHFAIR0',
        'terms': 'Potongan Rp15.000 berlaku untuk satu transaksi.',
        'image': 'assets/images/tahun-baru.svg',
        'imageAlignment': Alignment.center,
        'gradient': fallbackGradient,
        'accentColor': AppColors.darkAccent,
        'textColor': AppColors.darkTextPrimary,
        'badgeBg': AppColors.primaryActionSurface,
        'ornament': 'new_year',
      },
      {
        'id': 'promo_fashion',
        'tag': 'SAMBUT 2027',
        'headline': 'Gaya Baru • Hemat Rp15rb',
        'sub': 'Koleksi pilihan untuk Tahun Baru',
        'badge': 'Hemat Rp15rb',
        'cta': 'Belanja sekarang',
        'hasCountdown': false,
        'voucherCode': 'SUPERBRANDDEAL',
        'terms': 'Potongan Rp15.000 berlaku untuk satu transaksi.',
        'image': 'assets/images/1212-pakaian.svg',
        'imageAlignment': Alignment.center,
        'gradient': fallbackGradient,
        'accentColor': AppColors.darkAccent,
        'textColor': AppColors.darkTextPrimary,
        'badgeBg': AppColors.primaryActionSurface,
        'ornament': 'new_year',
      },
    ];
    final remotePromotions = _remotePromotions;
    if (remotePromotions == null) {
      if (isFirebaseConfigured) return const [];
      return localPromotions;
    }

    return remotePromotions.map((promotion) {
      final styleKey = promotion['style_key']?.toString() ?? 'default';
      final style = localPromotions.firstWhere(
        (item) => item['ornament'] == styleKey,
        orElse: () => localPromotions.first,
      );
      final hasCountdown = promotion['has_countdown'] == true;
      return <String, dynamic>{
        ...style,
        'id': promotion['id'],
        'tag': promotion['tag'] ?? '',
        'headline': promotion['headline'] ?? '',
        'sub': hasCountdown
            ? 'Berakhir dalam $countdownStr'
            : promotion['subtitle'] ?? '',
        'badge': promotion['badge'] ?? '',
        'cta': promotion['cta'] ?? 'Belanja sekarang',
        'hasCountdown': hasCountdown,
        'voucherCode': promotion['voucher_code'] ?? '',
        'terms': promotion['terms'] ?? '',
        'image': _resolveCatalogImagePath(
          promotion['image_path']?.toString() ?? '',
        ),
        'ornament': styleKey,
      };
    }).toList();
  }

  Widget _buildPromoOrnaments(String theme, int index) {
    final decorations = switch (theme) {
      '12.12' => [
        Positioned(top: 28, right: 4, child: _buildPromoHero(theme)),
        Positioned(
          top: 38,
          right: 94,
          child: Icon(
            Icons.auto_awesome_rounded,
            size: 17,
            color: Colors.white.withValues(alpha: 0.72),
          ),
        ),
        Positioned(
          bottom: 47,
          right: 112,
          child: Icon(
            Icons.star_rounded,
            size: 18,
            color: AppColors.discountYellow.withValues(alpha: 0.70),
          ),
        ),
      ],
      'christmas' => [
        Positioned(top: 28, right: 4, child: _buildPromoHero(theme)),
        Positioned(
          top: 38,
          right: 104,
          child: Icon(
            Icons.ac_unit_rounded,
            size: 17,
            color: Colors.white.withValues(alpha: 0.65),
          ),
        ),
        Positioned(
          bottom: 48,
          right: 111,
          child: _buildPromoBauble(AppColors.discountYellow, 9),
        ),
      ],
      _ => [
        Positioned(top: 28, right: 4, child: _buildPromoHero(theme)),
        Positioned(
          top: 36,
          right: 102,
          child: Icon(
            Icons.auto_awesome_rounded,
            size: 17,
            color: AppColors.discountYellow.withValues(alpha: 0.82),
          ),
        ),
        Positioned(
          bottom: 47,
          right: 113,
          child: _buildPromoConfetti(const Color(0xFFFF7A59), 8, 24),
        ),
      ],
    };

    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          key: ValueKey('promo-ornaments-$index'),
          children: decorations,
        ),
      ),
    );
  }

  Widget _buildPromoHero(String theme) {
    final (label, packageColor, ribbonColor) = switch (theme) {
      '12.12' => ('12.12', const Color(0xFFE44B32), const Color(0xFFFFD75E)),
      'christmas' => (
        'NATAL',
        const Color(0xFF16866A),
        const Color(0xFFE94A4A),
      ),
      _ => ('2027', const Color(0xFF5555B8), const Color(0xFFFFC857)),
    };

    return SizedBox(
      width: 140,
      height: 116,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 8,
            right: 18,
            child: Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.22),
              ),
            ),
          ),
          Positioned(
            top: 9,
            right: 15,
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
                shadows: [
                  Shadow(
                    color: Color(0xB3000000),
                    offset: Offset(0, 3),
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 2,
            bottom: 8,
            child: Container(
              width: 128,
              height: 20,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.72),
                    Colors.white.withValues(alpha: 0.18),
                  ],
                ),
                borderRadius: BorderRadius.circular(AppRadii.pill),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.26),
                    blurRadius: 10,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 3,
            bottom: 16,
            child: Transform.rotate(
              angle: -0.14,
              child: _buildPromoPackage(
                width: 45,
                height: 49,
                packageColor: theme == 'christmas'
                    ? const Color(0xFFB63D45)
                    : const Color(0xFFF2A735),
                ribbonColor: Colors.white,
              ),
            ),
          ),
          Positioned(
            right: 28,
            bottom: 16,
            child: Transform.rotate(
              angle: 0.08,
              child: _buildPromoPackage(
                width: 69,
                height: 62,
                packageColor: packageColor,
                ribbonColor: ribbonColor,
              ),
            ),
          ),
          Positioned(
            top: 57,
            right: 8,
            child: Icon(
              theme == 'christmas'
                  ? Icons.ac_unit_rounded
                  : Icons.auto_awesome_rounded,
              size: 22,
              color: Colors.white.withValues(alpha: 0.78),
              shadows: const [
                Shadow(
                  color: Color(0x66000000),
                  blurRadius: 5,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPromoPackage({
    required double width,
    required double height,
    required Color packageColor,
    required Color ribbonColor,
  }) {
    final ribbonWidth = width * 0.16;

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 7,
            bottom: 0,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.lerp(packageColor, Colors.white, 0.38)!,
                    packageColor,
                    Color.lerp(packageColor, Colors.black, 0.24)!,
                  ],
                  stops: const [0, 0.48, 1],
                ),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.44),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.28),
                    blurRadius: 8,
                    offset: const Offset(2, 5),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 7,
            bottom: 0,
            left: (width - ribbonWidth) / 2,
            child: Container(
              width: ribbonWidth,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color.lerp(ribbonColor, Colors.white, 0.38)!,
                    ribbonColor,
                    Color.lerp(ribbonColor, Colors.black, 0.16)!,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: -3,
            right: -3,
            top: 3,
            child: Container(
              height: 11,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.lerp(packageColor, Colors.white, 0.55)!,
                    packageColor,
                  ],
                ),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.55),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 3,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: -3,
            left: width * 0.28,
            child: SizedBox(
              width: width * 0.46,
              height: 11,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    top: 1,
                    child: Transform.rotate(
                      angle: -0.35,
                      child: Container(
                        width: width * 0.25,
                        height: 8,
                        decoration: BoxDecoration(
                          color: ribbonColor,
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.48),
                            width: 0.8,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    top: 1,
                    child: Transform.rotate(
                      angle: 0.35,
                      child: Container(
                        width: width * 0.25,
                        height: 8,
                        decoration: BoxDecoration(
                          color: ribbonColor,
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.48),
                            width: 0.8,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: Color.lerp(ribbonColor, Colors.white, 0.2),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPromoBauble(Color color, double size) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 1,
          height: 7,
          color: Colors.white.withValues(alpha: 0.65),
        ),
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.82),
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.78),
              width: 1,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPromoConfetti(Color color, double width, double height) {
    return Transform.rotate(
      angle: 0.55,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.68),
          borderRadius: BorderRadius.circular(AppRadii.pill),
        ),
      ),
    );
  }

  Widget _buildPromoImageFallback(
    Map<String, dynamic> promo,
    int index,
    List<Color> gradient,
    Color accentColor,
  ) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(gradient: LinearGradient(colors: gradient)),
        ),
        CustomPaint(
          key: ValueKey('promo-burst-$index'),
          painter: _PromoBurstPainter(accentColor),
        ),
        _buildPromoOrnaments(promo['ornament'] as String, index),
      ],
    );
  }

  Widget _buildPromoImage(Map<String, dynamic> promo, int index) {
    final path = promo['image'] as String;
    final label = promo['headline'] as String;
    final alignment = promo['imageAlignment'] as Alignment;
    final gradient = promo['gradient'] as List<Color>;
    final accentColor = promo['accentColor'] as Color;
    Widget buildErrorFallback(
      BuildContext context,
      Object error,
      StackTrace? trace,
    ) => _buildPromoImageFallback(promo, index, gradient, accentColor);

    final isRemote = path.startsWith('http');
    final uri = Uri.tryParse(path);
    final segments = uri?.pathSegments ?? const <String>[];
    final isSeedImage =
        isRemote &&
        segments.length >= 7 &&
        segments[3] == 'public' &&
        segments[4] == 'product-images' &&
        segments[5] == 'seed';
    final localSeedPath = isSeedImage ? 'assets/images/${segments.last}' : null;

    if (path.endsWith('.svg')) {
      return isRemote
          ? SvgPicture.network(
              path,
              semanticsLabel: label,
              fit: BoxFit.cover,
              alignment: alignment,
              key: ValueKey('promo-image-$index'),
              placeholderBuilder: (_) => localSeedPath == null
                  ? _buildPromoImageFallback(
                      promo,
                      index,
                      gradient,
                      accentColor,
                    )
                  : SvgPicture.asset(
                      localSeedPath,
                      semanticsLabel: label,
                      fit: BoxFit.cover,
                      alignment: alignment,
                      errorBuilder: buildErrorFallback,
                    ),
              errorBuilder: buildErrorFallback,
            )
          : SvgPicture.asset(
              path,
              semanticsLabel: label,
              fit: BoxFit.cover,
              alignment: alignment,
              key: ValueKey('promo-image-$index'),
              errorBuilder: buildErrorFallback,
            );
    }

    return isRemote
        ? Image.network(
            path,
            semanticLabel: label,
            fit: BoxFit.cover,
            alignment: alignment,
            key: ValueKey('promo-image-$index'),
            frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
              if (wasSynchronouslyLoaded || frame != null) return child;
              if (localSeedPath != null) {
                return Image.asset(
                  localSeedPath,
                  semanticLabel: label,
                  fit: BoxFit.cover,
                  alignment: alignment,
                  errorBuilder: buildErrorFallback,
                );
              }
              return _buildPromoImageFallback(
                promo,
                index,
                gradient,
                accentColor,
              );
            },
            errorBuilder: buildErrorFallback,
          )
        : Image.asset(
            path,
            semanticLabel: label,
            fit: BoxFit.cover,
            alignment: alignment,
            key: ValueKey('promo-image-$index'),
            errorBuilder: buildErrorFallback,
          );
  }

  void _showPromoDetailSheet(Map<String, dynamic> promo) {
    HapticFeedback.lightImpact();
    showAppBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _buildPromoDetailSheetContent(ctx, promo),
    );
  }

  Widget _buildPromoDetailSheetContent(
    BuildContext ctx,
    Map<String, dynamic> promo,
  ) {
    final gradient = promo['gradient'] as List<Color>;
    final code = promo['voucherCode'] as String;

    return SafeArea(
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.cardSurface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadii.modal),
          ),
        ),
        padding: EdgeInsets.fromLTRB(
          _homePageInset,
          _homeSectionGap,
          _homePageInset,
          MediaQuery.of(ctx).padding.bottom + _homePageInset,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                ),
              ),
              const SizedBox(height: _homeSectionGap),
              Container(
                key: const ValueKey('promo-voucher-banner'),
                width: double.infinity,
                padding: const EdgeInsets.all(_homePageInset),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: gradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(AppRadii.featuredCard),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Container(
                            key: const ValueKey('promo-voucher-tag'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryForeground,
                              borderRadius: BorderRadius.circular(
                                AppRadii.control,
                              ),
                            ),
                            child: Text(
                              promo['tag'] as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.primaryText,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const Spacer(),
                        Container(
                          key: const ValueKey('promo-voucher-badge'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                          ),
                          child: Text(
                            promo['badge'] as String,
                            style: TextStyle(
                              color:
                                  promo['badgeBg'] == AppColors.successSurface
                                  ? AppColors.successTextHighContrast
                                  : AppColors.primaryText,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: _homeSectionGap),
                    Text(
                      key: const ValueKey('promo-voucher-headline'),
                      promo['headline'] as String,
                      style: TextStyle(
                        color: AppColors.primaryForeground,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: _homeItemGap),
                    Text(
                      key: const ValueKey('promo-voucher-subtitle'),
                      promo['sub'] as String,
                      style: TextStyle(
                        color: AppColors.primaryForeground,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: _homeSectionGap),
              Text(
                'Kode Voucher Promo',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondaryHighContrast,
                ),
              ),
              const SizedBox(height: _homeItemGap),
              Container(
                key: const ValueKey('promo-voucher-code-surface'),
                padding: const EdgeInsets.symmetric(
                  horizontal: _homeSectionGap,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(AppRadii.card),
                  border: Border.all(color: AppColors.border, width: 1),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: _homeItemGap,
                  runSpacing: _homeItemGap,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.confirmation_number_rounded,
                          color: AppColors.primaryText,
                          size: 20,
                        ),
                        const SizedBox(width: _homeItemGap),
                        Text(
                          key: const ValueKey('promo-voucher-code'),
                          code,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(
                      key: const ValueKey('promo-copy-cta'),
                      height: AppSpacing.compactCtaHeight,
                      child: StandardTapTarget(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: code));
                          Navigator.pop(ctx);
                          AppMotion.showSnackBar(
                            context,
                            SnackBar(
                              content: Row(
                                children: [
                                  Icon(
                                    Icons.check_circle_rounded,
                                    color: AppColors.successSurfaceForeground,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Kode voucher "$code" berhasil disalin!',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color:
                                            AppColors.successSurfaceForeground,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              backgroundColor: AppColors.successSurface,
                              behavior: SnackBarBehavior.floating,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadii.control,
                                ),
                              ),
                            ),
                          );
                        },
                        child: Ink(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryActionSurface,
                            borderRadius: BorderRadius.circular(
                              AppRadii.control,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              'Salin Kode',
                              style: TextStyle(
                                color: AppColors.primaryForeground,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: _homeSectionGap),
              Text(
                'Syarat & Ketentuan',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: _homeItemGap),
              Text(
                promo['terms'] as String,
                key: const ValueKey('promo-voucher-terms'),
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondaryHighContrast,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: _homeItemGap),
              Text(
                'Potongan akan terlihat pada ringkasan pembayaran setelah voucher digunakan.',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondaryHighContrast,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: _homeSectionGap),
              SizedBox(
                key: const ValueKey('promo-primary-cta'),
                width: double.infinity,
                height: _homeCtaHeight,
                child: StandardTapTarget(
                  onTap: () {
                    final code = promo['voucherCode'] as String;
                    setState(() {
                      _selectedVoucherCode = code;
                    });
                    Navigator.pop(ctx);
                    AppMotion.showSnackBar(
                      context,
                      SnackBar(
                        content: Row(
                          children: [
                            Icon(
                              Icons.stars_rounded,
                              color: AppColors.primaryForeground,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Voucher $code siap digunakan saat checkout.',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.primaryForeground,
                                ),
                              ),
                            ),
                          ],
                        ),
                        backgroundColor: AppColors.primaryActionSurface,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadii.control),
                        ),
                      ),
                    );
                  },
                  child: Ink(
                    decoration: BoxDecoration(
                      color: AppColors.primaryActionSurface,
                      borderRadius: BorderRadius.circular(AppRadii.control),
                    ),
                    child: Center(
                      child: Text(
                        'Klaim & Gunakan Voucher',
                        style: AppTypography.authButtonLabel.copyWith(
                          color: AppColors.primaryForeground,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: _homeItemGap),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPromoCarousel() {
    final promoList = _promoList;
    if (promoList.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final bannerWidth = constraints.maxWidth < _homeMaxPromoBannerWidth
                ? constraints.maxWidth
                : _homeMaxPromoBannerWidth;

            return Center(
              child: SizedBox(
                width: bannerWidth,
                child: AspectRatio(
                  aspectRatio: _promoBannerAspectRatio,
                  child: PageView.builder(
                    controller: _promoPageController,
                    onPageChanged: (index) {
                      _currentPromoIndexNotifier.value = index;
                      _startPromoTimer();
                    },
                    itemCount: promoList.length,
                    itemBuilder: (context, index) {
                      final promo = promoList[index];
                      return StandardTapTarget(
                        onTap: () => _showPromoDetailSheet(promo),
                        borderRadius: BorderRadius.circular(
                          AppRadii.featuredCard,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                            AppRadii.featuredCard,
                          ),
                          child: _buildPromoImage(promo, index),
                        ),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
        if (promoList.length > 1) ...[
          ValueListenableBuilder<int>(
            valueListenable: _currentPromoIndexNotifier,
            builder: (context, currentPromoIndex, child) => Padding(
              padding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
              child: SizedBox(
                width: 76,
                height: 6,
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    ...List.generate(promoList.length, (index) {
                      final distance = (index - currentPromoIndex).abs();
                      final distanceProgress =
                          distance / (promoList.length - 1);
                      final inactiveColor = Color.lerp(
                        AppColors.primary.withValues(alpha: 0.35),
                        AppColors.border,
                        distanceProgress,
                      )!;

                      return AnimatedPositioned(
                        key: ValueKey(index),
                        duration: AppMotion.duration(
                          context,
                          AppMotion.bannerTransition,
                        ),
                        curve: AppMotion.stateChangeCurve,
                        left: 7 + (index * 14),
                        top: 0,
                        width: 6,
                        height: 6,
                        child: AnimatedContainer(
                          duration: AppMotion.duration(
                            context,
                            AppMotion.bannerTransition,
                          ),
                          curve: AppMotion.stateChangeCurve,
                          decoration: BoxDecoration(
                            color: inactiveColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                      );
                    }),
                    AnimatedPositioned(
                      duration: AppMotion.duration(
                        context,
                        AppMotion.bannerTransition,
                      ),
                      curve: AppMotion.stateChangeCurve,
                      left: 2 + (currentPromoIndex * 14),
                      top: 0,
                      width: 16,
                      height: 6,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: const BorderRadius.all(
                            Radius.circular(AppRadii.pill),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildUnifiedCategoryBar(
    String selectedCategory,
    ValueChanged<String> onSelected,
  ) {
    final categoryItems = [
      {'name': 'Semua', 'icon': Icons.apps_rounded},
      {'name': 'Elektronik', 'icon': Icons.devices_rounded},
      {'name': 'Pakaian', 'icon': Icons.checkroom_rounded},
      {'name': 'Aksesori', 'icon': Icons.watch_rounded},
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        _homePageInset,
        _homeSectionGap,
        _homePageInset,
        _homeItemGap,
      ),
      decoration: BoxDecoration(color: AppColors.sectionSurface),
      child: Row(
        children: categoryItems.map((item) {
          final name = item['name'] as String;
          final icon = item['icon'] as IconData;
          final isSelected =
              selectedCategory.toLowerCase() == name.toLowerCase();

          void selectCategory() => onSelected(name);

          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Semantics(
                button: true,
                selected: isSelected,
                label: name,
                onTap: selectCategory,
                excludeSemantics: true,
                child: Container(
                  key: ValueKey('category-chip-$name'),
                  height: 34,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? (name == 'Semua'
                              ? AppColors.selectedCategorySurface
                              : AppColors.categorySurface(name))
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: selectCategory,
                      borderRadius: BorderRadius.circular(AppRadii.control),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                icon,
                                size: 18,
                                color: isSelected
                                    ? (name == 'Semua'
                                          ? AppColors.primary
                                          : AppColors.categoryForeground(name))
                                    : AppColors.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.cardTitle.copyWith(
                                  color: isSelected
                                      ? (name == 'Semua'
                                            ? AppColors.primary
                                            : AppColors.textPrimary)
                                      : AppColors.textSecondaryHighContrast,
                                  fontSize: 13,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTabLayer(int index, Widget child) {
    final isActive = _currentNavIndex == index;
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !isActive,
        child: ExcludeSemantics(
          excluding: !isActive,
          child: Opacity(
            key: ValueKey('dashboard-tab-$index'),
            opacity: isActive ? 1 : 0,
            child: TickerMode(
              enabled: isActive,
              child: index == 0
                  ? child
                  : Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: _homeMaxContentWidth,
                        ),
                        child: child,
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
    return SafeArea(
      left: true,
      right: true,
      top: false,
      bottom: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: _buildTopBar(),
        body: ColoredBox(
          key: const ValueKey('dashboard-body-theme-surface'),
          color: AppColors.background,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildTabLayer(0, _buildHomeView()),
              _buildTabLayer(1, _buildFavoriteView()),
              _buildTabLayer(2, _buildCartView()),
              _buildTabLayer(3, _buildProfileView()),
            ],
          ),
        ),
        bottomNavigationBar: _buildCustomNavigationBar(),
      ),
    );
  }

  Widget _buildCustomNavigationBar() {
    final items = [
      {
        'icon': Icons.home_outlined,
        'activeIcon': Icons.home_rounded,
        'label': 'Beranda',
      },
      {
        'icon': Icons.favorite_border_rounded,
        'activeIcon': Icons.favorite_rounded,
        'label': 'Favorit',
      },
      {
        'icon': Icons.shopping_cart_outlined,
        'activeIcon': Icons.shopping_cart_rounded,
        'label': 'Keranjang',
      },
      {
        'icon': Icons.person_outline_rounded,
        'activeIcon': Icons.person_rounded,
        'label': 'Profil',
      },
    ];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        border: Border(top: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: SafeArea(
        bottom: true,
        child: SizedBox(
          height: 58,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(items.length, (index) {
              final item = items[index];
              final isSelected = _currentNavIndex == index;
              final activeColor = AppColors.primary;
              final inactiveColor = AppColors.textSecondary;
              final inactiveLabelColor = AppColors.textSecondaryHighContrast;

              return Expanded(
                child: Semantics(
                  button: true,
                  selected: isSelected,
                  label: item['label'] as String,
                  onTap: () => _handleCustomNavigationTap(index),
                  excludeSemantics: true,
                  child: StandardTapTarget(
                    onTap: () => _handleCustomNavigationTap(index),
                    child: Container(
                      height: 58,
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedSwitcher(
                            duration: AppMotion.duration(
                              context,
                              AppMotion.bottomNavigation,
                            ),
                            switchInCurve: AppMotion.stateChangeCurve,
                            switchOutCurve: AppMotion.stateChangeCurve,
                            transitionBuilder: AppMotion.iconTransition,
                            child: Icon(
                              isSelected
                                  ? (item['activeIcon'] as IconData)
                                  : (item['icon'] as IconData),
                              key: ValueKey(isSelected),
                              color: isSelected ? activeColor : inactiveColor,
                              size: 22,
                            ),
                          ),
                          const SizedBox(height: 4),
                          AnimatedDefaultTextStyle(
                            duration: AppMotion.duration(
                              context,
                              AppMotion.bottomNavigation,
                            ),
                            curve: AppMotion.stateChangeCurve,
                            style: TextStyle(
                              color: isSelected
                                  ? activeColor
                                  : inactiveLabelColor,
                              fontSize: 13,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                            child: Text(item['label'] as String),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  void _handleCustomNavigationTap(int index) {
    HapticFeedback.lightImpact();
    if (widget.isGuest && (index == 2 || index == 3)) {
      if (index == 3) {
        _openAuthGate(
          message:
              'Masuk untuk mengelola akun, alamat, pembayaran, dan pesanan.',
        );
        return;
      }
    }
    if (index == 0) {
      if (_currentNavIndex == 0) {
        unawaited(_scrollHomeToTopAndRefresh());
      } else {
        setState(() => _currentNavIndex = 0);
      }
      return;
    }
    setState(() => _currentNavIndex = index);
  }

  Widget _buildTrendingChip(String keyword) {
    final isSelected =
        _searchQuery.trim().toLowerCase() == keyword.toLowerCase();

    return StandardTapTarget(
      onTap: () {
        _searchController.text = keyword;
        setState(() {
          _searchQuery = keyword;
          _selectedProductBadge = null;
        });
      },
      borderRadius: BorderRadius.circular(AppRadii.pill),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.inputSurface,
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
          child: Text(
            keyword,
            style: AppTypography.cardTitle.copyWith(
              fontSize: 13,
              color: isSelected
                  ? AppColors.textPrimary
                  : AppColors.textSecondaryHighContrast,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeliveryLocation() {
    final addressParts = _selectedShippingAddress
        .split(',')
        .map((part) => part.trim())
        .toList();
    final lastPart = addressParts.last;
    final deliveryArea = _selectedShippingAddress.isEmpty
        ? 'Pilih alamat'
        : lastPart.startsWith('DKI ') && addressParts.length > 1
        ? addressParts[addressParts.length - 2]
        : lastPart.replaceFirst(RegExp(r'\s+\d{5}$'), '').trim();
    final colorScheme = Theme.of(context).colorScheme;

    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _openAddressSheet,
          borderRadius: BorderRadius.circular(AppRadii.control),
          child: SizedBox(
            height: 40,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  Icons.place_rounded,
                  color: AppColors.textSecondary,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Text(
                  'Dikirim ke',
                  style: AppTypography.authSecondary.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 13,
                    height: 1.2,
                  ),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    deliveryArea,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.cardTitle.copyWith(
                      color: colorScheme.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.2,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: colorScheme.onSurfaceVariant,
                  size: 16,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHomeShortcuts() {
    const labels = [
      'Katalog Baru',
      'Terlaris',
      'Bebas Ongkir',
      'Voucher Toko',
      'Chat Admin',
    ];
    const icons = [
      Icons.new_releases_rounded,
      Icons.local_fire_department_rounded,
      Icons.local_shipping_rounded,
      Icons.confirmation_number_rounded,
      Icons.support_agent_rounded,
    ];
    final colors = <Color?>[
      AppColors.newCatalogIcon,
      null,
      AppColors.freeShippingIcon,
      AppColors.storeVoucherIcon,
      AppColors.adminChatIcon,
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        _homePageInset,
        2,
        _homePageInset,
        _homeItemGap,
      ),
      decoration: BoxDecoration(color: AppColors.sectionSurface),
      child: Row(
        children: List.generate(labels.length, (index) {
          return Expanded(
            child: StandardTapTarget(
              key: ValueKey('home-shortcut-$index'),
              onTap: () => _handleHomeShortcutTap(index),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  children: [
                    SizedBox(
                      width: 40,
                      height: 40,
                      child: index == 1
                          ? ShaderMask(
                              blendMode: BlendMode.srcIn,
                              shaderCallback: (bounds) => AppColors
                                  .bestSellingFireGradient
                                  .createShader(bounds),
                              child: Icon(
                                icons[index],
                                color: Colors.white,
                                size: 24,
                              ),
                            )
                          : Icon(icons[index], color: colors[index], size: 24),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 32,
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: Text(
                          labels[index],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: AppTypography.cardTitle.copyWith(
                            color: AppColors.textPrimary,
                            fontSize: 13,
                            height: 1.15,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  void _handleHomeShortcutTap(int index) {
    switch (index) {
      case 0:
        _applyHomeBadgeFilter('Baru');
        break;
      case 1:
        _searchController.clear();
        setState(() {
          _searchQuery = '';
          _selectedCategory = 'Semua';
          _selectedProductBadge = null;
          _homeProductSort = _HomeProductSort.bestSelling;
          _currentNavIndex = 0;
        });
        break;
      case 2:
        _showPromoDetailSheet(_promoList[1]);
        break;
      case 3:
        _showPromoDetailSheet(_promoList[_currentPromoIndex]);
        break;
      case 4:
        _openChatAdminScreen();
        break;
    }
  }

  void _applyHomeBadgeFilter(String badge) {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedCategory = 'Semua';
      _selectedProductBadge = badge;
      _homeProductSort = _HomeProductSort.recommended;
      _currentNavIndex = 0;
    });
  }

  void _resetHomeSearchAndFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _photoSearchPath = null;
      _photoSearchProductIds = null;
      _isSearchingByPhoto = false;
      _selectedCategory = 'Semua';
      _selectedProductBadge = null;
      _homeProductSort = _HomeProductSort.recommended;
      _homeMinimumPrice = null;
      _homeMaximumPrice = null;
      _homeMinimumRating = 0;
      _homeOnlyInStock = false;
    });
  }

  Future<void> _refreshHome() async {
    HapticFeedback.mediumImpact();
    if (!mounted) return;
    if (isFirebaseConfigured) {
      final loaded = await _loadRemoteCatalog();
      if (loaded && mounted) {
        _showSnackBar('Daftar produk berhasil diperbarui.');
      }
      return;
    }
    setState(() {
      _catalogProducts = List<Product>.from(catalog_seed.products);
      _randomizeHomeRecommendedProducts();
    });
    _showSnackBar('Daftar produk berhasil diperbarui.');
  }

  void _randomizeHomeRecommendedProducts() {
    final grouped = <String, List<Product>>{};
    for (final product in _catalogProducts) {
      grouped.putIfAbsent(product.category, () => []).add(product);
    }
    for (final categoryProducts in grouped.values) {
      categoryProducts.shuffle(_homeRandom);
    }

    final categories = grouped.keys.toList()..shuffle(_homeRandom);
    final randomized = <Product>[];
    String? previousCategory;
    while (categories.isNotEmpty) {
      final candidates = categories
          .where((category) => category != previousCategory)
          .toList();
      final available = candidates.isEmpty ? categories : candidates;
      final category = available[_homeRandom.nextInt(available.length)];
      final categoryProducts = grouped[category]!;
      randomized.add(categoryProducts.removeAt(0));
      if (categoryProducts.isEmpty) {
        categories.remove(category);
      }
      previousCategory = category;
    }
    _homeRecommendedProductIds = randomized
        .map((product) => product.id)
        .toList();
  }

  List<Product> _applyHomeRecommendedOrder(List<Product> items) {
    if (_selectedProductBadge == 'Baru') {
      return items;
    }
    final byId = {for (final product in items) product.id: product};
    final ordered = <Product>[];
    for (final id in _homeRecommendedProductIds ?? const <String>[]) {
      final product = byId.remove(id);
      if (product != null) ordered.add(product);
    }
    if (byId.isNotEmpty) {
      ordered.addAll(_shuffleAndInterleave(byId.values.toList()));
    }
    return ordered;
  }

  List<Product> _shuffleAndInterleave(List<Product> items) {
    final shuffled = List<Product>.from(items)..shuffle(_homeRandom);
    final grouped = <String, List<Product>>{};
    for (final product in shuffled) {
      grouped.putIfAbsent(product.category, () => []).add(product);
    }
    final categories = grouped.keys.toList();
    final ordered = <Product>[];
    String? previousCategory;
    while (categories.isNotEmpty) {
      final candidates = categories
          .where((category) => category != previousCategory)
          .toList();
      final available = candidates.isEmpty ? categories : candidates;
      final category = available[_homeRandom.nextInt(available.length)];
      ordered.add(grouped[category]!.removeAt(0));
      if (grouped[category]!.isEmpty) categories.remove(category);
      previousCategory = category;
    }
    return ordered;
  }

  List<Product> _sortHomeProducts(List<Product> items) {
    final sortedItems = List<Product>.from(items);
    int compareById(Product a, Product b) => a.id.compareTo(b.id);

    switch (_homeProductSort) {
      case _HomeProductSort.recommended:
        return _applyHomeRecommendedOrder(sortedItems);
      case _HomeProductSort.bestSelling:
        sortedItems.sort((a, b) {
          final soldComparison = b.soldCount.compareTo(a.soldCount);
          return soldComparison == 0 ? compareById(a, b) : soldComparison;
        });
        break;
      case _HomeProductSort.highestRated:
        sortedItems.sort((a, b) {
          final ratingComparison = _averageProductRating(b)
              .compareTo(_averageProductRating(a));
          return ratingComparison == 0 ? compareById(a, b) : ratingComparison;
        });
        break;
      case _HomeProductSort.priceLowToHigh:
        sortedItems.sort((a, b) {
          final priceComparison = a.price.compareTo(b.price);
          return priceComparison == 0 ? compareById(a, b) : priceComparison;
        });
        break;
      case _HomeProductSort.priceHighToLow:
        sortedItems.sort((a, b) {
          final priceComparison = b.price.compareTo(a.price);
          return priceComparison == 0 ? compareById(a, b) : priceComparison;
        });
        break;
    }

    return sortedItems;
  }

  Future<void> _openHomeFilters() async {
    final prices = _catalogProducts.map((product) => product.price).toList()
      ..sort();
    final minimumCatalogPrice = prices.first.toDouble();
    final maximumCatalogPrice = prices.last.toDouble();
    var selectedRange = RangeValues(
      (_homeMinimumPrice?.toDouble() ?? minimumCatalogPrice)
          .clamp(minimumCatalogPrice, maximumCatalogPrice)
          .toDouble(),
      (_homeMaximumPrice?.toDouble() ?? maximumCatalogPrice)
          .clamp(minimumCatalogPrice, maximumCatalogPrice)
          .toDouble(),
    );
    var minimumRating = _homeMinimumRating;
    var onlyInStock = _homeOnlyInStock;
    var resetCategoryAndBadge = false;

    await showAppBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Filter produk',
                          style: AppTypography.sectionTitle.copyWith(
                            color: AppColors.textPrimary,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup filter',
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Rentang harga',
                    style: AppTypography.cardTitle.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _formatRupiah(selectedRange.start.round()),
                          style: AppTypography.authSecondary.copyWith(
                            color: AppColors.textSecondaryHighContrast,
                          ),
                        ),
                      ),
                      Text(
                        _formatRupiah(selectedRange.end.round()),
                        style: AppTypography.authSecondary.copyWith(
                          color: AppColors.textSecondaryHighContrast,
                        ),
                      ),
                    ],
                  ),
                  RangeSlider(
                    key: const ValueKey('home-price-range-filter'),
                    values: selectedRange,
                    min: minimumCatalogPrice,
                    max: maximumCatalogPrice,
                    divisions: 30,
                    labels: RangeLabels(
                      _formatRupiah(selectedRange.start.round()),
                      _formatRupiah(selectedRange.end.round()),
                    ),
                    onChanged: (range) =>
                        setSheetState(() => selectedRange = range),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Rating minimum',
                    style: AppTypography.cardTitle.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final rating in [0.0, 4.5, 4.8, 4.9])
                        ChoiceChip(
                          key: ValueKey('home-rating-filter-$rating'),
                          label: Text(rating == 0 ? 'Semua' : '$rating+'),
                          selected: minimumRating == rating,
                          onSelected: (_) =>
                              setSheetState(() => minimumRating = rating),
                          selectedColor: AppColors.selectedCategorySurface,
                          labelStyle: TextStyle(
                            color: minimumRating == rating
                                ? AppColors.primaryText
                                : AppColors.textPrimary,
                          ),
                          side: BorderSide(color: AppColors.border),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    key: const ValueKey('home-in-stock-filter'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Hanya tampilkan produk tersedia',
                      style: AppTypography.bodyRegular.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                    value: onlyInStock,
                    activeThumbColor: AppColors.primary,
                    onChanged: (value) =>
                        setSheetState(() => onlyInStock = value),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () {
                          resetCategoryAndBadge = true;
                          setSheetState(() {
                            selectedRange = RangeValues(
                              minimumCatalogPrice,
                              maximumCatalogPrice,
                            );
                            minimumRating = 0;
                            onlyInStock = false;
                          });
                        },
                        child: const Text('Atur ulang'),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: () {
                              setState(() {
                                _homeMinimumPrice =
                                    selectedRange.start > minimumCatalogPrice
                                    ? selectedRange.start.round()
                                    : null;
                                _homeMaximumPrice =
                                    selectedRange.end < maximumCatalogPrice
                                    ? selectedRange.end.round()
                                    : null;
                                _homeMinimumRating = minimumRating;
                                _homeOnlyInStock = onlyInStock;
                                if (resetCategoryAndBadge) {
                                  _selectedCategory = 'Semua';
                                  _selectedProductBadge = null;
                                }
                              });
                              Navigator.pop(sheetContext);
                            },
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
                            child: const Text('Terapkan filter'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHomeProductToolbar(int productCount) {
    const sortLabels = {
      _HomeProductSort.recommended: 'Rekomendasi',
      _HomeProductSort.bestSelling: 'Terlaris',
      _HomeProductSort.highestRated: 'Rating tertinggi',
      _HomeProductSort.priceLowToHigh: 'Harga terendah',
      _HomeProductSort.priceHighToLow: 'Harga tertinggi',
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        _homePageInset,
        _homeSectionGap,
        _homePageInset,
        0,
      ),
      child: Column(
        key: const ValueKey('home-product-heading'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _selectedProductBadge == 'Baru'
                            ? 'Produk berlabel baru'
                            : 'Produk',
                        key: const ValueKey('home-products-title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.sectionTitle.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$productCount produk • ${sortLabels[_homeProductSort]}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.subtitle.copyWith(
                          color: AppColors.textSecondaryHighContrast,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              TextButton.icon(
                key: const ValueKey('home-filter-button'),
                onPressed: _openHomeFilters,
                style: TextButton.styleFrom(
                  foregroundColor: _hasActiveHomeFilters
                      ? AppColors.primaryText
                      : AppColors.textPrimary,
                  animationDuration: Duration.zero,
                  minimumSize: const Size(0, AppSpacing.ctaHeight),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                icon: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Icon(Icons.tune_rounded, size: 20),
                    if (_hasActiveHomeFilters)
                      Positioned(
                        right: -3,
                        top: -3,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: AppColors.alertBadgeRed,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
                label: const Text('Filter'),
              ),
              PopupMenuButton<_HomeProductSort>(
                key: const ValueKey('home-sort-button'),
                tooltip: 'Urutkan produk',
                padding: EdgeInsets.zero,
                initialValue: _homeProductSort,
                onSelected: (sort) => setState(() {
                  _homeProductSort = sort;
                  _selectedProductBadge = null;
                }),
                itemBuilder: (context) => sortLabels.entries
                    .where((entry) => entry.key != _HomeProductSort.bestSelling)
                    .map(
                      (entry) => PopupMenuItem<_HomeProductSort>(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                    )
                    .toList(),
                child: Container(
                  key: const ValueKey('home-sort-button-surface'),
                  height: AppSpacing.ctaHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.sort_rounded,
                        color: AppColors.textPrimary,
                        size: 18,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Urutkan',
                        style: AppTypography.cardTitle.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: AppColors.textSecondary,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<bool> _scrollHomeToTop() async {
    if (!_homeScrollController.hasClients) return false;

    final position = _homeScrollController.position;
    if (!position.hasPixels || !position.hasContentDimensions) return false;

    if (position.pixels > position.minScrollExtent) {
      await _homeScrollController.animateTo(
        position.minScrollExtent,
        duration: AppMotion.duration(context, AppMotion.scrollToTop),
        curve: AppMotion.stateChangeCurve,
      );
    }
    return true;
  }

  Future<void> _scrollHomeToTopAndRefresh() async {
    final isScrollReady = await _scrollHomeToTop();
    if (!isScrollReady || !mounted || _currentNavIndex != 0) return;
    final refreshState = _homeRefreshIndicatorKey.currentState;
    if (refreshState != null) {
      await refreshState.show();
    }
  }

  Widget _buildPhotoSearchStatus() {
    final imagePath = _photoSearchPath;
    final resultCount = _photoSearchProductIds?.length;
    return Container(
      key: const ValueKey('local-photo-search-status'),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Row(
        children: [
          if (imagePath != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.control),
              child: Image.file(
                File(imagePath),
                width: 52,
                height: 52,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(
                  width: 52,
                  height: 52,
                  color: AppColors.background,
                  child: Icon(
                    Icons.image_not_supported_outlined,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            )
          else
            SizedBox(
              width: 52,
              height: 52,
              child: Center(
                child: CircularProgressIndicator(
                  color: AppColors.primary,
                  strokeWidth: 2,
                ),
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isSearchingByPhoto
                      ? 'Menganalisis foto...'
                      : 'Hasil pencarian foto lokal',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _isSearchingByPhoto
                      ? 'Membandingkan kemiripan warna dengan katalog perangkat.'
                      : '$resultCount produk ditemukan berdasarkan kemiripan warna. Pencarian dilakukan di perangkat, bukan dengan AI.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Hapus pencarian foto',
            onPressed: _resetHomeSearchAndFilters,
            icon: Icon(Icons.close_rounded, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeView() {
    final filteredProducts = _catalogProducts.where((p) {
      final matchCat =
          _selectedCategory == 'Semua' ||
          p.category.toLowerCase() == _selectedCategory.toLowerCase();

      final query = _searchQuery.trim().toLowerCase();
      final matchBadge =
          _selectedProductBadge == null || p.badge == _selectedProductBadge;
      final matchPhoto =
          _photoSearchProductIds == null ||
          _photoSearchProductIds!.contains(p.id);
      final matchMinimumPrice =
          _homeMinimumPrice == null || p.price >= _homeMinimumPrice!;
      final matchMaximumPrice =
          _homeMaximumPrice == null || p.price <= _homeMaximumPrice!;
      final matchMinimumRating =
          _homeMinimumRating == 0 ||
          _averageProductRating(p) >= _homeMinimumRating;
      final matchStock =
          !_homeOnlyInStock ||
          _availableStock(p.id, initialStock: p.initialStock) > 0;
      bool matchSearch = true;
      if (query.isNotEmpty) {
        final searchTerms = query.split(RegExp(r'\s+'));
        final searchableText =
            '${p.name} ${p.category} ${p.description} ${p.detailDescription}'
                .toLowerCase();
        matchSearch = searchTerms.every(
          (term) => searchableText.contains(term),
        );
      }

      return matchCat &&
          matchSearch &&
          matchBadge &&
          matchPhoto &&
          matchMinimumPrice &&
          matchMaximumPrice &&
          matchMinimumRating &&
          matchStock;
    }).toList();
    final photoSearchProductIds = _photoSearchProductIds;
    final List<Product> list;
    if (photoSearchProductIds == null) {
      list = _sortHomeProducts(filteredProducts);
    } else {
      list = filteredProducts
        ..sort(
          (first, second) => photoSearchProductIds
              .indexOf(first.id)
              .compareTo(photoSearchProductIds.indexOf(second.id)),
        );
    }

    return RefreshIndicator(
      key: _homeRefreshIndicatorKey,
      color: AppColors.primary,
      onRefresh: _refreshHome,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _homeMaxContentWidth),
          child: CustomScrollView(
            controller: _homeScrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              if (_catalogLoadError != null)
                SliverToBoxAdapter(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurface,
                      borderRadius: BorderRadius.circular(AppRadii.control),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.cloud_off_outlined,
                          color: AppColors.errorText,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Katalog server belum tersinkron. Checkout dinonaktifkan sampai data harga dan stok terbaru tersedia.',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                              height: 1.35,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _isCatalogLoading
                              ? null
                              : () => unawaited(_loadRemoteCatalog()),
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(
                    _homePageInset,
                    8,
                    _homePageInset,
                    _homeItemGap,
                  ),
                  decoration: BoxDecoration(color: AppColors.sectionSurface),
                  child: Column(
                    children: [
                      _buildDeliveryLocation(),
                      const SizedBox(height: 8),
                      ThemeStableInput(
                        child: TextField(
                          controller: _searchController,
                          style: AppTypography.bodyRegular,
                          onChanged: (val) => setState(() {
                            _searchQuery = val;
                            _photoSearchPath = null;
                            _photoSearchProductIds = null;
                            _isSearchingByPhoto = false;
                            _selectedProductBadge = null;
                          }),
                          decoration: InputDecoration(
                            hintText: 'Cari produk',
                            hintStyle: AppTypography.authSecondary.copyWith(
                              color: AppColors.textSecondaryHighContrast,
                              fontSize: 14,
                            ),
                            isDense: true,
                            filled: true,
                            fillColor: AppColors.inputSurface,
                            prefixIcon: Icon(
                              Icons.search,
                              color: AppColors.textSecondary,
                              size: 20,
                            ),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 18),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() {
                                        _searchQuery = '';
                                        _photoSearchPath = null;
                                        _photoSearchProductIds = null;
                                        _isSearchingByPhoto = false;
                                        _selectedProductBadge = null;
                                      });
                                    },
                                  )
                                : IconButton(
                                    onPressed: _openPhotoSearchOptions,
                                    tooltip: 'Cari dengan foto',
                                    icon: Icon(
                                      Icons.camera_alt_outlined,
                                      color: AppColors.textSecondary,
                                      size: 20,
                                    ),
                                  ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 14,
                            ),
                            border: const OutlineInputBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(AppRadii.control),
                              ),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: const BorderRadius.all(
                                Radius.circular(AppRadii.control),
                              ),
                              borderSide: BorderSide(color: AppColors.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: const BorderRadius.all(
                                Radius.circular(AppRadii.control),
                              ),
                              borderSide: BorderSide(
                                color: AppColors.borderFocused,
                                width: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: _homeSectionGap),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Populer:',
                                style: AppTypography.cardTitle.copyWith(
                                  fontSize: 13,
                                  color: AppColors.textSecondaryHighContrast,
                                ),
                              ),
                              const SizedBox(width: _homeItemGap),
                              _buildTrendingChip('Smartphone'),
                              _buildTrendingChip('Hoodie'),
                              _buildTrendingChip('Smartwatch'),
                              _buildTrendingChip('Headphones'),
                              _buildTrendingChip('Kaos'),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: _homeSectionGap),
                      _buildPromoCarousel(),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(child: _buildHomeShortcuts()),
              if (_photoSearchPath != null || _isSearchingByPhoto)
                SliverToBoxAdapter(child: _buildPhotoSearchStatus()),
              SliverToBoxAdapter(
                child: _buildUnifiedCategoryBar(_selectedCategory, (val) {
                  setState(() {
                    _selectedCategory = val;
                    _selectedProductBadge = null;
                  });
                }),
              ),
              SliverToBoxAdapter(child: _buildHomeProductToolbar(list.length)),
              if (list.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyStateView(
                    icon: Icons.search_off_rounded,
                    title: _photoSearchProductIds != null
                        ? 'Produk mirip belum ditemukan'
                        : 'Produk tidak ditemukan',
                    message: _photoSearchProductIds != null
                        ? 'Pencarian foto lokal belum menemukan kecocokan. Coba foto dengan produk lebih jelas.'
                        : _searchQuery.trim().isNotEmpty
                        ? 'Periksa kata kunci atau reset pencarian dan filter untuk melihat produk.'
                        : 'Coba ubah kategori atau hapus filter yang dipilih.',
                    actionLabel: 'Hapus filter',
                    onAction: _resetHomeSearchAndFilters,
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    _homePageInset,
                    _homeSectionGap,
                    _homePageInset,
                    _homePageInset,
                  ),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.crossAxisExtent <= 0) {
                        return const SliverToBoxAdapter(
                          child: SizedBox.shrink(),
                        );
                      }

                      final crossAxisCount =
                          (constraints.crossAxisExtent /
                                  (_homeMaxProductCardExtent + _homeGridGap))
                              .ceil();
                      final rowCount =
                          (list.length + crossAxisCount - 1) ~/ crossAxisCount;

                      return SliverList(
                        delegate: SliverChildBuilderDelegate((
                          context,
                          rowIndex,
                        ) {
                          final rowStartIndex = rowIndex * crossAxisCount;
                          final rowEndIndex =
                              rowStartIndex + crossAxisCount < list.length
                              ? rowStartIndex + crossAxisCount
                              : list.length;
                          final rowChildren = <Widget>[];

                          for (
                            var productIndex = rowStartIndex;
                            productIndex < rowEndIndex;
                            productIndex++
                          ) {
                            if (productIndex > rowStartIndex) {
                              rowChildren.add(
                                const SizedBox(width: _homeGridGap),
                              );
                            }

                            final product = list[productIndex];
                            rowChildren.add(
                              Expanded(
                                child: ProductCardGrid(
                                  product: product,
                                  heroTag: _currentNavIndex == 0
                                      ? 'product-image-${product.id}'
                                      : null,
                                  isRecentlyViewed: _recentProductIds.contains(
                                    product.id,
                                  ),
                                  onAddToCart: () {
                                    final defaultLine = _defaultCartLine(
                                      product,
                                    );
                                    final wasAdded = _addToCart(
                                      product.id,
                                      1,
                                      defaultLine.size,
                                      defaultLine.color,
                                    );
                                    if (!wasAdded) return false;
                                    _showSnackBar(
                                      '${product.name} ditambah ke keranjang',
                                    );
                                    return true;
                                  },
                                  onTap: () => _openProductDetail(product),
                                ),
                              ),
                            );
                          }

                          return Padding(
                            padding: EdgeInsets.only(
                              bottom: rowIndex < rowCount - 1
                                  ? _homeGridGap
                                  : 0,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: rowChildren,
                            ),
                          );
                        }, childCount: rowCount),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCommerceEmptyState({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return EmptyStateView(
      icon: icon,
      title: title,
      message: message,
      showIcon: false,
    );
  }

  Widget _buildFavoriteView() {
    final filteredFavs = _favoriteProducts;

    return Column(
      children: [
        Expanded(
          child: filteredFavs.isEmpty
              ? _buildCommerceEmptyState(
                  icon: Icons.favorite_border_rounded,
                  title: 'Belum ada produk favorit',
                  message:
                      'Ketuk ikon hati pada produk untuk menyimpannya di sini.',
                )
              : ListView.builder(
                  key: const ValueKey('favorite-items-list'),
                  padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
                  itemCount: filteredFavs.length,
                  itemBuilder: (context, index) {
                    final product = filteredFavs[index];
                    final isCartAdded = _cartAddedAnimIds.contains(product.id);
                    final isFav = _isProductFavorite(product.id);

                    return StandardTapTarget(
                      onTap: () => _openProductDetail(product),
                      borderRadius: BorderRadius.circular(AppRadii.card),
                      child: Padding(
                        key: ValueKey('favorite-item-spacing-${product.id}'),
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Ink(
                          key: ValueKey('favorite-item-${product.id}'),
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                          decoration: BoxDecoration(
                            color: AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(AppRadii.card),
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  AppRadii.control,
                                ),
                                child: SizedBox(
                                  width: 80,
                                  height: 80,
                                  child: ProductImageView(
                                    imageAsset: product.imageAsset,
                                    semanticLabel:
                                        '${product.name}, foto produk',
                                    category: product.category,
                                    width: 80,
                                    height: 80,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      product.category.toUpperCase(),
                                      style: AppTypography.subtitle.copyWith(
                                        color:
                                            AppColors.textSecondaryHighContrast,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      product.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.cardTitle.copyWith(
                                        color: AppColors.textPrimary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      product.formattedPrice,
                                      style: AppTypography.priceTag.copyWith(
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    ProductRatingSummary(
                                      product: product,
                                      starColor: AppColors.ratingStar,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  IconButton(
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints.tightFor(
                                      width: 48,
                                      height: 48,
                                    ),
                                    icon: AnimatedSwitcher(
                                      duration: AppMotion.duration(
                                        context,
                                        AppMotion.favoriteInteraction,
                                      ),
                                      switchInCurve: AppMotion.stateChangeCurve,
                                      switchOutCurve:
                                          AppMotion.stateChangeCurve,
                                      transitionBuilder:
                                          AppMotion.favoriteTransition,
                                      child: Icon(
                                        isFav
                                            ? Icons.favorite_rounded
                                            : Icons.favorite_border_rounded,
                                        key: ValueKey(isFav),
                                        color: AppColors.primary,
                                        size: 20,
                                      ),
                                    ),
                                    onPressed: () =>
                                        _toggleFavorite(product.id),
                                    tooltip: 'Hapus dari Favorit',
                                  ),
                                  IconButton(
                                    key: ValueKey(
                                      'favorite-add-to-cart-${product.id}',
                                    ),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints.tightFor(
                                      width: 48,
                                      height: 48,
                                    ),
                                    icon: AnimatedSwitcher(
                                      duration: AppMotion.duration(
                                        context,
                                        AppMotion.cartFeedback,
                                      ),
                                      switchInCurve: AppMotion.stateChangeCurve,
                                      switchOutCurve:
                                          AppMotion.stateChangeCurve,
                                      transitionBuilder:
                                          AppMotion.iconTransition,
                                      child: Icon(
                                        isCartAdded
                                            ? Icons.check_circle_rounded
                                            : Icons.add_shopping_cart_rounded,
                                        key: ValueKey(isCartAdded),
                                        color: isCartAdded
                                            ? AppColors.successText
                                            : AppColors.textSecondary,
                                        size: 20,
                                      ),
                                    ),
                                    onPressed: () =>
                                        _addFavoriteProductToCart(product),
                                    tooltip: 'Tambah ke Keranjang',
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCartQuantityControl(
    Product product,
    CartLine line,
    int quantity,
    double surfaceHeight,
  ) {
    final widgetKey = _cartLineWidgetKey(product, line);
    return Material(
      key: ValueKey('cart-quantity-control-$widgetKey'),
      color: AppColors.inputSurface,
      animationDuration: AppMotion.duration(context, AppMotion.colorTransition),
      borderRadius: BorderRadius.circular(AppRadii.pill),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Center(
              child: Container(
                key: ValueKey('cart-quantity-control-surface-$widgetKey'),
                height: surfaceHeight,
                decoration: BoxDecoration(
                  color: AppColors.inputSurface,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: ValueKey('cart-item-decrease-$widgetKey'),
                tooltip: 'Kurangi jumlah ${product.name}',
                constraints: const BoxConstraints.tightFor(
                  width: AppSpacing.compactTapTarget,
                  height: AppSpacing.compactTapTarget,
                ),
                visualDensity: const VisualDensity(
                  horizontal: -2,
                  vertical: -2,
                ),
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(AppSpacing.compactTapTarget),
                  maximumSize: const Size.square(AppSpacing.compactTapTarget),
                  fixedSize: const Size.square(AppSpacing.compactTapTarget),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: const VisualDensity(
                    horizontal: -2,
                    vertical: -2,
                  ),
                ),
                onPressed: quantity > 1
                    ? () => _updateCartQuantity(line, -1)
                    : null,
                icon: const Icon(Icons.remove_rounded, size: 16),
              ),
              Container(
                key: ValueKey('cart-quantity-divider-before-$widgetKey'),
                width: 1,
                height: 20,
                color: AppColors.border.withValues(alpha: 0.65),
              ),
              const SizedBox(width: 1),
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
                    '$quantity',
                    key: ValueKey('cart-quantity-$widgetKey-$quantity'),
                    textAlign: TextAlign.center,
                    style: AppTypography.authFieldLabel.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 1),
              Container(
                key: ValueKey('cart-quantity-divider-after-$widgetKey'),
                width: 1,
                height: 20,
                color: AppColors.border.withValues(alpha: 0.65),
              ),
              IconButton(
                key: ValueKey('cart-item-increase-$widgetKey'),
                tooltip: 'Tambah jumlah ${product.name}',
                constraints: const BoxConstraints.tightFor(
                  width: AppSpacing.compactTapTarget,
                  height: AppSpacing.compactTapTarget,
                ),
                visualDensity: const VisualDensity(
                  horizontal: -2,
                  vertical: -2,
                ),
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(AppSpacing.compactTapTarget),
                  maximumSize: const Size.square(AppSpacing.compactTapTarget),
                  fixedSize: const Size.square(AppSpacing.compactTapTarget),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: const VisualDensity(
                    horizontal: -2,
                    vertical: -2,
                  ),
                ),
                onPressed: _canIncreaseCartLine(line)
                    ? () => _updateCartQuantity(line, 1)
                    : null,
                icon: Icon(
                  Icons.add_rounded,
                  color: AppColors.primaryText,
                  size: 16,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCartItemCard(
    Product product,
    CartLine line,
    int quantity,
    bool isSelected,
  ) {
    const productImageSize = 88.0;
    const imageDetailsGap = 10.0;
    const variantCardHeight = 22.0;
    const quantitySurfaceHeight = 27.0;
    final widgetKey = _cartLineWidgetKey(product, line);
    final originalPrice = product.formattedOriginalPrice;
    final discountPercentage = product.discountPercentage;
    final hasDiscount =
        originalPrice != null &&
        discountPercentage != null &&
        product.originalPrice! > product.price;
    final defaultLine = _defaultCartLine(product);
    final selectedSize = line.size.isEmpty ? defaultLine.size : line.size;
    final selectedColor = line.color.isEmpty ? defaultLine.color : line.color;
    final availableStock = _availableStock(
      product.id,
      initialStock: product.initialStock,
      size: selectedSize,
      color: selectedColor,
    );
    final fullStockLabel = 'Stok tersisa $availableStock unit';
    final quantityControl = _buildCartQuantityControl(
      product,
      line,
      quantity,
      quantitySurfaceHeight,
    );
    final selectionCheckbox = SizedBox(
      width: AppSpacing.compactTapTarget,
      height: AppSpacing.compactTapTarget,
      child: Material(
        color: AppColors.cardSurface,
        shape: const CircleBorder(),
        child: Semantics(
          key: ValueKey('cart-item-checkbox-semantics-$widgetKey'),
          label: 'Pilih ${product.name} $selectedSize $selectedColor',
          child: Checkbox(
            key: ValueKey('cart-item-checkbox-$widgetKey'),
            value: isSelected,
            activeColor: AppColors.primary,
            fillColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return AppColors.primary;
              }
              return null;
            }),
            checkColor: AppColors.primaryForeground,
            overlayColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.pressed)) {
                return AppColors.textPrimary.withValues(alpha: 0.06);
              }
              return Colors.transparent;
            }),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: (value) {
              setState(() {
                final selectedLines = _isEditingCart
                    ? _cartEditSelected
                    : _cartItemChecked;
                if (value == true) {
                  selectedLines.add(line);
                } else {
                  selectedLines.remove(line);
                }
              });
            },
          ),
        ),
      ),
    );

    return Container(
      key: ValueKey('cart-item-$widgetKey'),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  key: ValueKey('cart-item-image-$widgetKey'),
                  borderRadius: BorderRadius.circular(AppRadii.control),
                  child: SizedBox(
                    width: productImageSize,
                    height: productImageSize,
                    child: ProductImageView(
                      imageAsset: product.imageAsset,
                      semanticLabel: '${product.name}, foto produk',
                      category: product.category,
                      width: productImageSize,
                      height: productImageSize,
                    ),
                  ),
                ),
                const SizedBox(width: imageDetailsGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(
                                right: AppSpacing.compactTapTarget + 4,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    product.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.cardTitle.copyWith(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Tooltip(
                                    message:
                                        'Ukuran $selectedSize • Warna $selectedColor',
                                    child: Material(
                                      key: ValueKey(
                                        'cart-variant-card-$widgetKey',
                                      ),
                                      color: AppColors.inputSurface,
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.badge,
                                      ),
                                      child: SizedBox(
                                        height: variantCardHeight,
                                        child: InkWell(
                                          key: ValueKey(
                                            'cart-variant-selector-$widgetKey',
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            AppRadii.badge,
                                          ),
                                          onTap: () => _editCartItemVariant(
                                            product,
                                            line,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.center,
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    'Ukuran $selectedSize • Warna $selectedColor',
                                                    key: ValueKey(
                                                      'cart-variant-$widgetKey',
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color:
                                                          AppColors.textPrimary,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                Icon(
                                                  Icons
                                                      .keyboard_arrow_down_rounded,
                                                  color: AppColors.primaryText,
                                                  size: 16,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Positioned(
                              top: 0,
                              right: -11,
                              child: selectionCheckbox,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        product.formattedPrice,
                        style: AppTypography.priceTag.copyWith(fontSize: 14),
                      ),
                      if (hasDiscount) ...[
                        const SizedBox(height: 1),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 2,
                          children: [
                            StrikethroughPriceText(
                              text: originalPrice,
                              style: AppTypography.subtitle.copyWith(
                                color: AppColors.textSecondaryHighContrast,
                                fontSize: 11,
                              ),
                              lineColor: AppColors.textSecondaryHighContrast,
                              lineThickness: 1.0,
                            ),
                            Container(
                              key: ValueKey('cart-discount-badge-$widgetKey'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.discountYellow.withValues(
                                  alpha: 0.18,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'Hemat $discountPercentage%',
                                style: const TextStyle(
                                  color: AppColors.discountYellow,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 1),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final stockLabel = constraints.maxWidth < 100
                                    ? 'Stok $availableStock'
                                    : fullStockLabel;
                                return Semantics(
                                  label: fullStockLabel,
                                  child: Text(
                                    stockLabel,
                                    key: ValueKey('cart-stock-$widgetKey'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color:
                                          AppColors.textSecondaryHighContrast,
                                      fontSize: 13,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 4),
                          quantityControl,
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCartCheckoutDetails(List<MapEntry<CartLine, int>> lines) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        key: const ValueKey('cart-checkout-details'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.inputSurface,
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Rincian produk terpilih',
              style: AppTypography.authFieldLabel.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            if (lines.isEmpty)
              Text(
                'Pilih produk untuk melihat rincian.',
                style: AppTypography.authSecondary.copyWith(
                  color: AppColors.textSecondaryHighContrast,
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 128),
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const ClampingScrollPhysics(),
                  itemCount: lines.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final entry = lines[index];
                    final product = _catalogProducts.firstWhere(
                      (product) => product.id == entry.key.productId,
                    );
                    return Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${entry.value} × ${product.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.authSecondary.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatRupiah(product.price * entry.value),
                          style: AppTypography.authSecondary.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Divider(height: 1, color: AppColors.border),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Subtotal produk',
                    style: AppTypography.authSecondary.copyWith(
                      color: AppColors.textSecondaryHighContrast,
                    ),
                  ),
                ),
                Text(
                  _formatRupiah(_cartTotalPrice),
                  style: AppTypography.priceTag,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Ongkir dan voucher dihitung saat checkout.',
              style: AppTypography.authSecondary.copyWith(
                color: AppColors.textSecondaryHighContrast,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCartView() {
    final filteredCart = _cartProducts;
    final selectedEditLineCount = _cartEditSelected
        .where(_cartItemQuantities.containsKey)
        .length;
    final selectedCheckoutLines = filteredCart
        .where((entry) => _cartItemChecked.contains(entry.key))
        .toList();
    final selectedCheckoutLineCount = selectedCheckoutLines.length;

    return Column(
      children: [
        if (widget.isGuest && filteredCart.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Material(
              key: const ValueKey('cart-guest-sign-in-card'),
              color: AppColors.cardSurface,
              animationDuration: AppMotion.duration(
                context,
                AppMotion.colorTransition,
              ),
              borderRadius: BorderRadius.circular(AppRadii.card),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.account_circle_outlined,
                      color: AppColors.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Keranjang tamu',
                            style: AppTypography.authFieldLabel.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Tersimpan di perangkat ini',
                            style: AppTypography.authSecondary.copyWith(
                              color: AppColors.textSecondaryHighContrast,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primaryText,
                        overlayColor: AppColors.textPrimary.withValues(
                          alpha: 0.6,
                        ),
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadii.control),
                        ),
                      ),
                      onPressed: () => _openAuthGate(),
                      child: const Text(
                        'Masuk',
                        style: AppTypography.authButtonLabel,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          child: filteredCart.isEmpty
              ? _buildCommerceEmptyState(
                  icon: Icons.shopping_bag_outlined,
                  title: 'Keranjang Anda masih kosong',
                  message: 'Produk yang ditambahkan akan muncul di sini.',
                )
              : ListView.builder(
                  key: const ValueKey('cart-items-list'),
                  padding: const EdgeInsets.fromLTRB(0, 0, 0, 12),
                  itemCount: filteredCart.length,
                  itemBuilder: (context, index) {
                    final entry = filteredCart[index];
                    final line = entry.key;
                    final product = _catalogProducts.firstWhere(
                      (product) => product.id == line.productId,
                    );
                    final qty = entry.value;
                    final isChecked =
                        (_isEditingCart ? _cartEditSelected : _cartItemChecked)
                            .contains(line);

                    return _buildCartItemCard(product, line, qty, isChecked);
                  },
                ),
        ),
        if (filteredCart.isNotEmpty)
          Container(
            key: const ValueKey('cart-footer'),
            decoration: BoxDecoration(
              color: AppColors.cardSurface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: _isEditingCart
                ? LayoutBuilder(
                    builder: (context, constraints) {
                      final isCompact = constraints.maxWidth < 360;
                      final selectAllControl = Transform.translate(
                        offset: const Offset(-7, 0),
                        child: Semantics(
                          key: const ValueKey('cart-select-all-semantics'),
                          label: 'Pilih semua produk',
                          child: Checkbox(
                            key: const ValueKey('cart-select-all'),
                            value: selectedEditLineCount == 0
                                ? false
                                : selectedEditLineCount == filteredCart.length,
                            tristate: true,
                            activeColor: AppColors.primary,
                            fillColor: WidgetStateProperty.resolveWith((
                              states,
                            ) {
                              if (states.contains(WidgetState.selected)) {
                                return AppColors.primary;
                              }
                              return null;
                            }),
                            checkColor: AppColors.primaryForeground,
                            overlayColor: WidgetStateProperty.resolveWith((
                              states,
                            ) {
                              if (states.contains(WidgetState.pressed)) {
                                return AppColors.textPrimary.withValues(
                                  alpha: 0.06,
                                );
                              }
                              return Colors.transparent;
                            }),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            onChanged: (_) => _toggleCartEditSelectAll(),
                          ),
                        ),
                      );
                      final selectedCount = Text(
                        '$selectedEditLineCount produk dipilih',
                        maxLines: isCompact ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.authSecondary.copyWith(
                          color: AppColors.textSecondaryHighContrast,
                        ),
                      );
                      final actionButtons = Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            key: const ValueKey('cart-move-to-favorites'),
                            onPressed: selectedEditLineCount == 0
                                ? null
                                : _moveSelectedCartItemsToFavorites,
                            style: TextButton.styleFrom(
                              animationDuration: Duration.zero,
                              backgroundColor: AppColors.inputSurface,
                              foregroundColor: AppColors.primaryText,
                              fixedSize: const Size(100, 48),
                              minimumSize: const Size(0, 48),
                              overlayColor: Colors.transparent,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              splashFactory: NoSplash.splashFactory,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadii.control,
                                ),
                              ),
                            ),
                            child: const Text(
                              'Ke Favorit',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          TextButton(
                            key: const ValueKey('cart-delete-selected'),
                            onPressed: selectedEditLineCount == 0
                                ? null
                                : selectedEditLineCount == filteredCart.length
                                ? _confirmDeleteAllCartItems
                                : _deleteSelectedCartItems,
                            style: TextButton.styleFrom(
                              animationDuration: Duration.zero,
                              backgroundColor: AppColors.inputSurface,
                              foregroundColor: AppColors.logoutText,
                              fixedSize: const Size(64, 48),
                              minimumSize: const Size(0, 48),
                              overlayColor: Colors.transparent,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              splashFactory: NoSplash.splashFactory,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadii.control,
                                ),
                              ),
                            ),
                            child: const Text(
                              'Hapus',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      );

                      if (isCompact) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                selectAllControl,
                                const SizedBox(width: 4),
                                Expanded(child: selectedCount),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: actionButtons,
                            ),
                          ],
                        );
                      }

                      return Row(
                        key: const ValueKey('cart-selection-toolbar'),
                        children: [
                          selectAllControl,
                          const SizedBox(width: 4),
                          Expanded(child: selectedCount),
                          const SizedBox(width: 4),
                          actionButtons,
                        ],
                      );
                    },
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isCartCheckoutDetailsExpanded)
                        _buildCartCheckoutDetails(selectedCheckoutLines),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isCompact = constraints.maxWidth < 360;
                          final selectAllControl = SizedBox(
                            width: 112,
                            child: Row(
                              children: [
                                Transform.translate(
                                  offset: const Offset(-12, 0),
                                  child: Semantics(
                                    key: const ValueKey(
                                      'cart-checkout-select-all-semantics',
                                    ),
                                    label: 'Pilih semua produk',
                                    child: SizedBox(
                                      key: const ValueKey(
                                        'cart-checkout-select-all-control',
                                      ),
                                      width: AppSpacing.compactTapTarget,
                                      height: AppSpacing.compactTapTarget,
                                      child: Checkbox(
                                        key: const ValueKey(
                                          'cart-checkout-select-all',
                                        ),
                                        value: selectedCheckoutLineCount == 0
                                            ? false
                                            : selectedCheckoutLineCount ==
                                                  filteredCart.length,
                                        tristate: true,
                                        activeColor: AppColors.primary,
                                        fillColor:
                                            WidgetStateProperty.resolveWith((
                                              states,
                                            ) {
                                              if (states.contains(
                                                WidgetState.selected,
                                              )) {
                                                return AppColors.primary;
                                              }
                                              return null;
                                            }),
                                        checkColor: AppColors.primaryForeground,
                                        visualDensity: VisualDensity.compact,
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        onChanged: (_) =>
                                            _toggleCartCheckoutSelectAll(),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    'Pilih semua',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.authSecondary.copyWith(
                                      color:
                                          AppColors.textSecondaryHighContrast,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                          final subtotalAndDetails = SizedBox(
                            width: 132,
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 100,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Subtotal produk',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.authSecondary
                                            .copyWith(
                                              fontSize: 13,
                                              color: AppColors
                                                  .textSecondaryHighContrast,
                                            ),
                                      ),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerRight,
                                        child: Text(
                                          _formatRupiah(_cartTotalPrice),
                                          key: const ValueKey(
                                            'cart-subtotal-price',
                                          ),
                                          style: AppTypography.priceTag,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  key: const ValueKey(
                                    'cart-checkout-details-toggle',
                                  ),
                                  tooltip: _isCartCheckoutDetailsExpanded
                                      ? 'Tutup detail checkout'
                                      : 'Buka detail checkout',
                                  onPressed: () {
                                    setState(() {
                                      _isCartCheckoutDetailsExpanded =
                                          !_isCartCheckoutDetailsExpanded;
                                    });
                                  },
                                  constraints: const BoxConstraints.tightFor(
                                    width: 32,
                                    height: 32,
                                  ),
                                  style: IconButton.styleFrom(
                                    animationDuration: Duration.zero,
                                    padding: EdgeInsets.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    overlayColor: Colors.transparent,
                                  ),
                                  icon: Icon(
                                    _isCartCheckoutDetailsExpanded
                                        ? Icons.keyboard_arrow_up_rounded
                                        : Icons.keyboard_arrow_down_rounded,
                                    color: AppColors.textSecondaryHighContrast,
                                    size: 22,
                                  ),
                                ),
                              ],
                            ),
                          );
                          final checkoutButton = SizedBox(
                            width: isCompact ? double.infinity : 116,
                            height: 48,
                            child: ElevatedButton(
                              key: const ValueKey('cart-checkout-button'),
                              onPressed:
                                  widget.isGuest ||
                                      selectedCheckoutLineCount == 0
                                  ? null
                                  : _openCheckoutModal,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryActionSurface,
                                foregroundColor: AppColors.primaryForeground,
                                overlayColor: AppColors.textPrimary.withValues(
                                  alpha: 0.6,
                                ),
                                disabledBackgroundColor: AppColors.inputSurface,
                                disabledForegroundColor:
                                    AppColors.textSecondary,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.control,
                                  ),
                                ),
                              ),
                              child: selectedCheckoutLineCount == 0
                                  ? const Text('Pilih produk')
                                  : Text(
                                      'Checkout ($selectedCheckoutLineCount)',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                            ),
                          );

                          if (isCompact) {
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    selectAllControl,
                                    Expanded(
                                      child: Align(
                                        alignment: Alignment.centerRight,
                                        child: subtotalAndDetails,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                checkoutButton,
                              ],
                            );
                          }

                          return Row(
                            children: [
                              selectAllControl,
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: subtotalAndDetails,
                                ),
                              ),
                              const SizedBox(width: 8),
                              checkoutButton,
                            ],
                          );
                        },
                      ),
                    ],
                  ),
          ),
      ],
    );
  }

  Widget _buildProfileSection({
    required String title,
    required List<Widget> children,
    Widget? trailing,
    bool compact = false,
    bool surface = false,
    bool tightHeading = false,
  }) {
    return Container(
      key: ValueKey('profile-section-$title'),
      decoration: surface
          ? BoxDecoration(
              color: AppColors.cardSurface,
              borderRadius: BorderRadius.circular(AppRadii.card),
            )
          : null,
      child: Material(
        type: MaterialType.transparency,
        animationDuration: AppMotion.duration(
          context,
          AppMotion.colorTransition,
        ),
        shape: surface
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.card),
              )
            : null,
        clipBehavior: surface ? Clip.antiAlias : Clip.none,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                tightHeading ? (compact ? 6 : 8) : (compact ? 8 : 10),
                16,
                tightHeading ? 0 : 4,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: AppTypography.sectionTitle.copyWith(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildProfileOption({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool compact = false,
  }) {
    return KeyedSubtree(
      key: ValueKey('profile-option-${Theme.of(context).brightness}-$title'),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        horizontalTitleGap: 12,
        minLeadingWidth: 32,
        minVerticalPadding: compact ? 0 : 2,
        dense: compact,
        visualDensity: compact
            ? const VisualDensity(vertical: -2)
            : const VisualDensity(vertical: -1),
        leading: Icon(icon, color: AppColors.textSecondary, size: 20),
        title: Text(title, style: AppTypography.bodyRegular),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: AppColors.textMuted,
          size: 20,
        ),
        onTap: onTap,
      ),
    );
  }

  Widget _buildProfileView() {
    if (widget.isGuest) {
      return LayoutBuilder(
        builder: (context, constraints) => ScrollConfiguration(
          behavior: const _ProfileScrollBehavior(),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            child: SizedBox(
              height: constraints.maxHeight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Container(
                  key: const ValueKey('profile-guest-card'),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.cardSurface,
                    borderRadius: BorderRadius.circular(AppRadii.featuredCard),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          KeyedSubtree(
                            key: ValueKey(Theme.of(context).brightness),
                            child: CircleAvatar(
                              radius: 24,
                              backgroundColor: AppColors.inputSurface,
                              child: Icon(
                                Icons.person_outline_rounded,
                                color: AppColors.textSecondary,
                                size: 24,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Profil TokoKita',
                                  style: AppTypography.sectionTitle,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Masuk untuk mengelola akun',
                                  style: AppTypography.authSecondary,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Lihat pesanan, simpan alamat, dan lanjutkan belanja dari satu akun.',
                        style: AppTypography.bodyRegular.copyWith(
                          color: AppColors.textSecondaryHighContrast,
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: () => _openAuthGate(),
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
                          child: const Text('Masuk atau daftar'),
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

    final displayName = _profileName.trim().isEmpty
        ? 'Pengguna'
        : _profileName.trim();
    final ImageProvider<Object>? profileImage = _profileImageUrl != null
        ? NetworkImage(_profileImageUrl!)
        : null;
    final orderStatuses = [
      {
        'label': 'Belum dibayar',
        'icon': Icons.account_balance_wallet_outlined,
        'filterKey': 'Belum dibayar',
        'count': _orderCountByStatus('Belum Bayar'),
      },
      {
        'label': 'Dikemas',
        'icon': Icons.inventory_2_outlined,
        'filterKey': 'Dikemas',
        'count': _orderCountByStatus('Dikemas'),
      },
      {
        'label': 'Dikirim',
        'icon': Icons.local_shipping_outlined,
        'filterKey': 'Dikirim',
        'count': _orderCountByStatus('Dikirim'),
      },
      {
        'label': 'Selesai',
        'icon': Icons.check_circle_outline_rounded,
        'filterKey': 'Selesai',
        'count': _orderCountByStatus('Selesai'),
      },
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 580;
        return ScrollConfiguration(
          behavior: const _ProfileScrollBehavior(),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            child: SizedBox(
              height: constraints.maxHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Material(
                      key: const ValueKey('profile-identity-card'),
                      color: AppColors.cardSurface,
                      animationDuration: AppMotion.duration(
                        context,
                        AppMotion.colorTransition,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadii.card),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: compact ? 8 : 10,
                        ),
                        child: Row(
                          children: [
                            Tooltip(
                              message: 'Ubah foto profil',
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  KeyedSubtree(
                                    key: ValueKey(Theme.of(context).brightness),
                                    child: CircleAvatar(
                                      radius: compact ? 22 : 24,
                                      backgroundColor: AppColors.accentSoft,
                                      backgroundImage: profileImage,
                                      child: profileImage != null
                                          ? null
                                          : Text(
                                              displayName[0].toUpperCase(),
                                              style: AppTypography.sectionTitle
                                                  .copyWith(
                                                    color:
                                                        AppColors.primaryText,
                                                  ),
                                            ),
                                    ),
                                  ),
                                  Positioned(
                                    right: -2,
                                    bottom: -2,
                                    child: Container(
                                      width: 20,
                                      height: 20,
                                      decoration: BoxDecoration(
                                        color: AppColors.primaryActionSurface,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: AppColors.cardSurface,
                                          width: 1,
                                        ),
                                      ),
                                      child: Icon(
                                        Icons.camera_alt_outlined,
                                        color: AppColors.primaryForeground,
                                        size: 11,
                                      ),
                                    ),
                                  ),
                                  Positioned.fill(
                                    child: Material(
                                      type: MaterialType.transparency,
                                      child: InkWell(
                                        onTap: _openProfilePhotoPicker,
                                        customBorder: const CircleBorder(),
                                        child: const SizedBox.expand(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.sectionTitle,
                                  ),
                                  if (_profileEmail.trim().isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      _profileEmail,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.authSecondary,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: 'Pengaturan akun',
                              onPressed: _openAccountSettingsSheet,
                              constraints: const BoxConstraints.tightFor(
                                width: 48,
                                height: 48,
                              ),
                              padding: EdgeInsets.zero,
                              icon: Icon(
                                Icons.edit_outlined,
                                color: AppColors.textSecondary,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildProfileSection(
                      title: 'Pesanan saya',
                      compact: compact,
                      surface: true,
                      tightHeading: true,
                      trailing: TextButton(
                        onPressed: _openOrderHistorySheet,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.primaryText,
                          minimumSize: Size(
                            48,
                            compact
                                ? AppSpacing.compactCtaHeight
                                : AppSpacing.ctaHeight,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Riwayat',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(width: 2),
                            Icon(Icons.chevron_right_rounded, size: 16),
                          ],
                        ),
                      ),
                      children: [
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            10,
                            0,
                            10,
                            compact ? 4 : 6,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: orderStatuses.map((status) {
                              final count = status['count'] as int;
                              final filterKey = status['filterKey'] as String;
                              final label = status['label'] as String;

                              return Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  child: InkWell(
                                    onTap: () {
                                      if (isFirebaseConfigured &&
                                          !_hasAuthenticatedBackend) {
                                        _openAuthGate(
                                          message: 'Masuk untuk melihat riwayat dan status pesanan Anda.',
                                        );
                                        return;
                                      }
                                      Navigator.push<void>(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (context) =>
                                              OrderHistoryScreen(
                                                accountScope: _accountScope,
                                                initialFilter: filterKey,
                                                onOrderPaid:
                                                    _handlePaidOrderCartCleanup,
                                                onAddressChange:
                                                    _openAddressManagement,
                                              ),
                                        ),
                                      ).then((_) {
                                        if (mounted) setState(() {});
                                      });
                                    },
                                    borderRadius: BorderRadius.circular(
                                      AppRadii.control,
                                    ),
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        vertical: compact ? 2 : 3,
                                      ),
                                      child: Column(
                                        children: [
                                          Stack(
                                            clipBehavior: Clip.none,
                                            children: [
                                              Icon(
                                                status['icon'] as IconData,
                                                color: AppColors.textSecondary,
                                                size: compact ? 20 : 22,
                                              ),
                                              if (count > 0)
                                                Positioned(
                                                  right: -4,
                                                  top: -3,
                                                  child: Container(
                                                    constraints:
                                                        const BoxConstraints(
                                                          minWidth: 16,
                                                          minHeight: 16,
                                                        ),
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 4,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: AppColors
                                                          .primaryActionSurface,
                                                      shape: BoxShape.circle,
                                                    ),
                                                    alignment: Alignment.center,
                                                    child: Text(
                                                      '$count',
                                                      style: TextStyle(
                                                        color: AppColors
                                                            .primaryForeground,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        height: 1,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          SizedBox(height: compact ? 3 : 4),
                                          SizedBox(
                                            height: compact ? 26 : 28,
                                            child: Center(
                                              child: Text(
                                                label,
                                                maxLines: 2,
                                                textAlign: TextAlign.center,
                                                style: AppTypography.cardTitle
                                                    .copyWith(
                                                      color:
                                                          AppColors.textPrimary,
                                                      height: 1.15,
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildProfileSection(
                      title: 'Akun',
                      compact: compact,
                      surface: true,
                      children: [
                        _buildProfileOption(
                          icon: Icons.location_on_outlined,
                          title: 'Alamat Pengiriman',
                          onTap: _openAddressSheet,
                          compact: compact,
                        ),
                        Divider(
                          height: 1,
                          indent: 56,
                          endIndent: 16,
                          color: AppColors.border,
                        ),
                        _buildProfileOption(
                          icon: Icons.payment_outlined,
                          title: 'Metode Pembayaran',
                          onTap: _openPaymentMethodsSheet,
                          compact: compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildProfileSection(
                      title: 'Bantuan',
                      compact: compact,
                      surface: true,
                      children: [
                        _buildProfileOption(
                          icon: Icons.notifications_outlined,
                          title: 'Notifikasi',
                          onTap: _openNotificationSheet,
                          compact: compact,
                        ),
                        Divider(
                          height: 1,
                          indent: 56,
                          endIndent: 16,
                          color: AppColors.border,
                        ),
                        _buildProfileOption(
                          icon: Icons.headset_mic_outlined,
                          title: 'Pusat Bantuan',
                          onTap: _openHelpCenterSheet,
                          compact: compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton.icon(
                        key: const ValueKey('profile-logout-button'),
                        onPressed: _confirmLogout,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.logoutText,
                          overlayColor: AppColors.textPrimary.withValues(
                            alpha: 0.6,
                          ),
                          minimumSize: const Size(64, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                        ),
                        icon: Icon(
                          Icons.logout_rounded,
                          color: AppColors.logoutText,
                          size: 20,
                        ),
                        label: Text(
                          'Keluar Akun',
                          style: AppTypography.bodyRegular.copyWith(
                            color: AppColors.logoutText,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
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

  void _confirmLogout() {
    showDialog<void>(
      context: context,
      animationStyle: AppMotion.dialogAnimation(context),
      builder: (BuildContext dialogContext) {
        return AppMotion.dialogScaleTransition(
          AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.modal),
            ),
            elevation: 0,
            backgroundColor: AppColors.cardSurface,
            title: Text(
              'Keluar Akun',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: Text(
              'Anda yakin ingin keluar dari akun?',
              style: TextStyle(
                color: AppColors.textSecondaryHighContrast,
                fontSize: 14,
              ),
            ),
            actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                ),
                child: Text(
                  'Batal',
                  style: TextStyle(
                    color: AppColors.textSecondaryHighContrast,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  unawaited(_endLocalSession());
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.logoutRed,
                  foregroundColor: AppColors.logoutForeground,
                  elevation: 0,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                ),
                child: const Text(
                  'Keluar',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _endLocalSession() async {
    try {
      await PushNotificationService.removeToken();
      await firebaseClient.auth.signOut();
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute<void>(builder: (context) => const WelcomeScreen()),
        (route) => false,
      );
    } on AuthException {
      if (!mounted) return;
      _showSnackBar('Gagal keluar dari akun. Coba lagi.');
    }
  }

  Future<void> _setDarkMode(bool enabled) async {
    final saved = await AppThemeController.instance.setDarkMode(enabled);
    if (!mounted) return;
    if (!saved) {
      AppMotion.showSnackBar(
        context,
        const SnackBar(content: Text('Pengaturan tema gagal disimpan.')),
      );
      return;
    }
    setState(() {});
  }

  static String _formatRupiah(int value) {
    final valStr = value.toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${valStr.replaceAllMapped(reg, (m) => '${m[1]}.')}';
  }
}

class _PromoBurstPainter extends CustomPainter {
  const _PromoBurstPainter(this.accentColor);

  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.78, size.height * 0.15);
    final radius = math.sqrt(
      size.width * size.width + size.height * size.height,
    );
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.1)
      ..style = PaintingStyle.fill;
    final accentPaint = Paint()
      ..color = accentColor.withValues(alpha: 0.14)
      ..style = PaintingStyle.fill;

    for (var index = 0; index < 18; index++) {
      final startAngle = index * math.pi / 9;
      final endAngle = startAngle + math.pi / 18;
      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(
          center.dx + math.cos(startAngle) * radius,
          center.dy + math.sin(startAngle) * radius,
        )
        ..lineTo(
          center.dx + math.cos(endAngle) * radius,
          center.dy + math.sin(endAngle) * radius,
        )
        ..close();
      canvas.drawPath(path, index.isEven ? paint : accentPaint);
    }

    final glowPaint = Paint()
      ..shader =
          RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0.3),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(
            Rect.fromCircle(center: center, radius: size.shortestSide * 0.62),
          );
    canvas.drawCircle(center, size.shortestSide * 0.62, glowPaint);
  }

  @override
  bool shouldRepaint(covariant _PromoBurstPainter oldDelegate) =>
      oldDelegate.accentColor != accentColor;
}
