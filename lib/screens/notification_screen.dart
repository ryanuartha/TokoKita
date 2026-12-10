import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/order_status_label.dart';
import 'order_tracking_screen.dart';

class NotificationScreen extends StatelessWidget {
  const NotificationScreen({super.key, required this.orders});

  final List<Map<String, dynamic>> orders;

  List<Map<String, dynamic>> _events() {
    final events = <Map<String, dynamic>>[];
    for (final order in orders) {
      final histories = <List>[
        if (order['statusHistory'] is List) order['statusHistory'] as List,
        if (order['returnRequest'] is Map &&
            (order['returnRequest'] as Map)['history'] is List)
          (order['returnRequest'] as Map)['history'] as List,
      ];
      for (final history in histories) {
        for (final event in history) {
          if (event is! Map || event['status'] is! String) continue;
          events.add({
            ...Map<String, dynamic>.from(event),
            'orderId': order['orderId'],
            'order': order,
          });
        }
      }
    }
    events.sort((left, right) {
      final leftDate = DateTime.tryParse(left['timestamp']?.toString() ?? '');
      final rightDate = DateTime.tryParse(right['timestamp']?.toString() ?? '');
      if (leftDate == null) return rightDate == null ? 0 : 1;
      if (rightDate == null) return -1;
      return rightDate.compareTo(leftDate);
    });
    return events;
  }

  String _formatDate(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '';
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} • $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final events = _events();
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.appBarSurface,
        elevation: 0,
        centerTitle: true,
        toolbarHeight: AppBackButton.toolbarHeight,
        leadingWidth: AppBackButton.leadingWidth,
        title: Text(
          'Notifikasi',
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
        child: events.isEmpty
            ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: const EmptyStateView(
                    icon: Icons.notifications_none_rounded,
                    title: 'Belum ada pembaruan',
                    message: 'Informasi terbaru tentang pesanan Anda akan muncul di sini.',
                    showIcon: false,
                  ),
                ),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: events.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final event = events[index];
                      final order = Map<String, dynamic>.from(
                        event['order'] as Map,
                      );
                      final status = event['status'] as String;
                      return Material(
                        key: ValueKey('notification-card-$index'),
                        color: AppColors.cardSurface,
                        borderRadius: BorderRadius.circular(AppRadii.card),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(AppRadii.card),
                          onTap: () {
                            Navigator.push<void>(
                              context,
                              MaterialPageRoute<void>(
                                builder: (context) => OrderTrackingScreen(
                                  orderId: order['orderId'] as String,
                                  productName: order['productName'] as String,
                                  totalPrice: order['totalPrice'] as String,
                                  status: order['status'] as String,
                                  imageAsset: order['image'] as String,
                                  date: order['date'] as String,
                                  orderData: order,
                                ),
                              ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.notifications_active_outlined,
                                  color: AppColors.primary,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        orderStatusLabel(status),
                                        style: TextStyle(
                                          color: AppColors.textPrimary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Pesanan #${event['orderId']} • ${order['productName']}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: AppColors
                                              .textSecondaryHighContrast,
                                          fontSize: 12,
                                          height: 1.35,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        _formatDate(event['timestamp']),
                                        style: TextStyle(
                                          color: AppColors
                                              .textSecondaryHighContrast,
                                          fontSize: 10,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textMuted,
                                  size: 20,
                                ),
                              ],
                            ),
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
