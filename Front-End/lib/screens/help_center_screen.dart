import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/supabase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';
import 'chat_admin_screen.dart';

class HelpCenterScreen extends StatefulWidget {
  const HelpCenterScreen({super.key, this.accountScope = 'guest'});

  final String accountScope;

  @override
  State<HelpCenterScreen> createState() => _HelpCenterScreenState();
}

class _HelpCenterScreenState extends State<HelpCenterScreen> {
  static const _fallbackFaqs = [
    {
      'q': 'Bagaimana cara melihat status pesanan?',
      'a': 'Buka Profil, pilih Riwayat Pesanan, lalu ketuk pesanan yang ingin dilihat.',
    },
    {
      'q': 'Metode pembayaran apa saja yang tersedia?',
      'a': 'Kamu bisa membayar dengan GoPay/QRIS, transfer BCA, kartu, atau COD. Pembayaran online memakai Midtrans Sandbox.',
    },
    {
      'q': 'Bagaimana cara mengajukan pengembalian barang?',
      'a': 'Buka rincian pesanan, lalu ajukan retur maksimal 7 hari setelah pesanan diterima. Pengajuan akan ditinjau oleh tim toko.',
    },
    {
      'q': 'Bagaimana mengetahui keaslian dan garansi produk?',
      'a': 'Cek keterangan pada halaman produk. Jika masih ada yang ingin ditanyakan, hubungi tim toko lewat chat bantuan.',
    },
  ];

  List<Map<String, String>> _faqs = _fallbackFaqs
      .map((item) => Map<String, String>.from(item))
      .toList();

  @override
  void initState() {
    super.initState();
    unawaited(_loadFaqs());
  }

  Future<void> _loadFaqs() async {
    if (!isSupabaseConfigured) return;
    try {
      final rows = await supabaseClient
          .from('support_faqs')
          .select('question, answer')
          .eq('is_active', true)
          .order('sort_order')
          .order('created_at');
      if (!mounted || rows.isEmpty) return;
      setState(() {
        _faqs = rows
            .map(
              (row) => {
                'q': row['question']?.toString() ?? '',
                'a': row['answer']?.toString() ?? '',
              },
            )
            .where((item) => item['q']!.isNotEmpty && item['a']!.isNotEmpty)
            .toList();
      });
    } on Exception catch (error, stackTrace) {
      debugPrint('Unable to load support FAQs: $error\n$stackTrace');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAuthenticated =
        isSupabaseConfigured && supabaseClient.auth.currentUser != null;
    final remoteSupportAvailable = isAuthenticated;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.appBarSurface,
        elevation: 0,
        centerTitle: true,
        toolbarHeight: AppBackButton.toolbarHeight,
        leadingWidth: AppBackButton.leadingWidth,
        title: Text(
          'Pusat Bantuan',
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
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  key: const ValueKey('help-contact-card'),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.cardSurface,
                    borderRadius: BorderRadius.circular(AppRadii.card),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.accentSoft,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.support_agent_rounded,
                          color: AppColors.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Bantuan TokoKita',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              remoteSupportAvailable
                                  ? 'Pesan tersimpan di akun dan akan dibalas lewat chat ini.'
                                  : isSupabaseConfigured
                                  ? 'Masuk untuk menghubungi tim toko lewat chat.'
                                  : 'Mode demo: jawaban otomatis hanya membantu pertanyaan umum. Pesan belum diteruskan ke tim toko.',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  key: const ValueKey('help-start-chat'),
                  onPressed: isSupabaseConfigured && !isAuthenticated
                      ? null
                      : () => Navigator.push<void>(
                          context,
                          MaterialPageRoute<void>(
                            builder: (context) => ChatAdminScreen(
                              accountScope: widget.accountScope,
                            ),
                          ),
                        ),
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                  label: Text(
                    remoteSupportAvailable
                        ? 'Chat dengan tim toko'
                        : isSupabaseConfigured
                        ? 'Masuk untuk chat'
                        : 'Tanya di mode demo',
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Pertanyaan yang sering diajukan',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                ..._faqs.asMap().entries.map(
                  (entry) => Container(
                    key: ValueKey('help-faq-${entry.key}'),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurface,
                      borderRadius: BorderRadius.circular(AppRadii.card),
                    ),
                    child: ExpansionTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadii.card),
                      ),
                      collapsedShape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadii.card),
                      ),
                      title: Text(
                        entry.value['q']!,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: Text(
                            entry.value['a']!,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
