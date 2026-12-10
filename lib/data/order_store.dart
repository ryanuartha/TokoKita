import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class InsufficientStockException implements Exception {
  const InsufficientStockException(this.productName, this.available);

  final String productName;
  final int available;

  @override
  String toString() =>
      'Stok $productName tidak mencukupi. Tersedia $available unit.';
}

class OrderStore {
  static const _storageKey = 'local_store_simulation_v3';
  static const _legacyStorageKey = 'local_store_simulation_v2';
  static const _legacyOrderStorageKey = 'local_orders_v1';
  static const int defaultInitialStock = 10;

  static final List<Map<String, dynamic>> orders = [];
  static final List<Map<String, dynamic>> reviews = [];

  static final Map<String, int> _stockByProductId = {};
  static bool _isLoaded = false;
  static String _activeScope = 'guest';
  static Future<void>? _loading;
  static String? _loadingScope;

  static String get activeScope => _activeScope;

  static String _normalizeScope(String? scope) {
    final normalized = scope?.trim().toLowerCase();
    return normalized == null || normalized.isEmpty ? 'guest' : normalized;
  }

  static String _scopeStorageKey(String scope) =>
      Uri.encodeComponent(_normalizeScope(scope));

  static int stockFor(
    String productId, {
    int initialStock = defaultInitialStock,
  }) {
    return _stockByProductId[productId] ?? initialStock;
  }

  static Map<String, int> get inventory =>
      Map<String, int>.unmodifiable(_stockByProductId);

  static Map<String, dynamic>? orderFor(String orderId) {
    for (final order in orders) {
      if (order['orderId'] == orderId) {
        return Map<String, dynamic>.from(order);
      }
    }
    return null;
  }

  static List<Map<String, dynamic>> reviewsForProduct(String productId) =>
      reviews
          .where((review) => review['productId'] == productId)
          .map(Map<String, dynamic>.from)
          .toList()
        ..sort((a, b) {
          final aDate = DateTime.tryParse(a['createdAt']?.toString() ?? '');
          final bDate = DateTime.tryParse(b['createdAt']?.toString() ?? '');
          return (bDate ?? DateTime(0)).compareTo(aDate ?? DateTime(0));
        });

  static int reviewCountForProduct(
    String productId, {
    required int catalogReviewCount,
  }) => catalogReviewCount + reviewsForProduct(productId).length;

  static double averageRatingForProduct(
    String productId, {
    required double catalogRating,
    required int catalogReviewCount,
  }) {
    final productReviews = reviewsForProduct(productId);
    final totalReviewCount = catalogReviewCount + productReviews.length;
    if (totalReviewCount == 0) return catalogRating;
    final ratingTotal =
        catalogRating * catalogReviewCount +
        productReviews.fold<int>(
          0,
          (total, review) => total + (review['rating'] as int? ?? 0),
        );
    return ratingTotal / totalReviewCount;
  }

  static Future<Map<String, dynamic>> submitReview({
    required String orderId,
    required String productId,
    required int rating,
    required String comment,
  }) async {
    final order = _requireOrder(orderId);
    if (!(order['status'] as String).toLowerCase().contains('selesai')) {
      throw StateError('Ulasan hanya dapat dikirim setelah pesanan selesai.');
    }
    if (rating < 1 || rating > 5) {
      throw ArgumentError.value(rating, 'rating', 'Pilih rating 1 sampai 5.');
    }
    final normalizedComment = comment.trim();
    if (normalizedComment.length > 500) {
      throw ArgumentError.value(
        comment,
        'comment',
        'Ulasan maksimal 500 karakter.',
      );
    }
    final items = (order['items'] as List? ?? const []).whereType<Map>();
    final item = items.cast<Map>().firstWhere(
      (item) => item['productId'] == productId,
      orElse: () => <String, dynamic>{},
    );
    if (item.isEmpty) {
      throw StateError('Produk ini tidak ditemukan di dalam pesanan.');
    }
    final reviewedProductIds =
        (order['reviewedProductIds'] as List? ?? const [])
            .whereType<String>()
            .toSet();
    if (reviewedProductIds.contains(productId)) {
      throw StateError('Produk ini sudah diulas untuk pesanan tersebut.');
    }

    final now = DateTime.now();
    final review = <String, dynamic>{
      'orderId': orderId,
      'productId': productId,
      'productName': item['name'] as String,
      'reviewerName': _reviewerDisplayName(
        order['recipientName']?.toString() ?? '',
      ),
      'rating': rating,
      'comment': normalizedComment,
      'createdAt': now.toIso8601String(),
      'verifiedPurchase': true,
    };
    final updatedReviews = [
      ...reviews.map((existing) => Map<String, dynamic>.from(existing)),
      review,
    ];
    final updatedOrder = {
      ...order,
      'reviewedProductIds': [...reviewedProductIds, productId],
    };
    await _persistOrderAndInventory(
      updatedOrder,
      _stockByProductId,
      updatedReviews: updatedReviews,
    );
    return Map<String, dynamic>.from(review);
  }

