import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../firebase_options.dart';
import 'product_data.dart' as catalog_seed;

const firebaseAuthCallbackUrl = 'id.tokokita.app://auth-callback';

bool get isFirebaseConfigured => Firebase.apps.isNotEmpty;

Future<void> initializeFirebase() async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
}

extension FirebaseUserMetadata on firebase_auth.User {
  String get id => uid;

  Map<String, dynamic> get userMetadata => {
    if (displayName != null) 'full_name': displayName,
  };
}

typedef User = firebase_auth.User;

class AuthException implements Exception {
  const AuthException(this.message, {this.code = 'unknown'});

  final String message;
  final String code;

  @override
  String toString() => message;
}

class AuthSession {
  const AuthSession(this.user);

  final User user;
}

class AuthState {
  const AuthState(this.session);

  final AuthSession? session;
}

class AuthResponse {
  const AuthResponse({this.user, this.session});

  final User? user;
  final AuthSession? session;
}

class FirebaseAuthClient {
  FirebaseAuthClient(this._auth);

  final firebase_auth.FirebaseAuth _auth;

  User? get currentUser => _auth.currentUser;

  Stream<AuthState> get onAuthStateChange => _auth.authStateChanges().map(
    (user) => AuthState(user == null ? null : AuthSession(user)),
  );

  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) async {
    try {
      final result = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = result.user;
      return AuthResponse(
        user: user,
        session: user == null ? null : AuthSession(user),
      );
    } on firebase_auth.FirebaseAuthException catch (error) {
      throw AuthException(
        error.message ?? 'Tidak dapat masuk.',
        code: error.code,
      );
    }
  }

  Future<AuthResponse> signUp({
    required String email,
    required String password,
    Map<String, dynamic>? data,
    String? emailRedirectTo,
  }) async {
    try {
      final result = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = result.user;
      if (user == null) return const AuthResponse();
      final fullName = data?['full_name'];
      if (fullName is String && fullName.trim().isNotEmpty) {
        await user.updateDisplayName(fullName.trim());
        await user.reload();
      }
      final refreshedUser = _auth.currentUser ?? user;
      await FirebaseFirestore.instance
          .collection('profiles')
          .doc(refreshedUser.uid)
          .set({
            'id': refreshedUser.uid,
            'email': refreshedUser.email,
            'full_name': refreshedUser.displayName ?? '',
            'theme_mode': 'light',
            'created_at': FieldValue.serverTimestamp(),
          });
      return AuthResponse(
        user: refreshedUser,
        session: AuthSession(refreshedUser),
      );
    } on firebase_auth.FirebaseAuthException catch (error) {
      throw AuthException(
        error.message ?? 'Tidak dapat membuat akun.',
        code: error.code,
      );
    }
  }

  Future<void> resetPasswordForEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on firebase_auth.FirebaseAuthException catch (error) {
      throw AuthException(
        error.message ?? 'Tidak dapat mengirim tautan.',
        code: error.code,
      );
    }
  }

  Future<void> signOut() => _auth.signOut();
}

class FirebaseClient {
  FirebaseClient()
    : auth = FirebaseAuthClient(firebase_auth.FirebaseAuth.instance),
      _firestore = FirebaseFirestore.instance;

  final FirebaseAuthClient auth;
  final FirebaseFirestore _firestore;
  final FirebaseStorageFacade storage = FirebaseStorageFacade(
    FirebaseStorage.instance,
  );

  FirebaseTableQuery from(String collection) =>
      FirebaseTableQuery(_firestore, collection);

