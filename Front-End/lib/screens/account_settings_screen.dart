import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/local_session_store.dart';
import '../data/supabase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radii.dart';
import '../theme/app_typography.dart';
import '../widgets/app_back_button.dart';
import '../widgets/standard_tap_target.dart';
import '../widgets/theme_stable_input.dart';
import 'legal_information_screen.dart';

class AccountSettingsScreen extends StatefulWidget {
  const AccountSettingsScreen({
    super.key,
    this.accountScope = 'guest',
    this.initialName = '',
    this.userEmail = '',
  });

  final String accountScope;
  final String initialName;
  final String userEmail;

  @override
  State<AccountSettingsScreen> createState() => _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends State<AccountSettingsScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    try {
      final user = isSupabaseConfigured
          ? supabaseClient.auth.currentUser
          : null;
      if (isSupabaseConfigured && user == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }
      final prefs = isSupabaseConfigured
          ? null
          : await SharedPreferences.getInstance();
      var name =
          prefs?.getString(
            LocalSessionStore.profileNameKey(widget.accountScope),
          ) ??
          widget.initialName;
      var phone =
          prefs?.getString(
            LocalSessionStore.profilePhoneKey(widget.accountScope),
          ) ??
          '';
      if (user != null) {
        final profile = await supabaseClient
            .from('profiles')
            .select('full_name, phone, email')
            .eq('id', user.id)
            .maybeSingle();
        if (profile != null) {
          name = profile['full_name']?.toString() ?? name;
          phone = profile['phone']?.toString() ?? phone;
        }
      }
      if (!mounted) return;
      setState(() {
        _nameController.text = name;
        _emailController.text = user?.email ?? widget.userEmail;
        _phoneController.text = phone;
        _isLoading = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppMotion.showSnackBar(
        context,
        const SnackBar(content: Text('Profil tidak bisa dimuat. Coba lagi.')),
      );
    }
  }

  Future<void> _saveUserData() async {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final phoneDigits = phone.replaceAll(RegExp(r'\D'), '');
    if (name.isEmpty) {
      AppMotion.showSnackBar(
        context,
        const SnackBar(content: Text('Nama lengkap wajib diisi.')),
      );
      return;
    }

    if (phoneDigits.length < 9 || phoneDigits.length > 15) {
      AppMotion.showSnackBar(
        context,
        const SnackBar(
          content: Text('Masukkan nomor telepon yang valid (9–15 digit).'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final user = isSupabaseConfigured
          ? supabaseClient.auth.currentUser
          : null;
      if (isSupabaseConfigured && user == null) {
        if (mounted) {
          setState(() => _isSaving = false);
          AppMotion.showSnackBar(
            context,
            const SnackBar(content: Text('Masuk dulu untuk mengubah profil.')),
          );
        }
        return;
      }
      if (user != null) {
        final updatedProfile = await supabaseClient
            .from('profiles')
            .update({'full_name': name, 'phone': phone})
            .eq('id', user.id)
            .select('id');
        if (updatedProfile.isEmpty) {
          throw Exception('Profil Supabase tidak ditemukan.');
        }
      }
      if (!isSupabaseConfigured) {
        final prefs = await SharedPreferences.getInstance();
        final savedName = await prefs.setString(
          LocalSessionStore.profileNameKey(widget.accountScope),
          name,
        );
        final savedPhone = await prefs.setString(
          LocalSessionStore.profilePhoneKey(widget.accountScope),
          phone,
        );
        if (!savedName || !savedPhone) {
          throw Exception('Profil belum tersimpan.');
        }
      }
      if (!mounted) return;
      AppMotion.showSnackBar(
        context,
        const SnackBar(content: Text('Profil berhasil disimpan.')),
      );
      Navigator.pop(context);
    } on Exception {
      if (!mounted) return;
      setState(() => _isSaving = false);
      AppMotion.showSnackBar(
        context,
        const SnackBar(content: Text('Perubahan belum tersimpan. Coba lagi.')),
      );
    }
  }

  Future<void> _requestAccountDeletion() async {
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Minta penghapusan akun?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Permintaan akan ditinjau oleh toko. Akun belum langsung dihapus dan data pesanan dapat dipertahankan untuk kewajiban pencatatan.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Alasan penghapusan',
                hintText: 'Tuliskan alasan singkat',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Kirim Permintaan'),
          ),
        ],
      ),
    );
    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (confirmed != true || !mounted) return;
    if (reason.length < 5) {
      AppMotion.showSnackBar(
        context,
        const SnackBar(content: Text('Tuliskan alasan minimal 5 karakter.')),
      );
      return;
    }
    try {
      await supabaseClient.rpc(
        'request_account_deletion',
        params: {'p_reason': reason},
      );
      if (!mounted) return;
      AppMotion.showSnackBar(
        context,
        const SnackBar(
          content: Text('Permintaan penghapusan akun telah dikirim.'),
        ),
      );
    } on Exception {
      if (!mounted) return;
      AppMotion.showSnackBar(
        context,
        const SnackBar(
          content: Text('Permintaan tidak bisa dikirim. Coba lagi.'),
        ),
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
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
          'Pengaturan Akun',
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
        bottom: true,
        child: _isLoading
            ? Center(child: CircularProgressIndicator(color: AppColors.primary))
            : isSupabaseConfigured && supabaseClient.auth.currentUser == null
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Masuk untuk mengelola profil.'),
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          key: const ValueKey('account-settings-card'),
                          decoration: BoxDecoration(
                            color: AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(AppRadii.card),
                          ),
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Informasi Profil',
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 16),
                              const Text(
                                'Nama Lengkap',
                                style: TextStyle(
                                  fontWeight: FontWeight.w500,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 6),
                              ThemeStableInput(
                                child: TextField(
                                  controller: _nameController,
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: AppColors.inputSurface,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.control,
                                      ),
                                      borderSide: BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.control,
                                      ),
                                      borderSide: BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.control,
                                      ),
                                      borderSide: BorderSide(
                                        color: AppColors.borderFocused,
                                        width: 1,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              const Text(
                                'Alamat Email',
                                style: TextStyle(
                                  fontWeight: FontWeight.w500,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 6),
                              ThemeStableInput(
                                child: TextField(
                                  controller: _emailController,
                                  keyboardType: TextInputType.emailAddress,
                                  readOnly: true,
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: AppColors.inputSurface,
                                    helperText: 'Alamat email tidak bisa diubah dari sini.',
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.control,
                                      ),
                                      borderSide: BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.control,
                                      ),
                                      borderSide: BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.control,
                                      ),
                                      borderSide: BorderSide(
                                        color: AppColors.borderFocused,
                                        width: 1,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              const Text(
                                'Nomor Telepon',
                                style: TextStyle(
                                  fontWeight: FontWeight.w500,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 6),
                              ThemeStableInput(
                                child: TextField(
                                  controller: _phoneController,
                                  keyboardType: TextInputType.phone,
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: AppColors.inputSurface,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.control,
                                      ),
                                      borderSide: BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.control,
                                      ),
                                      borderSide: BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.control,
                                      ),
                                      borderSide: BorderSide(
                                        color: AppColors.borderFocused,
                                        width: 1,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),
                              StandardTapTarget(
                                onTap: _isSaving ? null : _saveUserData,
                                child: Ink(
                                  key: const ValueKey(
                                    'account-settings-save-cta',
                                  ),
                                  width: double.infinity,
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
                                          : 'Simpan Perubahan',
                                      style: AppTypography.authButtonLabel
                                          .copyWith(
                                            color: AppColors.primaryForeground,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              OutlinedButton.icon(
                                onPressed: () => Navigator.push<void>(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const LegalInformationScreen(),
                                  ),
                                ),
                                icon: const Icon(Icons.policy_outlined),
                                label: const Text('Privasi dan Kebijakan'),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: _requestAccountDeletion,
                                icon: const Icon(Icons.delete_outline_rounded),
                                label: const Text('Minta Penghapusan Akun'),
                              ),
                            ],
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
}
