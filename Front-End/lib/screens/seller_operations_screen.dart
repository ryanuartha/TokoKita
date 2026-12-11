import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/supabase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';
import '../widgets/order_status_label.dart';
import 'admin_catalog_screen.dart';
import 'admin_activity_screen.dart';

class SellerOperationsScreen extends StatefulWidget {
  const SellerOperationsScreen({super.key});

  @override
  State<SellerOperationsScreen> createState() => _SellerOperationsScreenState();
}

class _SellerOperationsScreenState extends State<SellerOperationsScreen> {
  List<Map<String, dynamic>> _orders = [];
  bool _isLoading = true;
  bool _isUpdating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadOrders());
  }

  Future<void> _loadOrders() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      if (!isSupabaseConfigured || supabaseClient.auth.currentUser == null) {
        throw StateError('Masuk ke akun penjual terlebih dahulu.');
      }

      final isAdmin = await supabaseClient.rpc('is_app_admin');
      if (isAdmin != true) {
        throw StateError('Akun ini belum diberi akses admin pada Supabase.');
      }

      final rows = await supabaseClient
          .from('orders')
          .select(
            'id, order_code, status, payment_status, payment_method, total, created_at, carrier, tracking_number, tracking_url, shipping_status, shipping_shipments(state, tracking_id, waybill_id, courier_company, tracking_url, error_message), return_requests(id, reason, status, created_at)',
          )
          .order('created_at', ascending: false)
          .limit(100);
      if (!mounted) return;
      setState(() {
        _orders = rows.map((row) {
          final order = Map<String, dynamic>.from(row);
          order['returnRequests'] =
              (row['return_requests'] as List? ?? const [])
                  .whereType<Map>()
                  .map((request) => Map<String, dynamic>.from(request))
                  .toList();
          return order;
        }).toList();
        _isLoading = false;
        _isUpdating = false;
      });
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isUpdating = false;
        _error = error.message.toString();
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isUpdating = false;
        _error = 'Pesanan tidak bisa dimuat. Coba lagi.';
      });
    }
  }

  Future<void> _exportOrders() async {
    if (_orders.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum ada pesanan untuk diekspor.')),
      );
      return;
    }
    try {
      final rows = <List<String>>[
        [
          'Nomor Pesanan',
          'Tanggal',
          'Status',
          'Pembayaran',
          'Metode',
          'Total',
          'Kurir',
          'Resi',
        ],
        for (final order in _orders)
          [
            order['order_code']?.toString() ?? '',
            order['created_at']?.toString() ?? '',
            order['status']?.toString() ?? '',
            order['payment_status']?.toString() ?? '',
            order['payment_method']?.toString() ?? '',
            order['total']?.toString() ?? '',
            order['carrier']?.toString() ?? '',
            order['tracking_number']?.toString() ?? '',
          ],
      ];
      final csv = rows.map(_csvRow).join('\n');
      final directory = await getTemporaryDirectory();
      final file = File(
        '${directory.path}/tokokita-orders-${DateTime.now().toIso8601String().replaceAll(':', '-')}.csv',
      );
      await file.writeAsString(csv);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: 'Data pesanan TokoKita',
        ),
      );
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Data pesanan tidak bisa diekspor.')),
      );
    }
  }

  String _csvRow(List<String> values) {
    return values
        .map((value) {
          final escaped = value.replaceAll('"', '""');
          return '"$escaped"';
        })
        .join(',');
  }

  Future<void> _updateFulfillment(
    Map<String, dynamic> order, {
    required String status,
    String? carrier,
    String? trackingNumber,
    String? trackingUrl,
  }) async {
    setState(() {
      _isUpdating = true;
      _error = null;
    });
    try {
      await supabaseClient.rpc(
        'admin_update_order_fulfillment',
        params: {
          'p_order_id': order['id'],
          'p_status': status,
          'p_carrier': carrier,
          'p_tracking_number': trackingNumber,
          'p_tracking_url': trackingUrl,
        },
      );
      await _recordAudit(
        'Memperbarui status pesanan',
        'orders',
        order['id']?.toString(),
        {'status': status},
      );
      await _loadOrders();
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _error = 'Status pengiriman tidak bisa diperbarui.';
      });
    }
  }

  Future<void> _createShipment(Map<String, dynamic> order) async {
    setState(() {
      _isUpdating = true;
      _error = null;
    });
    try {
      await supabaseClient.functions.invoke(
        'biteship-create-shipment',
        body: {'order_id': order['id']},
      );
      await _recordAudit(
        'Membuat pengiriman',
        'orders',
        order['id']?.toString(),
      );
      await _loadOrders();
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _error = 'Pengiriman tidak bisa dibuat di mode uji Biteship: $error';
      });
    }
  }

  Future<void> _resolveReturn(
    Map<String, dynamic> request, {
    required bool approved,
  }) async {
    setState(() {
      _isUpdating = true;
      _error = null;
    });
    try {
      await supabaseClient.rpc(
        'admin_resolve_return_request',
        params: {'p_return_request_id': request['id'], 'p_approved': approved},
      );
      await _recordAudit(
        approved ? 'Menyetujui retur' : 'Menolak retur',
        'return_requests',
        request['id']?.toString(),
      );
      await _loadOrders();
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _error = 'Keputusan retur tidak bisa disimpan.';
      });
    }
  }

  Future<void> _issueRefund(Map<String, dynamic> request) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Proses pengembalian dana di mode uji?'),
        content: const Text(
          'Midtrans akan diminta mengembalikan seluruh nilai pesanan melalui transaksi uji. Setelah permintaan diterima, proses ini tidak bisa dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Proses pengembalian dana'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() {
      _isUpdating = true;
      _error = null;
    });
    try {
      await supabaseClient.functions.invoke(
        'refund-approved-return',
        body: {'return_request_id': request['id']},
      );
      await _recordAudit(
        'Memproses refund',
        'return_requests',
        request['id']?.toString(),
      );
      await _loadOrders();
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _error = 'Pengembalian dana belum terkonfirmasi. Periksa status transaksi sebelum mencoba lagi.';
      });
    }
  }

  Future<void> _markManualRefundCompleted(Map<String, dynamic> request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tandai pengembalian selesai?'),
        content: const Text(
          'Pastikan dana atau barang sudah dikembalikan secara manual di luar aplikasi sebelum melanjutkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sudah dikembalikan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _isUpdating = true;
      _error = null;
    });
    try {
      await supabaseClient.rpc(
        'admin_mark_return_refunded',
        params: {'p_return_request_id': request['id']},
      );
      await _recordAudit(
        'Menandai refund manual selesai',
        'return_requests',
        request['id']?.toString(),
      );
      await _loadOrders();
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isUpdating = false;
        _error = 'Status pengembalian tidak bisa diperbarui.';
      });
    }
  }

  Future<void> _recordAudit(
    String action,
    String entityType,
    String? entityId, [
    Map<String, dynamic> details = const {},
  ]) async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) return;
    await supabaseClient.from('admin_audit_logs').insert({
      'actor_id': user.id,
      'action': action,
      'entity_type': entityType,
      'entity_id': entityId,
      'details': details,
    });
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
          'Operasional Penjual',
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
            tooltip: 'Ekspor pesanan',
            onPressed: _isLoading || _isUpdating ? null : _exportOrders,
            icon: Icon(
              Icons.download_rounded,
              color: AppColors.appBarForeground,
            ),
          ),
          IconButton(
            tooltip: 'Riwayat aktivitas',
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const AdminActivityScreen(),
              ),
            ),
            icon: Icon(
              Icons.history_rounded,
              color: AppColors.appBarForeground,
            ),
          ),
          IconButton(
            tooltip: 'Kelola produk, banner, dan voucher',
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (context) => const AdminCatalogScreen(),
              ),
            ),
            icon: Icon(
              Icons.inventory_2_outlined,
              color: AppColors.appBarForeground,
            ),
          ),
          IconButton(
            tooltip: 'Muat ulang pesanan',
            onPressed: _isLoading || _isUpdating ? null : _loadOrders,
            icon: Icon(
              Icons.refresh_rounded,
              color: AppColors.appBarForeground,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null && _orders.isEmpty
                ? _buildError()
                : _orders.isEmpty
                ? Center(
                    child: Text(
                      'Belum ada pesanan.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_error != null) ...[
                        _buildErrorNotice(),
                        const SizedBox(height: 12),
                      ],
                      for (final order in _orders) ...[
                        _buildOrderCard(order),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> order) {
    final status = order['status'] as String? ?? '';
    final returns = order['returnRequests'] as List<Map<String, dynamic>>;
    final isShipped = status == 'Dikirim';
    final isPacked = status == 'Dikemas';
    final rawShipment = order['shipping_shipments'];
    final shipment = rawShipment is Map
        ? Map<String, dynamic>.from(rawShipment)
        : rawShipment is List && rawShipment.isNotEmpty
        ? Map<String, dynamic>.from(rawShipment.first as Map)
        : null;
    final shipmentState = shipment?['state'] as String?;
    final canBookShipment =
        isPacked && (shipmentState == null || shipmentState == 'failed');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order['order_code'] as String? ?? 'Pesanan',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                orderStatusLabel(status),
                style: TextStyle(
                  color: AppColors.primaryText,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${order['payment_method'] ?? ''} • Rp ${order['total'] ?? 0}',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
          if (order['tracking_number']?.toString().isNotEmpty == true) ...[
            const SizedBox(height: 6),
            Text(
              'Resi: ${order['carrier'] ?? ''} ${order['tracking_number']}',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          ],
          if (order['shipping_status']?.toString().isNotEmpty == true) ...[
            const SizedBox(height: 4),
            Text(
              'Status kurir: ${order['shipping_status']}',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          ],
          if (shipmentState != null) ...[
            const SizedBox(height: 4),
            Text(
              'Booking Biteship: $shipmentState',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          ],
          if (shipment?['error_message']?.toString().isNotEmpty == true) ...[
            const SizedBox(height: 4),
            Text(
              shipment!['error_message'].toString(),
              style: TextStyle(color: AppColors.errorText, fontSize: 13),
            ),
          ],
          if (canBookShipment || isShipped) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _isUpdating
                    ? null
                    : canBookShipment
                    ? () => _createShipment(order)
                    : () => _updateFulfillment(order, status: 'Selesai'),
                child: Text(
                  canBookShipment
                      ? 'Buat pengiriman Biteship Sandbox'
                      : 'Tandai pesanan selesai',
                ),
              ),
            ),
          ],
          for (final request in returns) ...[
            const Divider(height: 24),
            _buildReturnRequest(order, request),
          ],
        ],
      ),
    );
  }

  Widget _buildReturnRequest(
    Map<String, dynamic> order,
    Map<String, dynamic> request,
  ) {
    final status = request['status'] as String? ?? '';
    final canReview = status == 'Menunggu Tinjauan';
    final canRefund = status == 'Disetujui (Menunggu Refund)';
    final paymentMethod = order['payment_method'] as String? ?? '';
    final refundSupported = const {
      'GoPay / QRIS',
      'Kartu Kredit / Debit',
    }.contains(paymentMethod);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Retur: ${orderStatusLabel(status)}',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          request['reason'] as String? ?? '',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        if (canReview) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: _isUpdating
                    ? null
                    : () => _resolveReturn(request, approved: false),
                child: const Text('Tolak retur'),
              ),
              ElevatedButton(
                onPressed: _isUpdating
                    ? null
                    : () => _resolveReturn(request, approved: true),
                child: const Text('Setujui retur'),
              ),
            ],
          ),
        ],
        if (canRefund) ...[
          const SizedBox(height: 8),
          if (refundSupported)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isUpdating ? null : () => _issueRefund(request),
                child: const Text('Refund penuh via Midtrans Sandbox'),
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Metode pembayaran ini tidak mendukung refund otomatis. Selesaikan pengembalian di luar aplikasi terlebih dahulu.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _isUpdating
                        ? null
                        : () => _markManualRefundCompleted(request),
                    child: const Text('Tandai pengembalian manual selesai'),
                  ),
                ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _buildError() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_error!, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          TextButton(onPressed: _loadOrders, child: const Text('Coba lagi')),
        ],
      ),
    ),
  );

  Widget _buildErrorNotice() => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.accentSoft,
      borderRadius: BorderRadius.circular(AppRadii.control),
    ),
    child: Text(
      _error!,
      style: TextStyle(color: AppColors.errorText, fontSize: 13),
    ),
  );
}
