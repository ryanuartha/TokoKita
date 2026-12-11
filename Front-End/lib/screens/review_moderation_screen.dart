import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/review_image_store.dart';
import '../data/supabase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';

class ReviewModerationScreen extends StatefulWidget {
  const ReviewModerationScreen({super.key});

  @override
  State<ReviewModerationScreen> createState() => _ReviewModerationScreenState();
}

class _ReviewModerationScreenState extends State<ReviewModerationScreen> {
  List<Map<String, dynamic>> _reviews = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadReviews());
  }

  Future<void> _loadReviews() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final rows = await supabaseClient
          .from('reviews')
          .select('id, product_id, rating, comment, image_paths, created_at')
          .order('created_at', ascending: false)
          .limit(100);
      if (!mounted) return;
      setState(() {
        _reviews = rows.map((row) => Map<String, dynamic>.from(row)).toList();
        _isLoading = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _error = 'Ulasan tidak bisa dimuat.';
        _isLoading = false;
      });
    }
  }

  Future<void> _deleteReview(Map<String, dynamic> review) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus ulasan?'),
        content: const Text(
          'Ulasan dan foto yang terhubung akan dihapus dari katalog.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final imagePaths =
          (review['image_paths'] as List?)?.whereType<String>().toList() ??
          const <String>[];
      await ReviewImageStore.remove(imagePaths);
      await supabaseClient.from('reviews').delete().eq('id', review['id']);
      await supabaseClient.from('admin_audit_logs').insert({
        'actor_id': supabaseClient.auth.currentUser!.id,
        'action': 'Menghapus ulasan',
        'entity_type': 'reviews',
        'entity_id': review['id'].toString(),
      });
      await _loadReviews();
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ulasan tidak bisa dihapus.')),
      );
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
          'Moderasi Ulasan',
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
            : _reviews.isEmpty
            ? const Center(child: Text('Belum ada ulasan.'))
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _reviews.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, index) {
                  final review = _reviews[index];
                  final imagePaths =
                      (review['image_paths'] as List?)
                          ?.whereType<String>()
                          .toList() ??
                      const <String>[];
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurface,
                      borderRadius: BorderRadius.circular(AppRadii.card),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${review['product_id']} • ${review['rating']} bintang',
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Hapus ulasan',
                              onPressed: () => _deleteReview(review),
                              icon: const Icon(Icons.delete_outline_rounded),
                            ),
                          ],
                        ),
                        if ((review['comment']?.toString() ?? '').isNotEmpty)
                          Text(
                            review['comment'].toString(),
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        if (imagePaths.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 90,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: imagePaths.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (_, imageIndex) => ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  AppRadii.control,
                                ),
                                child: Image.network(
                                  ReviewImageStore.publicUrl(
                                    imagePaths[imageIndex],
                                  ),
                                  width: 90,
                                  height: 90,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}
