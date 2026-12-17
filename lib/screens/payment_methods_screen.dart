import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';
import '../widgets/standard_tap_target.dart';

class PaymentMethodsScreen extends StatefulWidget {
  const PaymentMethodsScreen({
    super.key,
    this.initialMethod = 'GoPay / QRIS',
    this.accountScope = 'guest',
    this.onMethodSelected,
  });

  final String initialMethod;
  final String accountScope;
  final ValueChanged<String>? onMethodSelected;

  @override
  State<PaymentMethodsScreen> createState() => _PaymentMethodsScreenState();
}

class _PaymentMethodsScreenState extends State<PaymentMethodsScreen> {
  late String _selectedMethod = widget.initialMethod;

  final List<Map<String, dynamic>> _methods = [
    {
      'name': 'GoPay / QRIS',
      'desc': 'Bayar dengan GoPay atau QRIS',
      'icon': Icons.qr_code_rounded,
    },
    {
      'name': 'Transfer Bank BCA',
      'desc': 'Transfer melalui Bank BCA',
      'icon': Icons.account_balance_rounded,
    },
    {
      'name': 'COD (Bayar di Tempat)',
      'desc': 'Bayar saat pesanan diterima',
      'icon': Icons.local_shipping_rounded,
    },
    {
      'name': 'Kartu Kredit / Debit',
      'desc': 'Bayar dengan kartu kredit atau debit',
      'icon': Icons.credit_card_rounded,
    },
  ];

  Future<void> _selectMethod(String method) async {
    if (!mounted) return;
    setState(() => _selectedMethod = method);
    widget.onMethodSelected?.call(method);
    AppMotion.showSnackBar(
      context,
      SnackBar(content: Text('Metode pembayaran diubah ke $method.')),
    );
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
          'Metode Pembayaran',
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
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _methods.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final method = _methods[index];
                final methodName = method['name'] as String;
                final isSelected = _selectedMethod == methodName;

                return StandardTapTarget(
                  onTap: () => _selectMethod(methodName),
                  borderRadius: BorderRadius.circular(AppRadii.card),
                  child: Ink(
                    key: ValueKey('payment-method-$index'),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurface,
                      borderRadius: BorderRadius.circular(AppRadii.card),
                      border: isSelected
                          ? Border.all(color: AppColors.borderFocused, width: 1)
                          : null,
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            method['icon'] as IconData,
                            color: AppColors.primaryText,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                method['name'] as String,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                method['desc'] as String,
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isSelected)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.accentSoft,
                              borderRadius: BorderRadius.circular(
                                AppRadii.control,
                              ),
                            ),
                            child: Text(
                              'Aktif',
                              style: TextStyle(
                                color: AppColors.primaryText,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
