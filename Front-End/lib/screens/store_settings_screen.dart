import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/supabase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';
import '../widgets/standard_tap_target.dart';
import '../widgets/theme_stable_input.dart';

class StoreSettingsScreen extends StatefulWidget {
  const StoreSettingsScreen({super.key});

  @override
  State<StoreSettingsScreen> createState() => _StoreSettingsScreenState();
}

class _StoreSettingsScreenState extends State<StoreSettingsScreen> {
  final _storeName = TextEditingController();
  final _description = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _postalCode = TextEditingController();
  final _hours = TextEditingController();
  final _returnPolicy = TextEditingController();
  final _privacyPolicy = TextEditingController();
  final _terms = TextEditingController();
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSettings());
  }

  Future<void> _loadSettings() async {
    try {
      final row = await supabaseClient
          .from('store_settings')
          .select()
          .eq('id', 1)
          .single();
      if (!mounted) return;
      _storeName.text = row['store_name']?.toString() ?? '';
      _description.text = row['description']?.toString() ?? '';
      _email.text = row['contact_email']?.toString() ?? '';
      _phone.text = row['contact_phone']?.toString() ?? '';
      _address.text = row['address']?.toString() ?? '';
      _postalCode.text = row['postal_code']?.toString() ?? '';
      _hours.text = row['operating_hours']?.toString() ?? '';
      _returnPolicy.text = row['return_policy']?.toString() ?? '';
      _privacyPolicy.text = row['privacy_policy']?.toString() ?? '';
      _terms.text = row['terms_of_service']?.toString() ?? '';
      setState(() {
        _isLoading = false;
        _error = null;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Pengaturan toko tidak bisa dimuat.';
      });
    }
  }

  Future<void> _saveSettings() async {
    final postalCode = _postalCode.text.trim();
    if (_storeName.text.trim().isEmpty) {
      _showMessage('Nama toko wajib diisi.');
      return;
    }
    if (postalCode.isNotEmpty && !RegExp(r'^[0-9]{5}$').hasMatch(postalCode)) {
      _showMessage('Kode pos harus terdiri dari 5 angka.');
      return;
    }
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final isAdmin = await supabaseClient.rpc('is_app_admin');
      if (isAdmin != true) {
        throw StateError('Akun ini tidak memiliki akses admin.');
      }
      await supabaseClient
          .from('store_settings')
          .update({
            'store_name': _storeName.text.trim(),
            'description': _description.text.trim(),
            'contact_email': _email.text.trim(),
            'contact_phone': _phone.text.trim(),
            'address': _address.text.trim(),
            'postal_code': postalCode.isEmpty ? null : postalCode,
            'operating_hours': _hours.text.trim(),
            'return_policy': _returnPolicy.text.trim(),
            'privacy_policy': _privacyPolicy.text.trim(),
            'terms_of_service': _terms.text.trim(),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', 1);
      await supabaseClient.from('admin_audit_logs').insert({
        'actor_id': supabaseClient.auth.currentUser!.id,
        'action': 'Memperbarui pengaturan toko',
        'entity_type': 'store_settings',
        'entity_id': '1',
      });
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showMessage('Pengaturan toko berhasil disimpan.');
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showMessage(error.message.toString());
    } on Exception {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showMessage('Pengaturan toko tidak bisa disimpan. Coba lagi.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    for (final controller in [
      _storeName,
      _description,
      _email,
      _phone,
      _address,
      _postalCode,
      _hours,
      _returnPolicy,
      _privacyPolicy,
      _terms,
    ]) {
      controller.dispose();
    }
    super.dispose();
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
          'Pengaturan Toko',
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
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _loadSettings,
                        child: const Text('Coba lagi'),
                      ),
                    ],
                  ),
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _section('Informasi toko', [
                          _field('Nama toko', _storeName),
                          _field('Deskripsi', _description, maxLines: 3),
                          _field('Email kontak', _email),
                          _field(
                            'Nomor telepon',
                            _phone,
                            keyboardType: TextInputType.phone,
                          ),
                          _field('Alamat gudang', _address, maxLines: 3),
                          _field(
                            'Kode pos gudang',
                            _postalCode,
                            keyboardType: TextInputType.number,
                          ),
                          _field('Jam operasional', _hours, maxLines: 2),
                        ]),
                        const SizedBox(height: 16),
                        _section('Kebijakan', [
                          _field(
                            'Kebijakan pengembalian',
                            _returnPolicy,
                            maxLines: 5,
                          ),
                          _field(
                            'Kebijakan privasi',
                            _privacyPolicy,
                            maxLines: 5,
                          ),
                          _field('Syarat dan ketentuan', _terms, maxLines: 5),
                        ]),
                        const SizedBox(height: 16),
                        StandardTapTarget(
                          onTap: _isSaving ? null : _saveSettings,
                          child: Ink(
                            height: 48,
                            decoration: BoxDecoration(
                              color: AppColors.primaryActionSurface,
                              borderRadius: BorderRadius.circular(
                                AppRadii.control,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                _isSaving
                                    ? 'Menyimpan...'
                                    : 'Simpan Pengaturan',
                                style: TextStyle(
                                  color: AppColors.primaryForeground,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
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
    );
  }

  Widget _section(String title, List<Widget> fields) {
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
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          for (var index = 0; index < fields.length; index++) ...[
            fields[index],
            if (index != fields.length - 1) const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        ThemeStableInput(
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            maxLines: maxLines,
            decoration: InputDecoration(
              filled: true,
              fillColor: AppColors.inputSurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadii.control),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