  Future<dynamic> rpc(String function, {Map<String, dynamic>? params}) async {
    final arguments = params ?? const <String, dynamic>{};
    switch (function) {
      case 'is_app_admin':
        return _isAdmin();
      case 'get_public_store_settings':
        final settings = await _firestore
            .collection('store_settings')
            .doc('public')
            .get();
        return settings.exists ? [settings.data()!] : <Map<String, dynamic>>[];
      case 'set_primary_address':
        return _setPrimaryAddress(arguments['p_address_id']?.toString());
      case 'replace_user_cart':
        return _replaceUserRows('cart_items', arguments['p_items'], 'cart');
      case 'replace_user_favorites':
        return _replaceUserRows(
          'favorites',
          (arguments['p_product_ids'] as List? ?? const [])
              .map((id) => {'product_id': id})
              .toList(),
          'favorite',
        );
      case 'replace_recently_viewed_products':
        return _replaceUserRows(
          'recently_viewed_products',
          (arguments['p_product_ids'] as List? ?? const [])
              .map(
                (id) => {
                  'product_id': id,
                  'viewed_at': DateTime.now().toUtc().toIso8601String(),
                },
              )
              .toList(),
          'recent',
        );
      case 'report_app_error':
        return _reportAppError(arguments);
      case 'register_push_token':
        return _registerPushToken(arguments);
      case 'request_account_deletion':
        return _requestAccountDeletion(arguments);
      case 'send_product_card_message':
        return _sendProductCardMessage(arguments);
      case 'mark_support_messages_read':
        return _markSupportMessagesRead(arguments);
      case 'create_pending_order':
        return _createPendingOrder(arguments);
      case 'confirm_cod_order':
      case 'simulate_payment_confirmation':
        return _confirmOrder(arguments['p_order_id']?.toString());
      case 'cancel_pending_cod_order':
      case 'expire_pending_order':
        return _changeOrderStatus(
          arguments['p_order_id']?.toString(),
          'Dibatalkan',
          allowedStatuses: const {'Belum Bayar'},
        );
      case 'confirm_order_received':
        return _changeOrderStatus(
          arguments['p_order_id']?.toString(),
          'Selesai',
          allowedStatuses: const {'Diterima', 'Terkirim', 'Sampai Tujuan'},
        );
      case 'request_order_return':
        return _requestOrderReturn(arguments);
      case 'admin_update_order_fulfillment':
        return _adminUpdateOrderFulfillment(arguments);
      case 'admin_update_product_variant_stocks':
        return _adminUpdateVariantStocks(arguments);
      case 'admin_resolve_return_request':
        return _adminResolveReturn(arguments);
      case 'admin_mark_return_refunded':
        return _adminMarkReturnRefunded(arguments);
      case 'get_single_vendor_dashboard':
        return _loadDashboardMetrics();
      case 'get_operational_alerts':
        return <String, dynamic>{};
      case 'seed_sample_catalog':
        return _seedSampleCatalog();
      default:
        throw UnsupportedError(
          'Backend Firebase belum menyediakan operasi "$function".',
        );
    }
  }

  Future<bool> _isAdmin() async {
    final user = auth.currentUser;
    if (user == null) return false;
    final admin = await _firestore.collection('admins').doc(user.uid).get();
    return admin.exists && admin.data()?['active'] == true;
  }

  String _requireUserId() {
    final user = auth.currentUser;
    if (user == null) throw StateError('Masuk ke akun terlebih dahulu.');
    return user.uid;
  }

  Future<void> _requireAdmin() async {
    if (!await _isAdmin()) {
      throw StateError('Akun ini tidak memiliki akses admin.');
    }
  }

  Future<void> _setPrimaryAddress(String? addressId) async {
    final userId = _requireUserId();
    final addresses = await _firestore
        .collection('addresses')
        .where('user_id', isEqualTo: userId)
        .get();
    final batch = _firestore.batch();
    for (final address in addresses.docs) {
      batch.update(address.reference, {'is_primary': address.id == addressId});
    }
    if (addresses.docs.isNotEmpty) await batch.commit();
  }

  Future<void> _replaceUserRows(
    String collection,
    Object? values,
    String keyPrefix,
  ) async {
    final userId = _requireUserId();
    final rows = values is List
        ? values
              .map((value) => Map<String, dynamic>.from(value as Map))
              .toList()
        : <Map<String, dynamic>>[];
    final existing = await _firestore
        .collection(collection)
        .where('user_id', isEqualTo: userId)
        .get();
    if (existing.docs.length + rows.length > 450) {
      throw StateError('Jumlah item yang akan disimpan melebihi batas.');
    }
    final batch = _firestore.batch();
    for (final document in existing.docs) {
      batch.delete(document.reference);
    }
    for (final row in rows) {
      final identity = [
        row['product_id'],
        row['selected_size'],
        row['selected_color'],
      ].whereType<Object>().join('_');
      final reference = _firestore
          .collection(collection)
          .doc('${keyPrefix}_${userId}_$identity');
      batch.set(reference, {...row, 'id': reference.id, 'user_id': userId});
    }
    await batch.commit();
  }