  static String _reviewerDisplayName(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) {
      return 'Pembeli TokoKita';
    }
    if (parts.length == 1 || parts[1].isEmpty) return parts.first;
    return '${parts.first} ${parts[1][0]}.';
  }

  static bool matchesStatusFilter(String status, String filter) {
    final normalizedStatus = status.toLowerCase();
    final normalizedFilter = filter.toLowerCase();
    if (normalizedFilter == 'semua') return true;
    if (normalizedFilter.contains('belum')) {
      return normalizedStatus.contains('menunggu pembayaran') ||
          normalizedStatus.contains('belum bayar');
    }
    if (normalizedFilter.contains('gagal')) {
      return normalizedStatus.contains('gagal') ||
          normalizedStatus.contains('kedaluwarsa') ||
          normalizedStatus.contains('ditolak');
    }
    if (normalizedFilter.contains('dibatalkan')) {
      return normalizedStatus.contains('dibatalkan');
    }
    if (normalizedFilter.contains('dikemas')) {
      return normalizedStatus.contains('dikemas');
    }
    if (normalizedFilter.contains('dikirim')) {
      return normalizedStatus.contains('dikirim');
    }
    if (normalizedFilter.contains('selesai')) {
      return normalizedStatus.contains('selesai');
    }
    return normalizedStatus == normalizedFilter;
  }

  static int getCountByStatus(String statusFilter) {
    return orders
        .where(
          (order) =>
              matchesStatusFilter(order['status'] as String, statusFilter),
        )
        .length;
  }

  static Future<void> loadPersistedOrders({
    Map<String, int> initialStock = const {},
    String accountScope = 'guest',
    bool forceReload = false,
  }) async {
    final scope = _normalizeScope(accountScope);
    if (_loading != null) {
      final loadingScope = _loadingScope;
      await _loading;
      if (loadingScope != scope || _activeScope != scope) {
        return loadPersistedOrders(
          initialStock: initialStock,
          accountScope: scope,
          forceReload: true,
        );
      }
      await _addInitialStock(initialStock);
      await _expireOverdueOrders();
      return;
    }
    if (_isLoaded && _activeScope == scope && !forceReload) {
      await _addInitialStock(initialStock);
      await _expireOverdueOrders();
      return;
    }
    if (_activeScope != scope) {
      orders.clear();
      _isLoaded = false;
      _activeScope = scope;
    }

    final operation = _readPersistedState(initialStock, scope);
    _loading = operation;
    _loadingScope = scope;
    try {
      await operation;
    } finally {
      _loading = null;
      _loadingScope = null;
    }
  }

  static Future<void> _readPersistedState(
    Map<String, int> initialStock,
    String scope,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final rawState = prefs.getString(_storageKey);
    final persistedOrders = <Map<String, dynamic>>[];
    final persistedStock = <String, int>{};
    final persistedReviews = <Map<String, dynamic>>[];

    if (rawState != null && rawState.isNotEmpty) {
      final decoded = jsonDecode(rawState);
      if (decoded is! Map ||
          decoded['ordersByScope'] is! Map ||
          decoded['inventory'] is! Map) {
        throw const FormatException('Data transaksi lokal tidak valid.');
      }
      final scopedOrders =
          (decoded['ordersByScope'] as Map)[_scopeStorageKey(scope)] ?? [];
      if (scopedOrders is! List) {
        throw const FormatException('Data pesanan akun lokal tidak valid.');
      }
      persistedOrders.addAll(_decodeOrders(scopedOrders));
      final savedReviews = decoded['reviews'];
      if (savedReviews != null) {
        if (savedReviews is! List ||
            savedReviews.any((review) => review is! Map)) {
          throw const FormatException('Data ulasan lokal tidak valid.');
        }
        persistedReviews.addAll(
          savedReviews.map(
            (review) => Map<String, dynamic>.from(review as Map),
          ),
        );
      }
      for (final entry in (decoded['inventory'] as Map).entries) {
        if (entry.key is! String || entry.value is! int || entry.value < 0) {
          throw const FormatException('Data stok lokal tidak valid.');
        }
        persistedStock[entry.key as String] = entry.value as int;
      }
    } else {
      final legacyState = prefs.getString(_legacyStorageKey);
      if (legacyState != null && legacyState.isNotEmpty) {
        final decoded = jsonDecode(legacyState);
        if (decoded is! Map ||
            decoded['orders'] is! List ||
            decoded['inventory'] is! Map) {
          throw const FormatException('Data transaksi lokal tidak valid.');
        }
        persistedOrders.addAll(
          _ordersForScope(_decodeOrders(decoded['orders'] as List), scope),
        );
        for (final entry in (decoded['inventory'] as Map).entries) {
          if (entry.key is! String || entry.value is! int || entry.value < 0) {
            throw const FormatException('Data stok lokal tidak valid.');
          }
          persistedStock[entry.key as String] = entry.value as int;
        }
      } else {
        final legacyOrders = prefs.getString(_legacyOrderStorageKey);
        if (legacyOrders != null && legacyOrders.isNotEmpty) {
          final decoded = jsonDecode(legacyOrders);
          if (decoded is! List) {
            throw const FormatException('Data pesanan lokal tidak valid.');
          }
          persistedOrders.addAll(
            _ordersForScope(_decodeOrders(decoded), scope),
          );
        }
      }
    }

    var stockChanged = false;
    for (final entry in initialStock.entries) {
      if (entry.value < 0) {
        throw ArgumentError.value(entry.value, entry.key, 'Stok tidak valid.');
      }
      if (!persistedStock.containsKey(entry.key)) {
        persistedStock[entry.key] = entry.value;
        stockChanged = true;
      }
    }

    final now = DateTime.now();
    for (var index = 0; index < persistedOrders.length; index++) {
      final order = persistedOrders[index];
      final expiresAt = DateTime.tryParse(order['expiresAt']?.toString() ?? '');
      if ((order['status'] as String).toLowerCase().contains(
            'menunggu pembayaran',
          ) &&
          expiresAt != null &&
          !expiresAt.isAfter(now)) {
        persistedOrders[index] = _withStatus(
          order,
          'Pembayaran Kedaluwarsa (Simulasi)',
          now,
          extra: {'paymentStatus': 'Kedaluwarsa'},
        );
        stockChanged = true;
      }
    }

    _activeScope = scope;
    reviews
      ..clear()
      ..addAll(persistedReviews);
    if (rawState == null || stockChanged) {
      await _persistState(
        persistedOrders,
        persistedStock,
        savedReviews: persistedReviews,
      );
    }
    orders
      ..clear()
      ..addAll(persistedOrders);
    _stockByProductId
      ..clear()
      ..addAll(persistedStock);
    _isLoaded = true;
  }

  static List<Map<String, dynamic>> _ordersForScope(
    List<Map<String, dynamic>> candidateOrders,
    String scope,
  ) {
    return candidateOrders
        .where((order) {
          final owner = order['ownerScope']?.toString().trim().toLowerCase();
          final email = order['recipientEmail']
              ?.toString()
              .trim()
              .toLowerCase();
          return owner == scope || (owner == null && email == scope);
        })
        .map((order) => <String, dynamic>{...order, 'ownerScope': scope})
        .toList();
  }

  static Future<void> _expireOverdueOrders() async {
    final now = DateTime.now();
    final localOrders = orders
        .map((order) => Map<String, dynamic>.from(order))
        .toList();
    var changed = false;
    for (var index = 0; index < localOrders.length; index++) {
      final order = localOrders[index];
      final expiresAt = DateTime.tryParse(order['expiresAt']?.toString() ?? '');
      if ((order['status'] as String).toLowerCase().contains(
            'menunggu pembayaran',
          ) &&
          expiresAt != null &&
          !expiresAt.isAfter(now)) {
        localOrders[index] = _withStatus(
          order,
          'Pembayaran Kedaluwarsa (Simulasi)',
          now,
          extra: {'paymentStatus': 'Kedaluwarsa'},
        );
        changed = true;
      }
    }
    if (changed) {
      await _persistState(localOrders, _stockByProductId);
      _replaceLocalOrders(localOrders);
    }
  }

  static List<Map<String, dynamic>> _decodeOrders(List decoded) {
    final result = <Map<String, dynamic>>[];
    for (final value in decoded) {
      if (value is! Map ||
          value['orderId'] is! String ||
          value['status'] is! String ||
          value['productName'] is! String ||
          value['totalPrice'] is! String) {
        throw const FormatException('Rincian pesanan lokal tidak valid.');
      }
      final order = Map<String, dynamic>.from(value);
      if (order['image'] is String) {
        order['image'] = _normalizeProductImagePath(order['image'] as String);
      }
      if (order['items'] is List) {
        order['items'] = (order['items'] as List).map((item) {
          if (item is! Map || item['image'] is! String) return item;
          final normalizedItem = Map<String, dynamic>.from(item);
          normalizedItem['image'] = _normalizeProductImagePath(
            item['image'] as String,
          );
          return normalizedItem;
        }).toList();
      }
      result.add(order);
    }
    return result;
  }

  static String _normalizeProductImagePath(String imagePath) {
    return switch (imagePath) {
      'assets/images/pk_001.jpg' => 'assets/images/pk_001.jpeg',
      'assets/images/ak_003.jpg' => 'assets/images/ak_003.jpeg',
      _ => imagePath,
    };
  }

  static Future<void> _addInitialStock(Map<String, int> initialStock) async {
    if (initialStock.isEmpty) return;
    final updatedStock = Map<String, int>.from(_stockByProductId);
    var changed = false;
    for (final entry in initialStock.entries) {
      if (entry.value < 0) {
        throw ArgumentError.value(entry.value, entry.key, 'Stok tidak valid.');
      }
      if (!updatedStock.containsKey(entry.key)) {
        updatedStock[entry.key] = entry.value;
        changed = true;
      }
    }
    if (changed) {
      await _persistState(orders, updatedStock);
      _stockByProductId
        ..clear()
        ..addAll(updatedStock);
    }
  }

  static Future<void> createPendingOrder({
    required String orderId,
    required int subtotalAmount,
    required int shippingFee,
    required int discountAmount,
    required String voucherCode,
    required String paymentMethod,
    required String recipientName,
    required String recipientPhone,
    required String recipientEmail,
    required String shippingAddress,
    required List<Map<String, dynamic>> items,
    double? recipientLatitude,
    double? recipientLongitude,
    int? expiresInSeconds = 300,
  }) async {
    if (orderId.trim().isEmpty ||
        recipientName.trim().isEmpty ||
        recipientPhone.trim().isEmpty ||
        recipientEmail.trim().isEmpty ||
        shippingAddress.trim().isEmpty ||
        paymentMethod.trim().isEmpty ||
        (expiresInSeconds != null && expiresInSeconds <= 0)) {
      throw ArgumentError('Data pesanan belum lengkap.');
    }
    if ((recipientLatitude == null) != (recipientLongitude == null) ||
        (recipientLatitude != null &&
            (!recipientLatitude.isFinite ||
                recipientLatitude < -90 ||
                recipientLatitude > 90)) ||
        (recipientLongitude != null &&
            (!recipientLongitude.isFinite ||
                recipientLongitude < -180 ||
                recipientLongitude > 180))) {
      throw ArgumentError('Titik lokasi penerima tidak valid.');
    }
    if (orderFor(orderId) != null) {
      throw StateError('ID pesanan simulasi sudah digunakan.');
    }
    final validItems = _validateItems(items);
    final totalAmount = subtotalAmount + shippingFee - discountAmount;
    if (subtotalAmount < 0 ||
        shippingFee < 0 ||
        discountAmount < 0 ||
        discountAmount > subtotalAmount ||
        totalAmount < 0) {
      throw ArgumentError('Rincian pembayaran tidak valid.');
    }
    final lineSubtotal = validItems.fold<int>(
      0,
      (total, item) =>
          total + (item['price'] as int) * (item['quantity'] as int),
    );
    if (lineSubtotal != subtotalAmount) {
      throw ArgumentError('Subtotal tidak sesuai dengan rincian produk.');
    }

    final quantitiesByProduct = <String, int>{};
    for (final item in validItems) {
      final productId = item['productId'] as String;
      quantitiesByProduct.update(
        productId,
        (quantity) => quantity + (item['quantity'] as int),
        ifAbsent: () => item['quantity'] as int,
      );
    }
    for (final entry in quantitiesByProduct.entries) {
      final available = stockFor(entry.key);
      if (entry.value > available) {
        final productName =
            validItems.firstWhere(
                  (item) => item['productId'] == entry.key,
                )['name']
                as String;
        throw InsufficientStockException(productName, available);
      }
    }

    final now = DateTime.now();
    final productName = validItems
        .map((item) => '${item['name']} ×${item['quantity']}')
        .join(', ');
    final order = <String, dynamic>{
      'orderId': orderId,
      'date': _formatDate(now),
      'status': 'Menunggu Pembayaran (Simulasi)',
      'paymentStatus': 'Menunggu Pembayaran',
      'productName': productName,
      'qty': validItems.fold<int>(
        0,
        (total, item) => total + (item['quantity'] as int),
      ),
      'totalPrice': _formatRupiah(totalAmount),
      'subtotalAmount': subtotalAmount,
      'shippingFee': shippingFee,
      'discountAmount': discountAmount,
      'voucherCode': voucherCode,
      'totalAmount': totalAmount,
      'image': validItems.first['image'] is String
          ? validItems.first['image']
          : 'assets/images/el_001.jpg',
      'items': validItems,
      'reviewedProductIds': <String>[],
      'paymentMethod': paymentMethod,
      'recipientName': recipientName,
      'recipientPhone': recipientPhone,
      'recipientEmail': recipientEmail,
      'recipientLatitude': recipientLatitude,
      'recipientLongitude': recipientLongitude,
      'ownerScope': _activeScope,
      'shippingAddress': shippingAddress,
      'expiresAt': expiresInSeconds == null
          ? null
          : DateTime.now()
                .add(Duration(seconds: expiresInSeconds))
                .toIso8601String(),
      'statusHistory': [_statusEvent('Menunggu Pembayaran (Simulasi)', now)],
      'isLocalOrder': true,
    };
    final localOrders = orders
        .map((existing) => Map<String, dynamic>.from(existing))
        .toList();
    localOrders.removeWhere((existing) => existing['orderId'] == orderId);
    localOrders.insert(0, order);
    await _persistState(localOrders, _stockByProductId);
    _replaceLocalOrders(localOrders);
  }

  static Future<Map<String, dynamic>> updatePendingOrderShippingAddress({
    required String orderId,
    required String recipientName,
    required String recipientPhone,
    required String shippingAddress,
    double? recipientLatitude,
    double? recipientLongitude,
  }) async {
    if (recipientName.trim().isEmpty || shippingAddress.trim().isEmpty) {
      throw ArgumentError('Nama penerima dan alamat wajib diisi.');
    }
    if ((recipientLatitude == null) != (recipientLongitude == null) ||
        (recipientLatitude != null &&
            (!recipientLatitude.isFinite ||
                recipientLatitude < -90 ||
                recipientLatitude > 90)) ||
        (recipientLongitude != null &&
            (!recipientLongitude.isFinite ||
                recipientLongitude < -180 ||
                recipientLongitude > 180))) {
      throw ArgumentError('Titik lokasi penerima tidak valid.');
    }

    final order = _requirePendingOrder(orderId);
    final updatedOrder = {
      ...order,
      'recipientName': recipientName,
      'recipientPhone': recipientPhone,
      'shippingAddress': shippingAddress,
      'recipientLatitude': recipientLatitude,
      'recipientLongitude': recipientLongitude,
    };
    return _persistOrderAndInventory(updatedOrder, _stockByProductId);
  }

  static Future<Map<String, dynamic>> completeDemoPayment(
    String orderId,
  ) async {
    final current = _requireOrder(orderId);
    if (!(current['status'] as String).toLowerCase().contains(
      'menunggu pembayaran',
    )) {
      throw StateError('Pesanan tidak sedang menunggu pembayaran.');
    }

    final updatedStock = Map<String, int>.from(_stockByProductId);
    final items = (current['items'] as List).cast<Map>();
    for (final item in items) {
      final productId = item['productId'];
      if (productId is! String || productId.isEmpty) continue;
      final quantity = item['quantity'] as int;
      final available = updatedStock[productId] ?? defaultInitialStock;
      if (quantity > available) {
        throw InsufficientStockException(item['name'] as String, available);
      }
      updatedStock[productId] = available - quantity;
    }

    final now = DateTime.now();
    final isCod = (current['paymentMethod'] as String).contains('COD');
    const nextStatus = 'Sedang Dikemas (Simulasi)';
    final updated = _withStatus(
      current,
      nextStatus,
      now,
      extra: {
        'paymentStatus': isCod ? 'Bayar di Tempat' : 'Berhasil (Simulasi)',
        'paidAt': now.toIso8601String(),
        'expiresAt': null,
      },
    );
    return _persistOrderAndInventory(updated, updatedStock);
  }

  static Future<Map<String, dynamic>> markPaymentFailed(String orderId) async {
    final current = _requirePendingOrder(orderId);
    final updated = _withStatus(
      current,
      'Pembayaran Gagal (Simulasi)',
      DateTime.now(),
      extra: {'paymentStatus': 'Gagal'},
    );
    return _persistOrderAndInventory(updated, _stockByProductId);
  }

  static Future<Map<String, dynamic>> expirePayment(String orderId) async {
    final current = orderFor(orderId);
    if (current == null ||
        !(current['status'] as String).toLowerCase().contains(
          'menunggu pembayaran',
        )) {
      return current ?? <String, dynamic>{};
    }
    final updated = _withStatus(
      current,
      'Pembayaran Kedaluwarsa (Simulasi)',
      DateTime.now(),
      extra: {'paymentStatus': 'Kedaluwarsa'},
    );
    return _persistOrderAndInventory(updated, _stockByProductId);
  }

  static Future<Map<String, dynamic>> retryPayment(String orderId) async {
    final current = _requireOrder(orderId);
    final status = (current['status'] as String).toLowerCase();
    if (!status.contains('gagal') &&
        !status.contains('kedaluwarsa') &&
        !status.contains('menunggu pembayaran')) {
      throw StateError('Pesanan ini tidak dapat dibayar ulang.');
    }
    for (final item in (current['items'] as List).cast<Map>()) {
      final productId = item['productId'];
      if (productId is String && productId.isNotEmpty) {
        final available = stockFor(productId);
        final quantity = item['quantity'] as int;
        if (quantity > available) {
          throw InsufficientStockException(item['name'] as String, available);
        }
      }
    }
    final now = DateTime.now();
    final updated = _withStatus(
      current,
      'Menunggu Pembayaran (Simulasi)',
      now,
      extra: {
        'paymentStatus': 'Menunggu Pembayaran',
        'expiresAt':
            (current['paymentMethod'] as String).contains('COD') ||
                (current['paymentMethod'] as String).contains('Tempat')
            ? null
            : now.add(const Duration(minutes: 5)).toIso8601String(),
      },
    );
    return _persistOrderAndInventory(updated, _stockByProductId);
  }

  static Future<Map<String, dynamic>> cancelOrder(String orderId) async {
    final current = _requireOrder(orderId);
    final status = (current['status'] as String).toLowerCase();
    final isUnpaid =
        status.contains('menunggu pembayaran') ||
        status.contains('gagal') ||
        status.contains('kedaluwarsa');
    final isPacked = status.contains('dikemas');
    if (!isUnpaid && !isPacked) {
      throw StateError('Pesanan ini tidak dapat dibatalkan.');
    }
    final updatedStock = Map<String, int>.from(_stockByProductId);
    final isCod =
        (current['paymentMethod'] as String? ?? '').contains('COD') ||
        (current['paymentMethod'] as String? ?? '').contains('Tempat');
    if (isPacked) {
      for (final item in (current['items'] as List).cast<Map>()) {
        final productId = item['productId'];
        if (productId is! String || productId.isEmpty) continue;
        final quantity = item['quantity'] as int;
        updatedStock[productId] =
            (updatedStock[productId] ?? defaultInitialStock) + quantity;
      }
    }
    final updated = _withStatus(
      current,
      'Dibatalkan (Simulasi)',
      DateTime.now(),
      extra: {
        'paymentStatus': isPacked && !isCod
            ? 'Refund (Simulasi)'
            : 'Dibatalkan',
        'cancellationNote': isPacked
            ? isCod
                  ? 'Pesanan dibatalkan sebelum dikirim. COD belum dibayarkan dan stok telah diperbarui.'
                  : 'Pesanan dibatalkan sebelum dikirim. Pengembalian dana belum dapat diproses melalui aplikasi.'
            : null,
        'expiresAt': null,
      },
    );
    return _persistOrderAndInventory(updated, updatedStock);
  }

  static Future<Map<String, dynamic>> advanceFulfillment(String orderId) async {
    final current = _requireOrder(orderId);
    final status = (current['status'] as String).toLowerCase();
    final now = DateTime.now();
    if (status.contains('dikemas')) {
      return _persistOrderAndInventory(
        _withStatus(
          current,
          'Sedang Dikirim (Simulasi)',
          now,
          extra: {'trackingNumber': 'DEMO-$orderId', 'carrier': 'Kurir Demo'},
        ),
        _stockByProductId,
      );
    }
    if (status.contains('dikirim')) {
      return _persistOrderAndInventory(
        _withStatus(current, 'Selesai (Simulasi)', now),
        _stockByProductId,
      );
    }
    throw StateError('Tahap pemenuhan pesanan ini tidak dapat dilanjutkan.');
  }

  static DateTime? returnDeadlineFor(Map<String, dynamic> order) {
    final history = order['statusHistory'];
    if (history is! List) return null;
    for (final event in history.reversed) {
      if (event is! Map ||
          !(event['status']?.toString().toLowerCase().contains('selesai') ??
              false)) {
        continue;
      }
      final completedAt = DateTime.tryParse(
        event['timestamp']?.toString() ?? '',
      );
      if (completedAt != null) {
        return completedAt.add(const Duration(days: 7));
      }
    }
    return null;
  }

  static bool canRequestReturn(Map<String, dynamic> order, {DateTime? now}) {
    if (order['isLocalOrder'] != true ||
        !(order['status'] as String? ?? '').toLowerCase().contains('selesai') ||
        order['returnRequest'] != null) {
      return false;
    }
    final deadline = returnDeadlineFor(order);
    final currentTime = now ?? DateTime.now();
    return deadline != null &&
        !currentTime.isBefore(deadline.subtract(const Duration(days: 7))) &&
        !currentTime.isAfter(deadline);
  }

  static Future<Map<String, dynamic>> requestReturn(
    String orderId, {
    required String reason,
  }) async {
    final current = _requireOrder(orderId);
    final normalizedReason = reason.trim();
    if (normalizedReason.length < 10) {
      throw ArgumentError('Jelaskan alasan pengajuan minimal 10 karakter.');
    }
    if (!canRequestReturn(current)) {
      throw StateError(
        'Pengajuan retur hanya tersedia dalam 7 hari setelah pesanan selesai.',
      );
    }
    final now = DateTime.now();
    final returnRequest = <String, dynamic>{
      'reason': normalizedReason,
      'status': 'Menunggu Peninjauan (Simulasi)',
      'requestedAt': now.toIso8601String(),
      'history': [_statusEvent('Menunggu Peninjauan (Simulasi)', now)],
    };
    return _persistOrderAndInventory({
      ...current,
      'returnRequest': returnRequest,
    }, _stockByProductId);
  }

  static Future<Map<String, dynamic>> resolveReturnRequest(
    String orderId, {
    required bool approved,
  }) async {
    final current = _requireOrder(orderId);
    final request = _requireReturnRequest(current);
    if (request['status'] != 'Menunggu Peninjauan (Simulasi)') {
      throw StateError('Pengajuan retur tidak menunggu peninjauan.');
    }
    return _withReturnStatus(
      current,
      approved ? 'Disetujui (Simulasi)' : 'Ditolak (Simulasi)',
    );
  }

  static Future<Map<String, dynamic>> markReturnItemReceived(
    String orderId,
  ) async {
    final current = _requireOrder(orderId);
    final request = _requireReturnRequest(current);
    if (request['status'] != 'Disetujui (Simulasi)') {
      throw StateError('Retur belum disetujui untuk diterima.');
    }
    return _withReturnStatus(current, 'Barang Diterima (Simulasi)');
  }

  static Future<Map<String, dynamic>> completeReturnRefund(
    String orderId,
  ) async {
    final current = _requireOrder(orderId);
    final request = _requireReturnRequest(current);
    if (request['status'] != 'Barang Diterima (Simulasi)') {
      throw StateError('Barang retur belum ditandai diterima.');
    }
    return _withReturnStatus(current, 'Refund Selesai (Simulasi)');
  }

  static List<Map<String, dynamic>> _validateItems(
    List<Map<String, dynamic>> items,
  ) {
    if (items.isEmpty) {
      throw ArgumentError.value(items, 'items', 'Pesanan harus memiliki item.');
    }
    return items.map((item) {
      if (item['name'] is! String ||
          item['price'] is! int ||
          (item['price'] as int) < 0 ||
          item['quantity'] is! int ||
          (item['quantity'] as int) < 1 ||
          item['productId'] is! String ||
          (item['productId'] as String).trim().isEmpty) {
        throw ArgumentError.value(item, 'items', 'Rincian produk tidak valid.');
      }
      return Map<String, dynamic>.from(item);
    }).toList();
  }

  static Map<String, dynamic> _requireOrder(String orderId) {
    final order = orderFor(orderId);
    if (order == null || order['isLocalOrder'] != true) {
      throw StateError('Pesanan simulasi tidak ditemukan.');
    }
    return order;
  }

  static Map<String, dynamic> _requirePendingOrder(String orderId) {
    final order = _requireOrder(orderId);
    if (!(order['status'] as String).toLowerCase().contains(
      'menunggu pembayaran',
    )) {
      throw StateError('Pesanan tidak sedang menunggu pembayaran.');
    }
    return order;
  }

  static Map<String, dynamic> _requireReturnRequest(
    Map<String, dynamic> order,
  ) {
    final request = order['returnRequest'];
    if (request is! Map || request['status'] is! String) {
      throw StateError('Pengajuan retur tidak ditemukan.');
    }
    return Map<String, dynamic>.from(request);
  }

  static Future<Map<String, dynamic>> _withReturnStatus(
    Map<String, dynamic> order,
    String status,
  ) async {
    final request = _requireReturnRequest(order);
    final history = (request['history'] as List? ?? const [])
        .map((event) => Map<String, dynamic>.from(event as Map))
        .toList();
    final now = DateTime.now();
    history.add(_statusEvent(status, now));
    final updated = {
      ...order,
      'returnRequest': {...request, 'status': status, 'history': history},
    };
    return _persistOrderAndInventory(updated, _stockByProductId);
  }

  static Map<String, dynamic> _withStatus(
    Map<String, dynamic> order,
    String status,
    DateTime time, {
    Map<String, dynamic> extra = const {},
  }) {
    final history = (order['statusHistory'] as List? ?? const [])
        .map((event) => Map<String, dynamic>.from(event as Map))
        .toList();
    history.add(_statusEvent(status, time));
    return <String, dynamic>{
      ...order,
      ...extra,
      'status': status,
      'statusHistory': history,
    };
  }

  static Map<String, dynamic> _statusEvent(String status, DateTime time) => {
    'status': status,
    'timestamp': time.toIso8601String(),
  };

  static Future<Map<String, dynamic>> _persistOrderAndInventory(
    Map<String, dynamic> updatedOrder,
    Map<String, int> updatedStock, {
    List<Map<String, dynamic>>? updatedReviews,
  }) async {
    final persistedStock = Map<String, int>.from(updatedStock);
    final persistedReviews = (updatedReviews ?? reviews)
        .map((review) => Map<String, dynamic>.from(review))
        .toList();
    final localOrders = orders
        .map((existing) => Map<String, dynamic>.from(existing))
        .toList();
    final index = localOrders.indexWhere(
      (existing) => existing['orderId'] == updatedOrder['orderId'],
    );
    if (index < 0) throw StateError('Pesanan simulasi tidak ditemukan.');
    localOrders[index] = updatedOrder;
    await _persistState(
      localOrders,
      persistedStock,
      savedReviews: persistedReviews,
    );
    _stockByProductId
      ..clear()
      ..addAll(persistedStock);
    reviews
      ..clear()
      ..addAll(persistedReviews);
    _replaceLocalOrders(localOrders);
    return Map<String, dynamic>.from(updatedOrder);
  }

  static Future<void> _persistState(
    List<Map<String, dynamic>> localOrders,
    Map<String, int> inventory, {
    List<Map<String, dynamic>>? savedReviews,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final existingState = prefs.getString(_storageKey);
    final ordersByScope = <String, dynamic>{};
    if (existingState != null && existingState.isNotEmpty) {
      final decoded = jsonDecode(existingState);
      if (decoded is! Map ||
          decoded['ordersByScope'] is! Map ||
          decoded['inventory'] is! Map) {
        throw const FormatException('Data transaksi lokal tidak valid.');
      }
      ordersByScope.addAll(
        Map<String, dynamic>.from(decoded['ordersByScope'] as Map),
      );
    }
    ordersByScope[_scopeStorageKey(_activeScope)] = localOrders;
    final saved = await prefs.setString(
      _storageKey,
      jsonEncode({
        'ordersByScope': ordersByScope,
        'inventory': inventory,
        'reviews': savedReviews ?? reviews,
      }),
    );
    if (!saved) throw StateError('Data transaksi gagal disimpan di perangkat.');
  }

  static void _replaceLocalOrders(List<Map<String, dynamic>> localOrders) {
    orders
      ..clear()
      ..addAll(localOrders.map((order) => Map<String, dynamic>.from(order)));
  }

  static String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  static String _formatRupiah(int value) {
    final valStr = value.toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${valStr.replaceAllMapped(reg, (m) => '${m[1]}.')}';
  }
}
