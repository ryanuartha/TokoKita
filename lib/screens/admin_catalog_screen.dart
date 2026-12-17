import 'package:material_ui/material_ui.dart';

import '../data/firebase_client.dart';
import '../models/product.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import '../widgets/app_back_button.dart';
import '../widgets/theme_stable_input.dart';

class AdminCatalogScreen extends StatefulWidget {
  const AdminCatalogScreen({super.key});

  @override
  State<AdminCatalogScreen> createState() => _AdminCatalogScreenState();
}

class _AdminCatalogScreenState extends State<AdminCatalogScreen> {
  static const _tabs = ['Produk', 'Banner', 'Voucher', 'Kategori'];
  static const _paymentMethods = [
    'GoPay / QRIS',
    'Transfer Bank BCA',
    'Kartu Kredit / Debit',
    'COD (Bayar di Tempat)',
  ];

  final List<Map<String, dynamic>> _products = [];
  final List<Map<String, dynamic>> _promotions = [];
  final List<Map<String, dynamic>> _vouchers = [];
  final List<Map<String, dynamic>> _categories = [];
  int _selectedTab = 0;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      if (!isFirebaseConfigured || firebaseClient.auth.currentUser == null) {
        throw StateError('Masuk ke akun admin untuk mengelola katalog.');
      }
      final isAdmin = await firebaseClient.rpc('is_app_admin');
      if (isAdmin != true) {
        throw StateError('Akun ini belum diberi akses admin di Firebase.');
      }
      final results = await Future.wait([
        firebaseClient.from('products').select().order('name'),
        firebaseClient.from('promotions').select().order('sort_order'),
        firebaseClient.from('vouchers').select().order('code'),
        firebaseClient
            .from('categories')
            .select()
            .order('sort_order')
            .order('name'),
      ]);
      if (!mounted) return;
      _products
        ..clear()
        ..addAll(results[0].map((row) => Map<String, dynamic>.from(row)));
      _promotions
        ..clear()
        ..addAll(results[1].map((row) => Map<String, dynamic>.from(row)));
      _vouchers
        ..clear()
        ..addAll(results[2].map((row) => Map<String, dynamic>.from(row)));
      _categories
        ..clear()
        ..addAll(results[3].map((row) => Map<String, dynamic>.from(row)));
      setState(() {
        _isLoading = false;
        _error = null;
      });
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = error.message.toString();
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Katalog tidak bisa dimuat: $error';
      });
    }
  }

  List<Map<String, dynamic>> get _visibleRecords => switch (_selectedTab) {
    0 => _products,
    1 => _promotions,
    2 => _vouchers,
    _ => _categories,
  };

  String get _tableName => switch (_selectedTab) {
    0 => 'products',
    1 => 'promotions',
    2 => 'vouchers',
    _ => 'categories',
  };

  String get _primaryKey => switch (_selectedTab) {
    0 => 'id',
    1 => 'id',
    2 => 'code',
    _ => 'name',
  };

  String get _activeKey => _selectedTab == 0 ? 'is_active' : 'active';

  String _recordTitle(Map<String, dynamic> record) => switch (_selectedTab) {
    0 => record['name']?.toString() ?? record['id'].toString(),
    1 => record['headline']?.toString() ?? record['id'].toString(),
    2 => record['code']?.toString() ?? '',
    _ => record['name']?.toString() ?? '',
  };

  String _recordSubtitle(Map<String, dynamic> record) => switch (_selectedTab) {
    0 =>
      '${record['category']} • Rp${record['price']} • stok SKU ${record['stock']} • ${record['weight_grams']} g',
    1 => '${record['tag']} • ${record['voucher_code'] ?? 'tanpa voucher'}',
    2 =>
      '${record['description']} • ${record['discount_type']} • terpakai ${record['redemption_count']}/${record['max_redemptions'] ?? '∞'}',
    _ => 'Urutan ${record['sort_order']}',
  };

  List<_EditorField> _fieldsForTab(Map<String, dynamic>? record) {
    if (_selectedTab == 0) {
      return [
        _EditorField(
          'id',
          'ID produk',
          required: true,
          readOnly: record != null,
        ),
        const _EditorField('name', 'Nama produk', required: true),
        const _EditorField('category', 'Kategori', required: true),
        const _EditorField('image_path', 'Path/URL gambar', required: true),
        const _EditorField('description', 'Deskripsi singkat', multiline: true),
        const _EditorField(
          'detail_description',
          'Deskripsi lengkap',
          multiline: true,
        ),
        const _EditorField(
          'price',
          'Harga (angka)',
          required: true,
          kind: 'integer',
        ),
        const _EditorField(
          'original_price',
          'Harga awal (opsional)',
          kind: 'nullableInteger',
        ),
        const _EditorField(
          'weight_grams',
          'Berat pengiriman (gram)',
          required: true,
          kind: 'integer',
        ),
        const _EditorField(
          'badge',
          'Label produk (opsional)',
          kind: 'nullableText',
        ),
        const _EditorField(
          'available_sizes',
          'Ukuran (pisahkan koma; kosong = Satu ukuran)',
          kind: 'csv',
        ),
        const _EditorField(
          'available_colors',
          'Warna (pisahkan koma; kosong = Standar)',
          kind: 'csv',
        ),
      ];
    }
    if (_selectedTab == 1) {
      return [
        _EditorField(
          'id',
          'ID banner',
          required: true,
          readOnly: record != null,
        ),
        const _EditorField('title', 'Nama banner', required: true),
        const _EditorField('tag', 'Label banner', required: true),
        const _EditorField('headline', 'Judul utama', required: true),
        const _EditorField('subtitle', 'Subjudul', required: true),
        const _EditorField('badge', 'Label badge', required: true),
        const _EditorField('cta', 'Teks tombol', required: true),
        const _EditorField(
          'voucher_code',
          'Kode voucher',
          required: true,
          kind: 'nullableText',
        ),
        const _EditorField('terms', 'Syarat dan ketentuan', multiline: true),
        const _EditorField('image_path', 'Path/URL gambar', required: true),
        const _EditorField('style_key', 'Tema visual', required: true),
        const _EditorField(
          'sort_order',
          'Urutan tampil',
          required: true,
          kind: 'integer',
        ),
      ];
    }
    if (_selectedTab == 2) {
      return [
        _EditorField(
          'code',
          'Kode voucher',
          required: true,
          readOnly: record != null,
        ),
        const _EditorField('description', 'Deskripsi voucher', required: true),
        const _EditorField(
          'discount_type',
          'Jenis diskon: fixed / percent / free_shipping',
          required: true,
        ),
        const _EditorField(
          'discount_value',
          'Nilai diskon (fixed: rupiah, percent: 1–100)',
          required: true,
          kind: 'integer',
        ),
        const _EditorField(
          'minimum_subtotal',
          'Minimum belanja',
          required: true,
          kind: 'integer',
        ),
        const _EditorField(
          'maximum_discount',
          'Maksimum diskon (opsional)',
          kind: 'nullableInteger',
        ),
        const _EditorField(
          'applicable_payment_method',
          'Metode bayar khusus (opsional)',
          kind: 'nullableText',
        ),
        const _EditorField(
          'max_redemptions',
          'Batas total pemakaian (kosong = tanpa batas)',
          kind: 'nullableInteger',
        ),
      ];
    }
    return [
      _EditorField(
        'name',
        'Nama kategori',
        required: true,
        readOnly: record != null,
      ),
      const _EditorField(
        'sort_order',
        'Urutan tampil',
        required: true,
        kind: 'integer',
      ),
    ];
  }

  Future<void> _editRecord({Map<String, dynamic>? record}) async {
    final table = _tableName;
    final primaryKey = _primaryKey;
    final activeKey = _activeKey;
    final fields = _fieldsForTab(record);
    final controllers = <String, TextEditingController>{
      for (final field in fields)
        field.key: TextEditingController(
          text: _initialFieldValue(record, field),
        ),
    };
    var active = record?[activeKey] != false;
    var saving = false;
    String? formError;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(
            record == null
                ? 'Tambah ${_tabs[_selectedTab]}'
                : 'Edit ${_tabs[_selectedTab]}',
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final field in fields) ...[
                    if (_selectedTab == 0 && field.key == 'category')
                      DropdownButtonFormField<String>(
                        initialValue:
                            _categories.any(
                              (category) =>
                                  category['name'] ==
                                  controllers['category']!.text,
                            )
                            ? controllers['category']!.text
                            : null,
                        decoration: InputDecoration(labelText: field.label),
                        items: _categories
                            .map(
                              (category) => DropdownMenuItem(
                                value: category['name'] as String,
                                child: Text(category['name'] as String),
                              ),
                            )
                            .toList(),
                        onChanged: (value) =>
                            controllers['category']!.text = value ?? '',
                      )
                    else
                      ThemeStableInput(
                        child: TextFormField(
                          controller: controllers[field.key],
                          readOnly: field.readOnly,
                          keyboardType: field.kind.contains('Integer')
                              ? TextInputType.number
                              : TextInputType.text,
                          maxLines: field.multiline ? 3 : 1,
                          decoration: InputDecoration(labelText: field.label),
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],
                  if (_selectedTab == 2) ...[
                    DropdownButtonFormField<String?>(
                      initialValue: _paymentMethodValue(
                        controllers['applicable_payment_method']!.text,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Batas metode pembayaran',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Semua metode pembayaran'),
                        ),
                        ..._paymentMethods.map(
                          (method) => DropdownMenuItem<String?>(
                            value: method,
                            child: Text(method),
                          ),
                        ),
                      ],
                      onChanged: (value) =>
                          controllers['applicable_payment_method']!.text =
                              value ?? '',
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (_selectedTab == 2) ...[
                    const Text(
                      'Gunakan "fixed", "percent", atau "free_shipping".',
                    ),
                    const SizedBox(height: 8),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_selectedTab == 0 ? 'Produk aktif' : 'Aktif'),
                    value: active,
                    onChanged: (value) => setDialogState(() => active = value),
                  ),
                  if (formError != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formError!,
                        style: TextStyle(color: AppColors.errorText),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final values = <String, dynamic>{};
                      for (final field in fields) {
                        final value = controllers[field.key]!.text.trim();
                        if (field.required && value.isEmpty) {
                          setDialogState(
                            () => formError = '${field.label} wajib diisi.',
                          );
                          return;
                        }
                        try {
                          values[field.key] = _parseField(field, value);
                        } on FormatException catch (error) {
                          setDialogState(() => formError = error.message);
                          return;
                        }
                      }
                      if (table == 'products') {
                        if ((values['available_sizes'] as List<String>)
                            .isEmpty) {
                          values['available_sizes'] = [
                            Product.defaultVariantSize,
                          ];
                        }
                        if ((values['available_colors'] as List<String>)
                            .isEmpty) {
                          values['available_colors'] = [
                            Product.defaultVariantColor,
                          ];
                        }
                      }
                      if (table == 'vouchers') {
                        values['code'] = (values['code'] as String)
                            .toUpperCase();
                      }
                      values[activeKey] = active;
                      setDialogState(() {
                        saving = true;
                        formError = null;
                      });
                      try {
                        final oldKey = record?[primaryKey];
                        if (oldKey == null) {
                          await firebaseClient.from(table).insert(values);
                        } else {
                          await firebaseClient
                              .from(table)
                              .update(values)
                              .eq(primaryKey, oldKey);
                        }
                        if (!dialogContext.mounted) return;
                        Navigator.pop(dialogContext);
                        await _loadRecords();
                      } on Exception catch (error) {
                        setDialogState(() {
                          saving = false;
                          formError = 'Gagal menyimpan: $error';
                        });
                      }
                    },
              child: Text(saving ? 'Menyimpan…' : 'Simpan'),
            ),
          ],
        ),
      ),
    );
    for (final controller in controllers.values) {
      controller.dispose();
    }
  }

  String _initialFieldValue(Map<String, dynamic>? record, _EditorField field) {
    final value = record?[field.key];
    if (value == null && field.key == 'weight_grams') return '500';
    if (value == null) return '';
    if (field.kind == 'csv' && value is List) return value.join(', ');
    return value.toString();
  }

  Future<void> _editVariantStocks(Map<String, dynamic> product) async {
    try {
      final rows = await firebaseClient
          .from('product_variants')
          .select('sku, selected_size, selected_color, stock')
          .eq('product_id', product['id'])
          .eq('is_active', true)
          .order('selected_size')
          .order('selected_color');
      final variants = rows
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
      if (variants.isEmpty) {
        throw Exception('Produk ini belum memiliki varian aktif.');
      }
      if (!mounted) return;
      final controllers = [
        for (final variant in variants)
          TextEditingController(text: '${variant['stock'] ?? 0}'),
      ];
      try {
        final stocks = await showDialog<List<Map<String, dynamic>>>(
          context: context,
          builder: (dialogContext) {
            String? error;
            return StatefulBuilder(
              builder: (context, setDialogState) => AlertDialog(
                title: Text('Stok SKU • ${product['name']}'),
                content: SizedBox(
                  width: 440,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (
                          var index = 0;
                          index < variants.length;
                          index++
                        ) ...[
                          if (index > 0) const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  [
                                    if ((variants[index]['selected_size']
                                            as String)
                                        .isNotEmpty)
                                      'Ukuran ${variants[index]['selected_size']}',
                                    if ((variants[index]['selected_color']
                                            as String)
                                        .isNotEmpty)
                                      'Warna ${variants[index]['selected_color']}',
                                    variants[index]['sku'] as String,
                                  ].join(' • '),
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                              SizedBox(
                                width: 84,
                                child: TextField(
                                  controller: controllers[index],
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Stok',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            error!,
                            style: TextStyle(color: AppColors.errorText),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Batal'),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      final values = <Map<String, dynamic>>[];
                      for (var index = 0; index < variants.length; index++) {
                        final stock = int.tryParse(controllers[index].text);
                        if (stock == null || stock < 0) {
                          setDialogState(
                            () => error =
                                'Stok harus berupa angka nol atau lebih.',
                          );
                          return;
                        }
                        values.add({
                          'sku': variants[index]['sku'],
                          'stock': stock,
                        });
                      }
                      Navigator.pop(dialogContext, values);
                    },
                    child: const Text('Simpan stok'),
                  ),
                ],
              ),
            );
          },
        );
        if (stocks == null || !mounted) return;
        await firebaseClient.rpc(
          'admin_update_product_variant_stocks',
          params: {'p_product_id': product['id'], 'p_variants': stocks},
        );
        await _loadRecords();
      } finally {
        for (final controller in controllers) {
          controller.dispose();
        }
      }
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Stok varian tidak bisa diperbarui: $error');
    }
  }

  String? _paymentMethodValue(String value) =>
      value.isEmpty || !_paymentMethods.contains(value) ? null : value;

  dynamic _parseField(_EditorField field, String value) {
    if (field.required && value.isEmpty) {
      throw FormatException('${field.label} wajib diisi.');
    }
    return switch (field.kind) {
      'integer' =>
        int.tryParse(value) ??
            (throw FormatException('${field.label} harus berupa angka.')),
      'nullableInteger' =>
        value.isEmpty
            ? null
            : int.tryParse(value) ??
                  (throw FormatException('${field.label} harus berupa angka.')),
      'csv' =>
        value.isEmpty
            ? <String>[]
            : value
                  .split(',')
                  .map((item) => item.trim())
                  .where((item) => item.isNotEmpty)
                  .toList(),
      'nullableText' => value.isEmpty ? null : value,
      _ => value,
    };
  }

  Future<void> _removeRecord(Map<String, dynamic> record) async {
    if (_selectedTab == 0) {
      try {
        await firebaseClient
            .from('products')
            .update({'is_active': false})
            .eq('id', record['id']);
        await _loadRecords();
      } on Exception catch (error) {
        if (mounted) {
          setState(() => _error = 'Produk tidak bisa dinonaktifkan: $error');
        }
      }
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus data?'),
        content: Text('Data "${_recordTitle(record)}" akan dihapus.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await firebaseClient
          .from(_tableName)
          .delete()
          .eq(_primaryKey, record[_primaryKey]);
      await _loadRecords();
    } on Exception catch (error) {
      if (mounted) setState(() => _error = 'Data tidak bisa dihapus: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.appBarSurface,
          centerTitle: true,
          title: Text(
            'Kelola Katalog',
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
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: TabBar(
              onTap: (index) => setState(() => _selectedTab = index),
              tabs: _tabs.map((tab) => Tab(text: tab)).toList(),
            ),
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
                        TextButton(
                          onPressed: _loadRecords,
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : _visibleRecords.isEmpty
              ? const Center(
                  child: Text('Belum ada data. Tambahkan data pertama.'),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _visibleRecords.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final record = _visibleRecords[index];
                    final active = record[_activeKey] == true;
                    return ListTile(
                      tileColor: AppColors.cardSurface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadii.card),
                      ),
                      title: Text(
                        _recordTitle(record),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        '${_recordSubtitle(record)}${active ? '' : ' • nonaktif'}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                      leading: Icon(
                        active
                            ? Icons.check_circle_outline
                            : Icons.pause_circle,
                        color: active
                            ? AppColors.successText
                            : AppColors.textMuted,
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) {
                          if (action == 'edit') _editRecord(record: record);
                          if (action == 'stock' && _selectedTab == 0) {
                            _editVariantStocks(record);
                          }
                          if (action == 'remove') _removeRecord(record);
                        },
                        itemBuilder: (context) => [
                          if (_selectedTab == 0)
                            const PopupMenuItem(
                              value: 'stock',
                              child: Text('Atur stok per SKU'),
                            ),
                          const PopupMenuItem(
                            value: 'edit',
                            child: Text('Edit'),
                          ),
                          PopupMenuItem(
                            value: 'remove',
                            child: Text(
                              _selectedTab == 0 ? 'Nonaktifkan' : 'Hapus',
                            ),
                          ),
                        ],
                      ),
                      onTap: () => _editRecord(record: record),
                    );
                  },
                ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _isLoading ? null : () => _editRecord(),
          icon: const Icon(Icons.add),
          label: Text('Tambah ${_tabs[_selectedTab].toLowerCase()}'),
        ),
      ),
    );
  }
}

class _EditorField {
  const _EditorField(
    this.key,
    this.label, {
    this.required = false,
    this.readOnly = false,
    this.multiline = false,
    this.kind = 'text',
  });

  final String key;
  final String label;
  final bool required;
  final bool readOnly;
  final bool multiline;
  final String kind;
}
