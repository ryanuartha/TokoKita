import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/supabase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';

class AdminActivityScreen extends StatefulWidget {
  const AdminActivityScreen({super.key});

  @override
  State<AdminActivityScreen> createState() => _AdminActivityScreenState();
}

class _AdminActivityScreenState extends State<AdminActivityScreen> {
  List<Map<String, dynamic>> _auditLogs = [];
  List<Map<String, dynamic>> _stockHistory = [];
  List<Map<String, dynamic>> _deletionRequests = [];
  List<Map<String, dynamic>> _errorLogs = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadActivity());
  }

  Future<void> _loadActivity() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        supabaseClient
            .from('admin_audit_logs')
            .select('action, entity_type, entity_id, details, created_at')
            .order('created_at', ascending: false)
            .limit(100),
        supabaseClient
            .from('account_deletion_requests')
            .select('id, user_id, reason, status, admin_note, created_at')
            .order('created_at', ascending: false)
            .limit(100),
        supabaseClient
            .from('stock_history')
            .select(
              'product_id, sku, previous_stock, new_stock, reason, created_at',
            )
            .order('created_at', ascending: false)
            .limit(100),
        supabaseClient
            .from('app_error_logs')
            .select('source, error_code, created_at')
            .order('created_at', ascending: false)
            .limit(100),
      ]);
      if (!mounted) return;
      setState(() {
        _auditLogs = results[0]
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _deletionRequests = results[1]
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _stockHistory = results[2]
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _errorLogs = results[3]
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
        _isLoading = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _error = 'Riwayat aktivitas tidak bisa dimuat.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.appBarSurface,
          elevation: 0,
          centerTitle: true,
          toolbarHeight: AppBackButton.toolbarHeight,
          leadingWidth: AppBackButton.leadingWidth,
          title: Text(
            'Riwayat Aktivitas',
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
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Admin'),
              Tab(text: 'Perubahan stok'),
              Tab(text: 'Hapus akun'),
              Tab(text: 'Error aplikasi'),
            ],
          ),
        ),
        body: SafeArea(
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
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: _loadActivity,
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : TabBarView(
                  children: [
                    _buildAuditList(),
                    _buildStockList(),
                    _buildDeletionList(),
                    _buildErrorList(),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildErrorList() {
    if (_errorLogs.isEmpty) {
      return const Center(child: Text('Belum ada error aplikasi.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _errorLogs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, index) {
        final item = _errorLogs[index];
        return _activityCard(
          title: item['source']?.toString() ?? 'Aplikasi',
          subtitle: item['error_code']?.toString() ?? 'Error',
          timestamp: item['created_at'],
        );
      },
    );
  }

  Widget _buildDeletionList() {
    if (_deletionRequests.isEmpty) {
      return const Center(
        child: Text('Belum ada permintaan penghapusan akun.'),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _deletionRequests.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, index) {
        final item = _deletionRequests[index];
        final status = item['status']?.toString() ?? '';
        final canProcess = status == 'Menunggu Tinjauan';
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.cardSurface,
            borderRadius: BorderRadius.circular(AppRadii.card),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pengguna ${item['user_id']}',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item['reason']?.toString() ?? '',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Text(
                status,
                style: TextStyle(
                  color: AppColors.primaryText,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (canProcess) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _updateDeletionRequest(item, false),
                        child: const Text('Tolak'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => _updateDeletionRequest(item, true),
                        child: const Text('Tandai Diproses'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _updateDeletionRequest(
    Map<String, dynamic> request,
    bool process,
  ) async {
    try {
      if (process) {
        await supabaseClient
            .from('account_deletion_requests')
            .update({
              'status': 'Diproses',
              'processed_at': DateTime.now().toUtc().toIso8601String(),
              'processed_by': supabaseClient.auth.currentUser!.id,
            })
            .eq('id', request['id']);
        await supabaseClient.functions.invoke(
          'process-account-deletion',
          body: {'request_id': request['id']},
        );
      } else {
        await supabaseClient
            .from('account_deletion_requests')
            .update({
              'status': 'Ditolak',
              'processed_at': DateTime.now().toUtc().toIso8601String(),
              'processed_by': supabaseClient.auth.currentUser!.id,
            })
            .eq('id', request['id']);
      }
      await _loadActivity();
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Status permintaan tidak bisa diperbarui.'),
        ),
      );
    }
  }

  Widget _buildAuditList() {
    if (_auditLogs.isEmpty) {
      return const Center(child: Text('Belum ada aktivitas admin.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _auditLogs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, index) {
        final item = _auditLogs[index];
        return _activityCard(
          title: item['action']?.toString() ?? 'Aktivitas admin',
          subtitle:
              '${item['entity_type'] ?? ''}${item['entity_id'] == null ? '' : ' • ${item['entity_id']}'}',
          timestamp: item['created_at'],
        );
      },
    );
  }

  Widget _buildStockList() {
    if (_stockHistory.isEmpty) {
      return const Center(child: Text('Belum ada perubahan stok.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _stockHistory.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, index) {
        final item = _stockHistory[index];
        return _activityCard(
          title: '${item['product_id']} • ${item['sku'] ?? 'Tanpa SKU'}',
          subtitle:
              '${item['previous_stock']} → ${item['new_stock']} unit • ${item['reason'] ?? ''}',
          timestamp: item['created_at'],
        );
      },
    );
  }

  Widget _activityCard({
    required String title,
    required String subtitle,
    required Object? timestamp,
  }) {
    final date = DateTime.tryParse(timestamp?.toString() ?? '');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          if (date != null) ...[
            const SizedBox(height: 6),
            Text(
              '${date.toLocal().day.toString().padLeft(2, '0')}/${date.toLocal().month.toString().padLeft(2, '0')}/${date.toLocal().year} • ${date.toLocal().hour.toString().padLeft(2, '0')}:${date.toLocal().minute.toString().padLeft(2, '0')}',
              style: TextStyle(color: AppColors.textMuted, fontSize: 10),
            ),
          ],
        ],
      ),
    );
  }
}
