import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/supabase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';
import '../widgets/theme_stable_input.dart';

class FaqAdminScreen extends StatefulWidget {
  const FaqAdminScreen({super.key});

  @override
  State<FaqAdminScreen> createState() => _FaqAdminScreenState();
}

class _FaqAdminScreenState extends State<FaqAdminScreen> {
  List<Map<String, dynamic>> _faqs = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadFaqs());
  }

  Future<void> _loadFaqs() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final rows = await supabaseClient
          .from('support_faqs')
          .select()
          .order('sort_order')
          .order('created_at');
      if (!mounted) return;
      setState(() {
        _faqs = rows.map((row) => Map<String, dynamic>.from(row)).toList();
        _isLoading = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _error = 'Pertanyaan umum tidak bisa dimuat.';
        _isLoading = false;
      });
    }
  }

  Future<void> _editFaq(Map<String, dynamic>? faq) async {
    final question = TextEditingController(
      text: faq?['question']?.toString() ?? '',
    );
    final answer = TextEditingController(
      text: faq?['answer']?.toString() ?? '',
    );
    final sortOrder = TextEditingController(
      text: faq?['sort_order']?.toString() ?? '${_faqs.length + 1}',
    );
    var isActive = faq?['is_active'] != false;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(faq == null ? 'Tambah Pertanyaan' : 'Edit Pertanyaan'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ThemeStableInput(
                  child: TextField(
                    controller: question,
                    decoration: const InputDecoration(labelText: 'Pertanyaan'),
                  ),
                ),
                const SizedBox(height: 12),
                ThemeStableInput(
                  child: TextField(
                    controller: answer,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Jawaban'),
                  ),
                ),
                const SizedBox(height: 12),
                ThemeStableInput(
                  child: TextField(
                    controller: sortOrder,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Urutan'),
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: isActive,
                  onChanged: (value) =>
                      setDialogState(() => isActive = value ?? true),
                  title: const Text('Tampilkan pada pusat bantuan'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    final questionText = question.text.trim();
    final answerText = answer.text.trim();
    final order = int.tryParse(sortOrder.text.trim()) ?? 0;
    question.dispose();
    answer.dispose();
    sortOrder.dispose();
    if (saved != true || !mounted) return;
    if (questionText.length < 5 || answerText.length < 5) {
      _showMessage('Pertanyaan dan jawaban harus memiliki minimal 5 karakter.');
      return;
    }
    try {
      final payload = {
        'question': questionText,
        'answer': answerText,
        'sort_order': order,
        'is_active': isActive,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (faq == null) {
        await supabaseClient.from('support_faqs').insert(payload);
      } else {
        await supabaseClient
            .from('support_faqs')
            .update(payload)
            .eq('id', faq['id']);
      }
      await _recordAudit(faq == null ? 'Menambah FAQ' : 'Memperbarui FAQ');
      await _loadFaqs();
    } on Exception {
      _showMessage('Pertanyaan umum tidak bisa disimpan.');
    }
  }

  Future<void> _deleteFaq(Map<String, dynamic> faq) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus pertanyaan?'),
        content: Text(faq['question']?.toString() ?? ''),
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
    if (confirmed != true) return;
    try {
      await supabaseClient.from('support_faqs').delete().eq('id', faq['id']);
      await _recordAudit('Menghapus FAQ');
      await _loadFaqs();
    } on Exception {
      _showMessage('Pertanyaan umum tidak bisa dihapus.');
    }
  }

  Future<void> _recordAudit(String action) async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) return;
    await supabaseClient.from('admin_audit_logs').insert({
      'actor_id': user.id,
      'action': action,
      'entity_type': 'support_faqs',
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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
          'Kelola Pertanyaan Umum',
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
      floatingActionButton: FloatingActionButton(
        onPressed: () => _editFaq(null),
        tooltip: 'Tambah pertanyaan',
        child: const Icon(Icons.add_rounded),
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
            : _faqs.isEmpty
            ? const Center(child: Text('Belum ada pertanyaan umum.'))
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _faqs.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, index) {
                  final faq = _faqs[index];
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
                                faq['question']?.toString() ?? '',
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Edit',
                              onPressed: () => _editFaq(faq),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            IconButton(
                              tooltip: 'Hapus',
                              onPressed: () => _deleteFaq(faq),
                              icon: const Icon(Icons.delete_outline_rounded),
                            ),
                          ],
                        ),
                        Text(
                          faq['answer']?.toString() ?? '',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          faq['is_active'] == true
                              ? 'Aktif • Urutan ${faq['sort_order']}'
                              : 'Nonaktif • Urutan ${faq['sort_order']}',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}
