import 'package:material_ui/material_ui.dart';

import '../data/supabase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';
import 'chat_admin_screen.dart';

class HelpCenterScreen extends StatelessWidget {
  const HelpCenterScreen({super.key, this.accountScope = 'guest'});

  final String accountScope;

  @override
  Widget build(BuildContext context) {
    final isAuthenticated =
        isSupabaseConfigured && supabaseClient.auth.currentUser != null;
    final remoteSupportAvailable = isAuthenticated;
    final List<Map<String, String>> faqs = [
      {
        'q': 'Bagaimana cara melihat status pesanan?',
        'a': 'Buka Profil, lalu pilih Riwayat Pesanan. Ketuk salah satu pesanan untuk melihat rincian dan pembaruan statusnya.',
      },
      {
        'q': 'Metode pembayaran apa saja yang tersedia?',
        'a': 'GoPay / QRIS, transfer BCA, dan kartu tersedia melalui Midtrans Sandbox. COD dicatat di akun dan diproses manual.',
      },
      {
        'q': 'Bagaimana cara mengajukan pengembalian barang?',
        'a': 'Buka rincian pesanan yang sudah selesai dan ajukan retur maksimal 7 hari. Pengajuan tersimpan di akun dan ditinjau petugas.',
      },
      {
        'q': 'Bagaimana mengetahui keaslian dan garansi produk?',
        'a': 'Periksa informasi pada halaman produk. Gunakan chat bantuan untuk menghubungi petugas.',
      },
    ];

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
                                  ? 'Pesan tersimpan pada akun Anda dan dapat dibalas petugas.'
                                  : isSupabaseConfigured
                                  ? 'Masuk untuk menghubungi petugas melalui chat.'
                                  : 'Asisten Demo menjawab pertanyaan umum secara otomatis. Chat belum terhubung ke petugas.',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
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
                            builder: (context) =>
                                ChatAdminScreen(accountScope: accountScope),
                          ),
                        ),
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                  label: Text(
                    remoteSupportAvailable
                        ? 'Chat dengan petugas'
                        : isSupabaseConfigured
                        ? 'Masuk untuk chat'
                        : 'Tanya Asisten Demo',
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
                ...faqs.asMap().entries.map(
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
                          fontSize: 12,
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
                              fontSize: 12,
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