  Future<void> _reportAppError(Map<String, dynamic> params) async {
    final userId = _requireUserId();
    await _firestore.collection('app_error_logs').add({
      'user_id': userId,
      'source': params['p_source']?.toString() ?? 'unknown',
      'error_code': params['p_error_code']?.toString() ?? 'unknown',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> _registerPushToken(Map<String, dynamic> params) async {
    final userId = _requireUserId();
    final token = params['p_token']?.toString();
    if (token == null || token.isEmpty) {
      throw ArgumentError('Token notifikasi tidak valid.');
    }
    await _firestore.collection('push_tokens').doc(token).set({
      'id': token,
      'token': token,
      'user_id': userId,
      'platform': params['p_platform']?.toString() ?? 'unknown',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> _requestAccountDeletion(Map<String, dynamic> params) async {
    final userId = _requireUserId();
    await _firestore.collection('account_deletion_requests').add({
      'user_id': userId,
      'reason': params['p_reason']?.toString() ?? '',
      'status': 'Menunggu Tinjauan',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> _sendProductCardMessage(Map<String, dynamic> params) async {
    final userId = _requireUserId();
    final conversationId = params['p_conversation_id']?.toString();
    final productId = params['p_product_id']?.toString();
    if (conversationId == null || productId == null) {
      throw ArgumentError('Percakapan atau produk tidak valid.');
    }
    final product = await _firestore
        .collection('products')
        .doc(productId)
        .get();
    if (!product.exists) throw StateError('Produk tidak ditemukan.');
    final conversation = await _firestore
        .collection('support_conversations')
        .doc(conversationId)
        .get();
    if (!conversation.exists ||
        (conversation.data()?['user_id'] != userId && !await _isAdmin())) {
      throw StateError('Percakapan tidak dapat diakses.');
    }
    await _firestore.collection('support_messages').add({
      'conversation_id': conversationId,
      'sender_id': userId,
      'author_role': await _isAdmin() ? 'admin' : 'customer',
      'body': product.data()?['name']?.toString() ?? 'Produk',
      'message_type': 'product',
      'product_id': productId,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> _markSupportMessagesRead(Map<String, dynamic> params) async {
    final userId = _requireUserId();
    final conversationId = params['p_conversation_id']?.toString();
    if (conversationId == null) throw ArgumentError('Percakapan tidak valid.');
    final isAdmin = await _isAdmin();
    final messages = await _firestore
        .collection('support_messages')
        .where('conversation_id', isEqualTo: conversationId)
        .get();
    final batch = _firestore.batch();
    final now = DateTime.now().toUtc().toIso8601String();
    for (final message in messages.docs) {
      final data = message.data();
      if (data['read_at'] == null &&
          (isAdmin
              ? data['author_role'] != 'admin'
              : data['sender_id'] != userId)) {
        batch.update(message.reference, {'read_at': now});
      }
    }
    if (messages.docs.isNotEmpty) await batch.commit();
  }

  Future<String> _createPendingOrder(Map<String, dynamic> params) async {
    final userId = _requireUserId();
    final orderCode = params['p_order_code']?.toString();
    final rawItems = params['p_items'];
    if (orderCode == null || rawItems is! List || rawItems.isEmpty) {
      throw ArgumentError('Rincian pesanan tidak valid.');
    }
    final items = rawItems.map(
      (item) => Map<String, dynamic>.from(item as Map),
    );
    final shippingFee = (params['p_shipping_fee'] as num?)?.toInt() ?? 0;
    final discount = (params['p_discount_amount'] as num?)?.toInt() ?? 0;
    if (shippingFee < 0 || discount < 0) {
      throw ArgumentError('Nilai pembayaran tidak valid.');
    }
    final orderReference = _firestore.collection('orders').doc();
    final orderId = await _firestore.runTransaction<String>((
      transaction,
    ) async {
      var subtotal = 0;
      final orderItems = <Map<String, dynamic>>[];
      for (final item in items) {
        final productId = item['product_id']?.toString();
        final quantity = (item['quantity'] as num?)?.toInt() ?? 0;
        if (productId == null || quantity < 1 || quantity > 99) {
          throw ArgumentError('Jumlah produk dalam pesanan tidak valid.');
        }
        final productReference = _firestore
            .collection('products')
            .doc(productId);
        final product = await transaction.get(productReference);
        final data = product.data();
        if (data == null || data['is_active'] != true) {
          throw StateError('Produk tidak tersedia.');
        }
        final price = (data['price'] as num?)?.toInt();
        if (price == null || price < 0) {
          throw StateError('Harga produk tidak valid.');
        }
        final lineTotal = price * quantity;
        subtotal += lineTotal;
        orderItems.add({
          'product_id': productId,
          'product_name': data['name']?.toString() ?? '',
          'image_path': data['image_path']?.toString() ?? '',
          'price': price,
          'quantity': quantity,
          'selected_size': item['selected_size']?.toString() ?? '',
          'selected_color': item['selected_color']?.toString() ?? '',
          'subtotal': lineTotal,
        });
      }
      if (discount > subtotal) {
        throw ArgumentError('Diskon pesanan tidak valid.');
      }
      final address = Map<String, dynamic>.from(
        params['p_shipping_address'] as Map? ?? const {},
      );
      final now = DateTime.now().toUtc().toIso8601String();
      transaction.set(orderReference, {
        'id': orderReference.id,
        'user_id': userId,
        'order_code': orderCode,
        'status': 'Belum Bayar',
        'payment_status': 'Menunggu Pembayaran',
        'payment_method': params['p_payment_method']?.toString() ?? '',
        'voucher_code': params['p_voucher_code']?.toString() ?? '',
        'subtotal': subtotal,
        'shipping_fee': shippingFee,
        'discount_amount': discount,
        'total': subtotal + shippingFee - discount,
        'shipping_address': address,
        'shipping_quote_id': params['p_shipping_quote_id']?.toString(),
        'items': orderItems,
        'status_history': [
          {
            'status': 'Belum Bayar',
            'description': 'Pesanan dibuat.',
            'created_at': now,
          },
        ],
        'created_at': now,
        'updated_at': now,
      });
      return orderReference.id;
    });
    return orderId;
  }

  Future<void> _confirmOrder(String? orderId) async {
    final userId = _requireUserId();
    if (orderId == null) throw ArgumentError('Nomor pesanan tidak valid.');
    final reference = _firestore.collection('orders').doc(orderId);
    await _firestore.runTransaction((transaction) async {
      final order = await transaction.get(reference);
      final data = order.data();
      if (data == null || data['user_id'] != userId) {
        throw StateError('Pesanan tidak ditemukan.');
      }
      if (data['status'] != 'Belum Bayar') {
        throw StateError('Pesanan tidak lagi menunggu pembayaran.');
      }
      transaction.update(reference, {
        'status': 'Dikemas',
        'payment_status': data['payment_method'] == 'COD (Bayar di Tempat)'
            ? 'Bayar di Tempat'
            : 'Simulasi Berhasil',
        'status_history': [
          ..._statusHistory(data),
          {
            'status': 'Dikemas',
            'description': 'Pembayaran simulasi dikonfirmasi.',
            'created_at': DateTime.now().toUtc().toIso8601String(),
          },
        ],
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    });
  }

  Future<void> _changeOrderStatus(
    String? orderId,
    String status, {
    required Set<String> allowedStatuses,
  }) async {
    final userId = _requireUserId();
    if (orderId == null) throw ArgumentError('Nomor pesanan tidak valid.');
    final reference = _firestore.collection('orders').doc(orderId);
    await _firestore.runTransaction((transaction) async {
      final order = await transaction.get(reference);
      final data = order.data();
      if (data == null || data['user_id'] != userId) {
        throw StateError('Pesanan tidak ditemukan.');
      }
      if (!allowedStatuses.contains(data['status'])) {
        throw StateError('Status pesanan tidak dapat diubah.');
      }
      transaction.update(reference, {
        'status': status,
        if (status == 'Selesai')
          'completed_at': DateTime.now().toUtc().toIso8601String(),
        'status_history': [
          ..._statusHistory(data),
          {
            'status': status,
            'description': 'Status pesanan diperbarui.',
            'created_at': DateTime.now().toUtc().toIso8601String(),
          },
        ],
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    });
  }

  Future<void> _requestOrderReturn(Map<String, dynamic> params) async {
    final userId = _requireUserId();
    final orderId = params['p_order_id']?.toString();
    final reason = params['p_reason']?.toString().trim() ?? '';
    if (orderId == null || reason.length < 10 || reason.length > 300) {
      throw ArgumentError('Alasan retur harus berisi 10–300 karakter.');
    }
    final orderReference = _firestore.collection('orders').doc(orderId);
    final returnReference = _firestore.collection('return_requests').doc();
    await _firestore.runTransaction((transaction) async {
      final order = await transaction.get(orderReference);
      final data = order.data();
      if (data == null ||
          data['user_id'] != userId ||
          data['status'] != 'Selesai') {
        throw StateError('Pesanan belum memenuhi syarat retur.');
      }
      final completedAt = DateTime.tryParse(
        data['completed_at']?.toString() ?? '',
      );
      if (completedAt == null ||
          DateTime.now().isAfter(completedAt.add(const Duration(days: 7)))) {
        throw StateError('Batas pengajuan retur sudah lewat.');
      }
      final request = {
        'id': returnReference.id,
        'order_id': orderId,
        'user_id': userId,
        'reason': reason,
        'status': 'Menunggu Tinjauan',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      };
      transaction.set(returnReference, request);
      transaction.update(orderReference, {
        'return_requests': [request],
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    });
  }

  Future<void> _adminUpdateOrderFulfillment(Map<String, dynamic> params) async {
    await _requireAdmin();
    final orderId = params['p_order_id']?.toString();
    if (orderId == null) throw ArgumentError('Nomor pesanan tidak valid.');
    final reference = _firestore.collection('orders').doc(orderId);
    final order = await reference.get();
    final data = order.data();
    if (data == null) throw StateError('Pesanan tidak ditemukan.');
    final status = params['p_status']?.toString() ?? '';
    await reference.update({
      'status': status,
      'carrier': params['p_carrier'],
      'tracking_number': params['p_tracking_number'],
      'tracking_url': params['p_tracking_url'],
      'status_history': [
        ..._statusHistory(data),
        {
          'status': status,
          'description': 'Status pengiriman diperbarui.',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        },
      ],
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> _adminUpdateVariantStocks(Map<String, dynamic> params) async {
    await _requireAdmin();
    final productId = params['p_product_id']?.toString();
    final variants = params['p_variants'];
    if (productId == null || variants is! List) {
      throw ArgumentError('Data stok produk tidak valid.');
    }
    final batch = _firestore.batch();
    for (final value in variants) {
      final variant = Map<String, dynamic>.from(value as Map);
      final sku = variant['sku']?.toString();
      final stock = (variant['stock'] as num?)?.toInt();
      if (sku == null || stock == null || stock < 0) {
        throw ArgumentError('Data stok varian tidak valid.');
      }
      final query = await _firestore
          .collection('product_variants')
          .where('product_id', isEqualTo: productId)
          .where('sku', isEqualTo: sku)
          .limit(1)
          .get();
      if (query.docs.isEmpty) {
        throw StateError('Varian produk tidak ditemukan.');
      }
      batch.update(query.docs.first.reference, {'stock': stock});
    }
    await batch.commit();
  }

  Future<void> _adminResolveReturn(Map<String, dynamic> params) async {
    await _requireAdmin();
    final requestId = params['p_return_request_id']?.toString();
    if (requestId == null) throw ArgumentError('Permintaan retur tidak valid.');
    final request = _firestore.collection('return_requests').doc(requestId);
    final snapshot = await request.get();
    if (!snapshot.exists) throw StateError('Permintaan retur tidak ditemukan.');
    final status = params['p_approved'] == true ? 'Disetujui' : 'Ditolak';
    await request.update({
      'status': status,
      'reviewed_at': DateTime.now().toUtc().toIso8601String(),
    });
    final orderId = snapshot.data()?['order_id']?.toString();
    if (orderId != null) {
      await _firestore.collection('orders').doc(orderId).update({
        'return_requests': [
          {...?snapshot.data(), 'status': status},
        ],
      });
    }
  }

  Future<void> _adminMarkReturnRefunded(Map<String, dynamic> params) async {
    await _requireAdmin();
    final requestId = params['p_return_request_id']?.toString();
    if (requestId == null) throw ArgumentError('Permintaan retur tidak valid.');
    await _firestore.collection('return_requests').doc(requestId).update({
      'status': 'Selesai',
      'refunded_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<Map<String, dynamic>> _loadDashboardMetrics() async {
    await _requireAdmin();
    final orders = await _firestore.collection('orders').get();
    final products = await _firestore.collection('products').get();
    final returns = await _firestore.collection('return_requests').get();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final month = DateTime(now.year, now.month);
    final paidOrders = orders.docs.where((order) {
      final data = order.data();
      return data['payment_status'] == 'Simulasi Berhasil' ||
          data['payment_status'] == 'Bayar di Tempat' ||
          data['status'] == 'Selesai';
    }).toList();
    int revenueSince(DateTime from) => paidOrders.fold<int>(0, (total, order) {
      final data = order.data();
      final createdAt = DateTime.tryParse(data['created_at']?.toString() ?? '');
      if (createdAt == null || createdAt.isBefore(from)) return total;
      return total + ((data['total'] as num?)?.toInt() ?? 0);
    });
    final dailyRevenue = <Map<String, dynamic>>[];
    for (var daysAgo = 6; daysAgo >= 0; daysAgo--) {
      final day = today.subtract(Duration(days: daysAgo));
      final nextDay = day.add(const Duration(days: 1));
      final amount = paidOrders.fold<int>(0, (total, order) {
        final data = order.data();
        final createdAt = DateTime.tryParse(
          data['created_at']?.toString() ?? '',
        );
        if (createdAt == null ||
            createdAt.isBefore(day) ||
            !createdAt.isBefore(nextDay)) {
          return total;
        }
        return total + ((data['total'] as num?)?.toInt() ?? 0);
      });
      dailyRevenue.add({'date': day.toIso8601String(), 'revenue': amount});
    }
    final pendingReturns = returns.docs
        .where((request) => request.data()['status'] == 'Menunggu Tinjauan')
        .length;
    final pendingRefunds = returns.docs
        .where(
          (request) =>
              request.data()['status'] == 'Disetujui (Menunggu Refund)',
        )
        .length;
    final lowStock = products.docs
        .where((product) => ((product.data()['stock'] as num?) ?? 0) <= 5)
        .map(
          (product) => {
            'id': product.id,
            'name': product.data()['name'] ?? 'Produk',
            'stock': product.data()['stock'] ?? 0,
          },
        )
        .toList();
    return {
      'revenue_today': revenueSince(today),
      'revenue_month': revenueSince(month),
      'orders_today': orders.docs.where((order) {
        final createdAt = DateTime.tryParse(
          order.data()['created_at']?.toString() ?? '',
        );
        return createdAt != null && !createdAt.isBefore(today);
      }).length,
      'pending_orders': orders.docs
          .where((order) => order.data()['status'] == 'Belum Bayar')
          .length,
      'pending_returns': pendingReturns,
      'pending_refunds': pendingRefunds,
      'daily_revenue': dailyRevenue,
      'low_stock': lowStock,
    };
  }

  List<Map<String, dynamic>> _statusHistory(Map<String, dynamic> order) {
    final history = order['status_history'];
    if (history is! List) return [];
    return history
        .whereType<Map>()
        .map((event) => Map<String, dynamic>.from(event))
        .toList();
  }

  Future<void> _seedSampleCatalog() async {
    await _requireAdmin();
    final catalog = _firestore.collection('products');
    final current = await catalog.limit(1).get();
    if (current.docs.isNotEmpty) return;

    final batch = _firestore.batch();
    for (final product in catalog_seed.products) {
      batch.set(catalog.doc(product.id), {
        'id': product.id,
        'name': product.name,
        'category': product.category,
        'image_path': product.imageAsset,
        'description': product.description,
        'detail_description': product.detailDescription,
        'price': product.price,
        'original_price': product.originalPrice,
        'rating': product.rating,
        'review_count': product.reviewCount,
        'sold_count': product.soldCount,
        'stock': product.initialStock,
        'badge': product.badge,
        'available_sizes': product.availableSizes,
        'available_colors': product.availableColors,
        'is_active': true,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
    }
    for (final category in catalog_seed.productCategories.skip(1)) {
      batch.set(_firestore.collection('categories').doc(category), {
        'id': category,
        'name': category,
        'is_active': true,
      });
    }
    await batch.commit();
  }

  FirebaseStorageBucket storageFrom(String bucket) =>
      FirebaseStorageBucket(FirebaseStorage.instance, bucket);

  FirebaseRealtimeChannel channel(String name) =>
      FirebaseRealtimeChannel(_firestore, name);

  Future<void> removeChannel(FirebaseRealtimeChannel channel) =>
      channel.unsubscribe();
}

final firebaseClient = FirebaseClient();

typedef RealtimeChannel = FirebaseRealtimeChannel;

class FirebaseStorageFacade {
  const FirebaseStorageFacade(this._storage);

  final FirebaseStorage _storage;

  FirebaseStorageBucket from(String bucket) =>
      FirebaseStorageBucket(_storage, bucket);
}

enum FirestoreChangeEvent { all, insert, update, delete }

enum FirestoreChangeFilterType { eq }

enum RealtimeSubscribeStatus { subscribed, channelError, closed }

class FirestoreChangeFilter {
  const FirestoreChangeFilter({
    required this.type,
    required this.column,
    required this.value,
  });

  final FirestoreChangeFilterType type;
  final String column;
  final Object? value;
}

class FirebaseRealtimePayload {
  const FirebaseRealtimePayload({
    required this.newRecord,
    required this.oldRecord,
  });

  final Map<String, dynamic> newRecord;
  final Map<String, dynamic> oldRecord;
}

class FirebaseRealtimeChannel {
  FirebaseRealtimeChannel(this._firestore, this.name);

  final FirebaseFirestore _firestore;
  final String name;
  final List<_RealtimeSubscription> _subscriptions = [];
  bool _isSubscribed = false;

  FirebaseRealtimeChannel onFirestoreChanges({
    required FirestoreChangeEvent event,
    required String schema,
    required String table,
    FirestoreChangeFilter? filter,
    required void Function(FirebaseRealtimePayload payload) callback,
  }) {
    _subscriptions.add(
      _RealtimeSubscription(
        event: event,
        table: table,
        filter: filter,
        callback: callback,
      ),
    );
    return this;
  }

  FirebaseRealtimeChannel subscribe([
    void Function(RealtimeSubscribeStatus status, Object? error)? callback,
  ]) {
    if (_isSubscribed) return this;
    _isSubscribed = true;
    try {
      for (final subscription in _subscriptions) {
        Query<Map<String, dynamic>> query = _firestore.collection(
          subscription.table,
        );
        final filter = subscription.filter;
        if (filter != null) {
          query = query.where(filter.column, isEqualTo: filter.value);
        }
        subscription.subscription = query.snapshots().listen(
          (snapshot) {
            for (final change in snapshot.docChanges) {
              final event = switch (change.type) {
                DocumentChangeType.added => FirestoreChangeEvent.insert,
                DocumentChangeType.modified => FirestoreChangeEvent.update,
                DocumentChangeType.removed => FirestoreChangeEvent.delete,
              };
              if (subscription.event != FirestoreChangeEvent.all &&
                  subscription.event != event) {
                continue;
              }
              subscription.callback(
                FirebaseRealtimePayload(
                  newRecord: {
                    if (change.type != DocumentChangeType.removed)
                      ...(change.doc.data() ?? const <String, dynamic>{}),
                    'id': change.doc.id,
                  },
                  oldRecord: change.type == DocumentChangeType.removed
                      ? {
                          ...(change.doc.data() ?? const <String, dynamic>{}),
                          'id': change.doc.id,
                        }
                      : const {},
                ),
              );
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            callback?.call(RealtimeSubscribeStatus.channelError, error);
          },
        );
      }
      callback?.call(RealtimeSubscribeStatus.subscribed, null);
    } on Exception catch (error) {
      callback?.call(RealtimeSubscribeStatus.channelError, error);
    }
    return this;
  }

  Future<void> unsubscribe() async {
    for (final subscription in _subscriptions) {
      await subscription.subscription?.cancel();
    }
    _isSubscribed = false;
  }
}

class _RealtimeSubscription {
  _RealtimeSubscription({
    required this.event,
    required this.table,
    required this.filter,
    required this.callback,
  });

  final FirestoreChangeEvent event;
  final String table;
  final FirestoreChangeFilter? filter;
  final void Function(FirebaseRealtimePayload) callback;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subscription;
}

class FirebaseTableQuery implements Future<dynamic> {
  FirebaseTableQuery(this._firestore, this.collection);

  final FirebaseFirestore _firestore;
  final String collection;
  final List<_QueryFilter> _filters = [];
  final List<_QuerySort> _sorts = [];
  String _operation = 'select';
  Object? _writeData;
  int? _limit;
  bool _returning = false;

  FirebaseTableQuery select([String? columns]) {
    _returning = true;
    return this;
  }

  FirebaseTableQuery eq(String column, Object? value) {
    _filters.add(_QueryFilter(column, 'eq', value));
    return this;
  }

  FirebaseTableQuery neq(String column, Object? value) {
    _filters.add(_QueryFilter(column, 'neq', value));
    return this;
  }

  FirebaseTableQuery inFilter(String column, List<Object?> values) {
    if (values.isNotEmpty) _filters.add(_QueryFilter(column, 'in', values));
    return this;
  }

  FirebaseTableQuery gte(String column, Object value) {
    _filters.add(_QueryFilter(column, 'gte', value));
    return this;
  }

  FirebaseTableQuery lte(String column, Object value) {
    _filters.add(_QueryFilter(column, 'lte', value));
    return this;
  }

  FirebaseTableQuery isFilter(String column, Object? value) {
    _filters.add(_QueryFilter(column, 'is-null', value == null));
    return this;
  }

  FirebaseTableQuery order(String column, {bool ascending = true}) {
    _sorts.add(_QuerySort(column, ascending));
    return this;
  }

  FirebaseTableQuery limit(int value) {
    _limit = value;
    return this;
  }

  FirebaseTableQuery insert(Object values) {
    _operation = 'insert';
    _writeData = values;
    return this;
  }

  FirebaseTableQuery upsert(
    Object values, {
    String? onConflict,
    bool ignoreDuplicates = false,
  }) {
    _operation = 'upsert';
    _writeData = values;
    return this;
  }

  FirebaseTableQuery update(Map<String, dynamic> values) {
    _operation = 'update';
    _writeData = values;
    return this;
  }

  FirebaseTableQuery delete() {
    _operation = 'delete';
    return this;
  }

  Future<Map<String, dynamic>?> maybeSingle() async {
    final rows = await _run() as List<Map<String, dynamic>>;
    if (rows.isEmpty) return null;
    if (rows.length > 1) {
      throw StateError('Expected at most one document in "$collection".');
    }
    return rows.single;
  }

  Future<Map<String, dynamic>> single() async {
    final rows = await _run() as List<Map<String, dynamic>>;
    if (rows.length != 1) {
      throw StateError('Expected exactly one document in "$collection".');
    }
    return rows.single;
  }

  Future<dynamic> _run() async {
    if (_operation == 'insert' || _operation == 'upsert') {
      final records = _asRecords(_writeData);
      final batch = _firestore.batch();
      for (final record in records) {
        final ref = _documentForRecord(record);
        batch.set(ref, record, SetOptions(merge: _operation == 'upsert'));
      }
      await batch.commit();
      return _returning ? records : null;
    }

    final query = await _buildQuery();
    if (_operation == 'select') {
      final snapshot = await query.get();
      final rows = snapshot.docs
          .map((document) => {...document.data(), 'id': document.id})
          .toList();
      return rows;
    }

    final snapshot = await query.get();
    final batch = _firestore.batch();
    final changed = <Map<String, dynamic>>[];
    for (final document in snapshot.docs) {
      if (_operation == 'delete') {
        batch.delete(document.reference);
      } else {
        final values = Map<String, dynamic>.from(_writeData! as Map);
        batch.update(document.reference, values);
        changed.add({...document.data(), ...values, 'id': document.id});
      }
    }
    if (snapshot.docs.isNotEmpty) await batch.commit();
    return _returning ? changed : null;
  }

  Future<Query<Map<String, dynamic>>> _buildQuery() async {
    Query<Map<String, dynamic>> query = _firestore.collection(collection);
    for (final filter in _filters) {
      query = switch (filter.operator) {
        'eq' => query.where(filter.field, isEqualTo: filter.value),
        'neq' => query.where(filter.field, isNotEqualTo: filter.value),
        'in' => query.where(filter.field, whereIn: filter.value as List),
        'gte' => query.where(
          filter.field,
          isGreaterThanOrEqualTo: filter.value,
        ),
        'lte' => query.where(filter.field, isLessThanOrEqualTo: filter.value),
        'is-null' => query.where(filter.field, isNull: filter.value as bool),
        _ => throw UnsupportedError(
          'Filter "${filter.operator}" is unsupported.',
        ),
      };
    }
    final user = firebase_auth.FirebaseAuth.instance.currentUser;
    const userScopedCollections = {
      'addresses',
      'cart_items',
      'favorites',
      'notifications',
      'orders',
      'profiles',
      'push_tokens',
      'recently_viewed_products',
      'support_conversations',
    };
    if (user != null && userScopedCollections.contains(collection)) {
      final ownerField = collection == 'profiles' ? 'id' : 'user_id';
      final alreadyScoped = _filters.any(
        (filter) => filter.field == ownerField,
      );
      if (!alreadyScoped) {
        final admin = await _firestore.collection('admins').doc(user.uid).get();
        if (!admin.exists || admin.data()?['active'] == false) {
          query = query.where(ownerField, isEqualTo: user.uid);
        }
      }
    }
    for (final sort in _sorts) {
      query = query.orderBy(sort.field, descending: !sort.ascending);
    }
    if (_limit case final value?) query = query.limit(value);
    return query;
  }

  List<Map<String, dynamic>> _asRecords(Object? values) {
    if (values is Map) return [Map<String, dynamic>.from(values)];
    if (values is List) {
      return values
          .map((value) => Map<String, dynamic>.from(value as Map))
          .toList();
    }
    throw ArgumentError.value(
      values,
      'values',
      'Expected a map or list of maps.',
    );
  }

  DocumentReference<Map<String, dynamic>> _documentForRecord(
    Map<String, dynamic> record,
  ) {
    final id =
        record['id'] ??
        record['token'] ??
        (record['user_id'] != null && record['product_id'] != null
            ? '${record['user_id']}_${record['product_id']}'
            : record['user_id']) ??
        (record['conversation_id'] != null && record['product_id'] != null
            ? '${record['conversation_id']}_${record['product_id']}'
            : null);
    final ref = id == null
        ? _firestore.collection(collection).doc()
        : _firestore.collection(collection).doc(id.toString());
    record['id'] = ref.id;
    return ref;
  }

  Future<dynamic> _future() => _run();

  @override
  Future<R> then<R>(
    FutureOr<R> Function(dynamic value)? onValue, {
    Function? onError,
  }) {
    if (onValue == null) {
      return _future().then<R>((value) => value as R, onError: onError);
    }
    return _future().then<R>(onValue, onError: onError);
  }

  @override
  Future<dynamic> catchError(
    Function onError, {
    bool Function(Object error)? test,
  }) => _future().catchError(onError, test: test);

  @override
  Future<dynamic> timeout(
    Duration timeLimit, {
    FutureOr<dynamic> Function()? onTimeout,
  }) => _future().timeout(timeLimit, onTimeout: onTimeout);

  @override
  Future<dynamic> whenComplete(FutureOr<void> Function() action) =>
      _future().whenComplete(action);

  @override
  Stream<dynamic> asStream() => _future().asStream();
}

class _QueryFilter {
  const _QueryFilter(this.field, this.operator, this.value);

  final String field;
  final String operator;
  final Object? value;
}

class _QuerySort {
  const _QuerySort(this.field, this.ascending);

  final String field;
  final bool ascending;
}

class FileOptions {
  const FileOptions({this.cacheControl, this.contentType, this.upsert = false});

  final String? cacheControl;
  final String? contentType;
  final bool upsert;
}

class FirebaseStorageBucket {
  FirebaseStorageBucket(this._storage, this.bucket);

  final FirebaseStorage _storage;
  final String bucket;

  Reference _ref(String path) => _storage.ref().child('$bucket/$path');

  Future<String> upload(
    String path,
    File file, {
    FileOptions fileOptions = const FileOptions(),
  }) async {
    await _ref(path).putFile(
      file,
      SettableMetadata(
        cacheControl: fileOptions.cacheControl,
        contentType: fileOptions.contentType,
      ),
    );
    return _ref(path).getDownloadURL();
  }

  Future<List<String>> remove(List<String> paths) async {
    for (final path in paths) {
      await _ref(path).delete();
    }
    return paths;
  }

  Future<String> createSignedUrl(String path, int expiresIn) =>
      _ref(path).getDownloadURL();

  String getPublicUrl(String path) {
    final ref = _ref(path);
    return Uri.https(
      'firebasestorage.googleapis.com',
      '/v0/b/${_storage.ref().bucket}/o/${Uri.encodeComponent(ref.fullPath)}',
      {'alt': 'media'},
    ).toString();
  }
}
