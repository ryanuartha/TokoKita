import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/supabase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';
import 'admin_catalog_screen.dart';
import 'admin_activity_screen.dart';
import 'faq_admin_screen.dart';
import 'review_moderation_screen.dart';
import 'seller_operations_screen.dart';
import 'store_settings_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  Map<String, dynamic>? _metrics;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadMetrics());
  }

  Future<void> _loadMetrics() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final result = await supabaseClient.rpc('get_single_vendor_dashboard');
      final metrics = result is Map
          ? Map<String, dynamic>.from(result)
          : Map<String, dynamic>.from(result as Map);
      if (metrics['error'] != null) {
        throw StateError(metrics['error'].toString());
      }
      final alerts = await supabaseClient.rpc('get_operational_alerts');
      if (alerts is Map) {
        metrics['alerts'] = Map<String, dynamic>.from(alerts);
      }
      if (!mounted) return;
      setState(() {
        _metrics = metrics;
        _isLoading = false;
      });
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message.toString();
        _isLoading = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _error = 'Ringkasan toko tidak bisa dimuat. Coba lagi.';
        _isLoading = false;
      });
    }
  }

  String _formatRupiah(Object? value) {
    final digits = (value is num ? value.round() : 0).toString();
    final formatted = digits.replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]}.',
    );
    return 'Rp $formatted';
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
          'Ringkasan Toko',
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
            tooltip: 'Pengaturan toko',
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const StoreSettingsScreen(),
              ),
            ),
            icon: Icon(
              Icons.settings_outlined,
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
                : _error != null
                ? _buildError()
                : RefreshIndicator(
                    onRefresh: _loadMetrics,
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        _buildMetricGrid(),
                        const SizedBox(height: 16),
                        _buildRevenueChart(),
                        const SizedBox(height: 16),
                        _buildLowStock(),
                        const SizedBox(height: 16),
                        _buildOperationalAlerts(),
                        const SizedBox(height: 16),
                        _buildQuickActions(),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            TextButton(onPressed: _loadMetrics, child: const Text('Coba lagi')),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricGrid() {
    final metrics = _metrics ?? const {};
    final items = [
      ('Pendapatan hari ini', _formatRupiah(metrics['revenue_today'])),
      ('Pendapatan bulan ini', _formatRupiah(metrics['revenue_month'])),
      ('Pesanan hari ini', '${metrics['orders_today'] ?? 0}'),
      ('Pesanan perlu diproses', '${metrics['pending_orders'] ?? 0}'),
      ('Retur menunggu tinjauan', '${metrics['pending_returns'] ?? 0}'),
      ('Refund menunggu proses', '${metrics['pending_refunds'] ?? 0}'),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 680 ? 3 : 2;
        final itemWidth = (constraints.maxWidth - (columns - 1) * 10) / columns;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final item in items)
              SizedBox(
                width: itemWidth,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.cardSurface,
                    borderRadius: BorderRadius.circular(AppRadii.card),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.$1,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        item.$2,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildRevenueChart() {
    final entries = ((_metrics?['daily_revenue'] as List?) ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final maxRevenue = entries.fold<int>(
      0,
      (current, item) =>
          (item['revenue'] as num?)?.toInt().clamp(0, 1 << 31) ?? current,
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pendapatan 7 hari terakhir',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final item in entries)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                width: double.infinity,
                                height: maxRevenue == 0
                                    ? 4
                                    : (100 *
                                              ((item['revenue'] as num?)
                                                      ?.toDouble() ??
                                                  0) /
                                              maxRevenue)
                                          .clamp(4, 100),
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _shortDate(item['date']),
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _shortDate(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    return date == null ? '-' : '${date.day}/${date.month}';
  }

  Widget _buildLowStock() {
    final items = ((_metrics?['low_stock'] as List?) ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Stok perlu diperiksa',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Text(
              'Tidak ada varian dengan stok 5 unit atau kurang.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            )
          else
            for (final item in items.take(8))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${item['product_name']} • ${item['sku']}',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Text(
                      '${item['stock']} unit',
                      style: TextStyle(
                        color: AppColors.errorText,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildOperationalAlerts() {
    final alerts =
        (_metrics?['alerts'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final errors = alerts['errors_last_hour'] ?? 0;
    final pendingOrders = alerts['pending_orders'] ?? 0;
    final deletionRequests = alerts['pending_deletion_requests'] ?? 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Peringatan operasional',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$errors error tercatat dalam satu jam terakhir.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          Text(
            '$pendingOrders pesanan masih perlu diproses.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          Text(
            '$deletionRequests permintaan penghapusan akun menunggu tindak lanjut.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        OutlinedButton.icon(
          onPressed: () => Navigator.push<void>(
            context,
            MaterialPageRoute<void>(
              builder: (_) => const SellerOperationsScreen(),
            ),
          ),
          icon: const Icon(Icons.receipt_long_outlined),
          label: const Text('Pesanan dan retur'),
        ),
        OutlinedButton.icon(
          onPressed: () => Navigator.push<void>(
            context,
            MaterialPageRoute<void>(builder: (_) => const AdminCatalogScreen()),
          ),
          icon: const Icon(Icons.inventory_2_outlined),
          label: const Text('Katalog dan stok'),
        ),
        OutlinedButton.icon(
          onPressed: () => Navigator.push<void>(
            context,
            MaterialPageRoute<void>(builder: (_) => const FaqAdminScreen()),
          ),
          icon: const Icon(Icons.help_outline_rounded),
          label: const Text('Pertanyaan umum'),
        ),
        OutlinedButton.icon(
          onPressed: () => Navigator.push<void>(
            context,
            MaterialPageRoute<void>(
              builder: (_) => const AdminActivityScreen(),
            ),
          ),
          icon: const Icon(Icons.history_rounded),
          label: const Text('Riwayat aktivitas'),
        ),
        OutlinedButton.icon(
          onPressed: () => Navigator.push<void>(
            context,
            MaterialPageRoute<void>(
              builder: (_) => const ReviewModerationScreen(),
            ),
          ),
          icon: const Icon(Icons.rate_review_outlined),
          label: const Text('Moderasi ulasan'),
        ),
      ],
    );
  }
}
