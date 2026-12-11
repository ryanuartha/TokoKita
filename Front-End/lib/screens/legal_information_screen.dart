import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/supabase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';

class LegalInformationScreen extends StatefulWidget {
  const LegalInformationScreen({super.key});

  @override
  State<LegalInformationScreen> createState() => _LegalInformationScreenState();
}

class _LegalInformationScreenState extends State<LegalInformationScreen> {
  Map<String, dynamic>? _settings;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSettings());
  }

  Future<void> _loadSettings() async {
    try {
      final rows = await supabaseClient.rpc('get_public_store_settings');
      if (rows is! List || rows.isEmpty) {
        throw StateError('Informasi kebijakan belum tersedia.');
      }
      final row = Map<String, dynamic>.from(rows.first as Map);
      if (!mounted) return;
      setState(() {
        _settings = Map<String, dynamic>.from(row);
        _isLoading = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _error = 'Informasi kebijakan tidak bisa dimuat.';
        _isLoading = false;
      });
    }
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
          'Privasi dan Kebijakan',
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
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_error!, textAlign: TextAlign.center),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _policyCard(
                    'Kebijakan Privasi',
                    _settings?['privacy_policy'],
                  ),
                  const SizedBox(height: 12),
                  _policyCard(
                    'Syarat dan Ketentuan',
                    _settings?['terms_of_service'],
                  ),
                  const SizedBox(height: 12),
                  _policyCard(
                    'Pengembalian dan Retur',
                    _settings?['return_policy'],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Dengan menggunakan ${_settings?['store_name'] ?? 'TokoKita'}, Anda menyetujui kebijakan di atas.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _policyCard(String title, Object? content) {
    final text = content?.toString().trim() ?? '';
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
            title,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            text.isEmpty ? 'Kebijakan ini belum tersedia.' : text,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
