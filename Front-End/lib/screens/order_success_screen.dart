import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../widgets/standard_tap_target.dart';
import 'product_dashboard.dart';

class OrderSuccessScreen extends StatelessWidget {
  const OrderSuccessScreen({
    super.key,
    required this.totalAmount,
    required this.paymentMethod,
    required this.userName,
    required this.userEmail,
    required this.orderId,
    this.isBackendOrder = false,
  });

  final int totalAmount;
  final String paymentMethod;
  final String userName;
  final String userEmail;
  final String orderId;
  final bool isBackendOrder;

  static String _formatRupiah(int value) {
    final valStr = value.toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${valStr.replaceAllMapped(reg, (m) => '${m[1]}.')}';
  }

  Widget _buildSummaryRow(String label, String value, {bool isTotal = false}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: isTotal ? AppColors.priceText : AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: isTotal ? 14 : 12,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final topContentOffset = (constraints.maxHeight * 0.1)
                .clamp(0.0, 144.0)
                .toDouble();
            return SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 960,
                    minHeight: constraints.maxHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Padding(
                          padding: EdgeInsets.only(top: topContentOffset),
                          child: Column(
                            key: const ValueKey('order-success-content'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 90,
                                height: 90,
                                decoration: BoxDecoration(
                                  color: AppColors.accentSoft,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.check_circle_rounded,
                                  color: AppColors.primaryText,
                                  size: 60,
                                ),
                              ),
                              const SizedBox(height: 24),
                              Text(
                                isBackendOrder
                                    ? paymentMethod.contains('COD')
                                          ? 'Pesanan berhasil dikonfirmasi'
                                          : 'Pembayaran berhasil'
                                    : 'Simulasi pesanan berhasil',
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                isBackendOrder
                                    ? paymentMethod.contains('COD')
                                          ? 'Pesanan COD #$orderId tersimpan di akun dan akan diproses. Pembayaran dilakukan saat pesanan diterima.'
                                          : 'Pembayaran Sandbox untuk pesanan #$orderId terkonfirmasi. Pantau status dan pengiriman di Riwayat Pesanan.'
                                    : 'Pesanan simulasi tersimpan di perangkat dengan nomor #$orderId. Tidak ada pembayaran yang diproses atau barang yang dikirim.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 32),
                              Container(
                                key: const ValueKey('order-summary-card'),
                                width: double.infinity,
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: AppColors.cardSurface,
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.card,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    _buildSummaryRow('Nomor pesanan', orderId),
                                    const SizedBox(height: 12),
                                    Divider(color: AppColors.border),
                                    const SizedBox(height: 12),
                                    _buildSummaryRow(
                                      'Metode yang dipilih',
                                      paymentMethod,
                                    ),
                                    const SizedBox(height: 12),
                                    Divider(color: AppColors.border),
                                    const SizedBox(height: 12),
                                    _buildSummaryRow(
                                      'Total belanja',
                                      _formatRupiah(totalAmount),
                                      isTotal: true,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 32),
                        StandardTapTarget(
                          onTap: () {
                            Navigator.pushAndRemoveUntil(
                              context,
                              MaterialPageRoute<void>(
                                builder: (context) => ProductDashboard(
                                  userName: userName,
                                  userEmail: userEmail,
                                ),
                              ),
                              (route) => false,
                            );
                          },
                          child: Ink(
                            key: const ValueKey('order-success-cta'),
                            width: double.infinity,
                            height: AppSpacing.ctaHeight,
                            decoration: BoxDecoration(
                              color: AppColors.primaryActionSurface,
                              borderRadius: BorderRadius.circular(
                                AppRadii.control,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                'Kembali ke Beranda',
                                style: AppTypography.authButtonLabel.copyWith(
                                  color: AppColors.primaryForeground,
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
            );
          },
        ),
      ),
    );
  }
}
