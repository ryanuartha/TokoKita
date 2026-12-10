import 'dart:convert';

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'address_location_picker_screen.dart';
import '../data/supabase_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_radii.dart';
import '../theme/app_typography.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_bottom_sheet.dart';
import '../widgets/standard_tap_target.dart';
import '../widgets/theme_stable_input.dart';

typedef AddressLocationPicker = Future<LatLng?> Function(
  BuildContext context,
  LatLng? initialLocation,
);

class AddressManagementScreen extends StatefulWidget {
  const AddressManagementScreen({
    super.key,
    this.initialPrimaryAddress,
    this.onPrimaryAddressChanged,
    this.userScope,
    this.locationPicker,
  });

  final String? initialPrimaryAddress;
  final ValueChanged<Map<String, String>?>? onPrimaryAddressChanged;
  final String? userScope;
  final AddressLocationPicker? locationPicker;

  @override
  State<AddressManagementScreen> createState() =>
      _AddressManagementScreenState();
}

class _AddressManagementScreenState extends State<AddressManagementScreen> {
  static const _storageKeyPrefix = 'shipping_addresses_v1_';
  static const _primaryAddressKeyPrefix = 'primary_shipping_address_';

  List<Map<String, String>> _addresses = [];
  final _labelController = TextEditingController();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _postalCodeController = TextEditingController();

  bool _isLoading = true;
  String? _loadError;

  String get _scopeKey {
    final scope = widget.userScope?.trim().toLowerCase();
    return scope == null || scope.isEmpty
        ? 'default'
        : Uri.encodeComponent(scope);
  }

  String get _addressesKey => '$_storageKeyPrefix$_scopeKey';
  String get _primaryAddressKey => '$_primaryAddressKeyPrefix$_scopeKey';

  @override
  void initState() {
    super.initState();
    _loadAddresses();
  }

  @override
  void dispose() {
    _labelController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _postalCodeController.dispose();
    super.dispose();
  }

  Future<void> _loadAddresses() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      if (isSupabaseConfigured && supabaseClient.auth.currentUser == null) {
        throw StateError('Masuk untuk mengelola alamat pengiriman.');
      }
      if (isSupabaseConfigured && supabaseClient.auth.currentUser != null) {
        final rows = await supabaseClient
            .from('addresses')
            .select(
              'id, label, recipient_name, phone, address, postal_code, latitude, longitude, is_primary',
            )
            .order('is_primary', ascending: false)
            .order('created_at');
        var addresses = rows.map((row) {
          return <String, String>{
            'id': row['id'].toString(),
            'label': row['label']?.toString() ?? '',
            'name': row['recipient_name']?.toString() ?? '',
            'phone': row['phone']?.toString() ?? '',
            'address': row['address']?.toString() ?? '',
            'postalCode': row['postal_code']?.toString() ?? '',
            'latitude': row['latitude']?.toString() ?? '',
            'longitude': row['longitude']?.toString() ?? '',
            'isPrimary': row['is_primary'] == true ? 'true' : 'false',
          };
        }).toList();
        if (addresses.isEmpty) {
          final prefs = await SharedPreferences.getInstance();
          final rawAddresses = prefs.getString(_addressesKey);
          if (rawAddresses != null && rawAddresses.isNotEmpty) {
            addresses = _decodeAddresses(rawAddresses);
            final primaryAddress = prefs.getString(_primaryAddressKey);
            await _saveAddresses(addresses, primaryAddress: primaryAddress);
          }
        }
        if (!mounted) return;
        setState(() {
          _addresses = addresses;
          _isLoading = false;
        });
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      final rawAddresses = prefs.getString(_addressesKey);
      final addresses = rawAddresses == null
          ? <Map<String, String>>[]
          : _decodeAddresses(rawAddresses);
      final primaryAddress =
          prefs.getString(_primaryAddressKey) ?? widget.initialPrimaryAddress;
      for (final address in addresses) {
        address['isPrimary'] = address['address'] == primaryAddress
            ? 'true'
            : 'false';
      }
      if (!mounted) return;
      setState(() {
        _addresses = addresses;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Alamat belum dapat dimuat. Silakan coba lagi.';
      });
    }
  }

  List<Map<String, String>> _decodeAddresses(String rawAddresses) {
    final decoded = jsonDecode(rawAddresses);
    if (decoded is! List) {
      throw const FormatException('Data alamat lokal tidak valid.');
    }
    return decoded.map((value) {
      if (value is! Map ||
          value['label'] is! String ||
          value['name'] is! String ||
          value['phone'] is! String ||
          value['address'] is! String) {
        throw const FormatException('Rincian alamat lokal tidak valid.');
      }
      return <String, String>{
        'label': value['label'] as String,
        'id': value['id']?.toString() ?? '',
        'name': value['name'] as String,
        'phone': value['phone'] as String,
        'address': value['address'] as String,
        'postalCode': value['postalCode']?.toString() ?? '',
        'latitude': value['latitude']?.toString() ?? '',
        'longitude': value['longitude']?.toString() ?? '',
        'isPrimary': value['isPrimary'] == 'true' ? 'true' : 'false',
      };
    }).toList();
  }

  Future<void> _saveAddresses(
    List<Map<String, String>> addresses, {
    required String? primaryAddress,
  }) async {
    final user = isSupabaseConfigured ? supabaseClient.auth.currentUser : null;
    final userId = user?.id;
    if (isSupabaseConfigured && userId == null) {
      throw StateError('Masuk untuk menyimpan alamat pengiriman.');
    }
    if (userId != null) {
      final existingRows = await supabaseClient
          .from('addresses')
          .select('id')
          .eq('user_id', userId);
      final existingIds = existingRows
          .map((row) => row['id'].toString())
          .toSet();
      final retainedIds = <String>{};

      for (final address in addresses) {
        final latitude = double.tryParse(address['latitude'] ?? '');
        final longitude = double.tryParse(address['longitude'] ?? '');
        if ((latitude == null) != (longitude == null)) {
          throw ArgumentError('Koordinat alamat belum lengkap.');
        }
        final row = <String, dynamic>{
          'label': address['label'] ?? '',
          'recipient_name': address['name'] ?? '',
          'phone': address['phone'] ?? '',
          'address': address['address'] ?? '',
          'postal_code': address['postalCode'] ?? '',
          'latitude': latitude,
          'longitude': longitude,
          'is_primary': false,
        };
        final id = address['id']?.trim() ?? '';
        if (id.isEmpty) {
          final created = await supabaseClient
              .from('addresses')
              .insert({...row, 'user_id': userId})
              .select('id')
              .single();
          address['id'] = created['id'].toString();
        } else {
          final updated = await supabaseClient
              .from('addresses')
              .update(row)
              .eq('id', id)
              .eq('user_id', userId)
              .select('id');
          if (updated.isEmpty) {
            throw StateError('Alamat tidak ditemukan pada akun ini.');
          }
        }
        retainedIds.add(address['id']!);
      }

      final removedIds = existingIds.difference(retainedIds);
      if (removedIds.isNotEmpty) {
        await supabaseClient
            .from('addresses')
            .delete()
            .eq('user_id', userId)
            .inFilter('id', removedIds.toList());
      }
      final primary = addresses
          .where((address) => address['address'] == primaryAddress)
          .firstOrNull;
      await supabaseClient.rpc(
        'set_primary_address',
        params: {
          'p_address_id': primary?['id']?.isNotEmpty == true
              ? primary!['id']
              : null,
        },
      );
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final savedAddresses = await prefs.setString(
      _addressesKey,
      jsonEncode(addresses),
    );
    final savedPrimary = primaryAddress == null || primaryAddress.isEmpty
        ? await prefs.remove(_primaryAddressKey)
        : await prefs.setString(_primaryAddressKey, primaryAddress);
    if (!savedAddresses || !savedPrimary) {
      throw StateError('Alamat gagal disimpan di perangkat.');
    }
  }

  void _showAddAddressDialog({int? editIndex}) {
    final existing = editIndex == null ? null : _addresses[editIndex];
    _labelController.text = existing?['label'] ?? '';
    _nameController.text = existing?['name'] ?? '';
    _phoneController.text = existing?['phone'] ?? '';
    _addressController.text = existing?['address'] ?? '';
    _postalCodeController.text = existing?['postalCode'] ?? '';
    final latitude = double.tryParse(existing?['latitude'] ?? '');
    final longitude = double.tryParse(existing?['longitude'] ?? '');
    LatLng? selectedLocation;
    if (latitude != null && longitude != null) {
      selectedLocation = LatLng(latitude, longitude);
    }

    showAppBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom +
                MediaQuery.of(ctx).padding.bottom +
                20,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      editIndex == null ? 'Tambah Alamat Baru' : 'Edit Alamat',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ThemeStableInput(
                      child: TextField(
                        key: const ValueKey('address-label-field'),
                        controller: _labelController,
                        decoration: InputDecoration(
                          labelText: 'Label alamat',
                          hintText: 'Misalnya, Rumah',
                          labelStyle: const TextStyle(fontSize: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadii.control,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ThemeStableInput(
                      child: TextField(
                        key: const ValueKey('address-name-field'),
                        controller: _nameController,
                        decoration: InputDecoration(
                          labelText: 'Nama penerima',
                          labelStyle: const TextStyle(fontSize: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadii.control,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ThemeStableInput(
                      child: TextField(
                        key: const ValueKey('address-phone-field'),
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: 'Nomor telepon',
                          labelStyle: const TextStyle(fontSize: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadii.control,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const ValueKey('address-location-picker-cta'),
                      onPressed: () async {
                        final picker = widget.locationPicker;
                        final location = picker == null
                            ? await Navigator.push<LatLng>(
                                ctx,
                                MaterialPageRoute<LatLng>(
                                  builder: (context) =>
                                      AddressLocationPickerScreen(
                                        initialLocation: selectedLocation,
                                      ),
                                ),
                              )
                            : await picker(ctx, selectedLocation);
                        if (location == null || !mounted || !ctx.mounted) {
                          return;
                        }
                        setModalState(() => selectedLocation = location);
                      },
                      icon: const Icon(Icons.location_on_outlined),
                      label: Text(
                        selectedLocation == null
                            ? 'Pilih titik lokasi di peta'
                            : 'Ubah titik lokasi di peta',
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: AppColors.primaryText,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadii.control),
                        ),
                      ),
                    ),
                    if (selectedLocation != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Titik lokasi sudah dipilih.',
                        key: const ValueKey(
                          'address-form-selected-coordinates',
                        ),
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    ThemeStableInput(
                      child: TextField(
                        key: const ValueKey('address-detail-field'),
                        controller: _addressController,
                        maxLines: 3,
                        decoration: InputDecoration(
                          labelText: 'Alamat lengkap',
                          hintText: 'Jalan, RT/RW, kecamatan, kota, kode pos',
                          labelStyle: const TextStyle(fontSize: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadii.control,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    ThemeStableInput(
                      child: TextField(
                        key: const ValueKey('address-postal-code-field'),
                        controller: _postalCodeController,
                        keyboardType: TextInputType.number,
                        maxLength: 5,
                        decoration: InputDecoration(
                          labelText: 'Kode pos',
                          counterText: '',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadii.control,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    StandardTapTarget(
                      onTap: () async {
                        final label = _labelController.text.trim();
                        final name = _nameController.text.trim();
                        final phone = _phoneController.text.trim();
                        final address = _addressController.text.trim();
                        final postalCode = _postalCodeController.text.trim();
                        final phoneDigits = phone.replaceAll(RegExp(r'\D'), '');
                        if (label.isEmpty || name.isEmpty || address.isEmpty) {
                          AppMotion.showSnackBar(
                            context,
                            const SnackBar(
                              content: Text(
                                'Label, nama penerima, dan alamat lengkap wajib diisi.',
                              ),
                            ),
                          );
                          return;
                        }
                        if (phoneDigits.length < 9 || phoneDigits.length > 15) {
                          AppMotion.showSnackBar(
                            context,
                            const SnackBar(
                              content: Text(
                                'Masukkan nomor telepon yang valid (9–15 digit).',
                              ),
                            ),
                          );
                          return;
                        }
                        if (isSupabaseConfigured &&
                            supabaseClient.auth.currentUser != null &&
                            !RegExp(r'^\d{5}$').hasMatch(postalCode)) {
                          AppMotion.showSnackBar(
                            context,
                            const SnackBar(
                              content: Text(
                                'Masukkan kode pos tujuan 5 digit.',
                              ),
                            ),
                          );
                          return;
                        }
                        final updatedAddresses = _addresses
                            .map((item) => Map<String, String>.from(item))
                            .toList();
                        final isPrimary =
                            editIndex == null ||
                            updatedAddresses[editIndex]['isPrimary'] == 'true';
                        final updatedAddress = <String, String>{
                          'id': existing?['id'] ?? '',
                          'label': label,
                          'name': name,
                          'phone': phone,
                          'address': address,
                          'postalCode': postalCode,
                          'latitude':
                              selectedLocation?.latitude.toStringAsFixed(6) ??
                              '',
                          'longitude':
                              selectedLocation?.longitude.toStringAsFixed(6) ??
                              '',
                          'isPrimary': isPrimary ? 'true' : 'false',
                        };
                        if (editIndex == null) {
                          for (final item in updatedAddresses) {
                            item['isPrimary'] = 'false';
                          }
                          updatedAddress['isPrimary'] = 'true';
                          updatedAddresses.add(updatedAddress);
                        } else {
                          updatedAddress['id'] = existing?['id'] ?? '';
                          updatedAddresses[editIndex] = updatedAddress;
                        }
                        final primaryAddress = isPrimary
                            ? address
                            : updatedAddresses
                                  .where((item) => item['isPrimary'] == 'true')
                                  .firstOrNull?['address'];
                        try {
                          await _saveAddresses(
                            updatedAddresses,
                            primaryAddress: primaryAddress,
                          );
                          if (!mounted || !ctx.mounted) return;
                          setState(() => _addresses = updatedAddresses);
                          if (isPrimary) {
                            widget.onPrimaryAddressChanged?.call(
                              Map<String, String>.from(updatedAddress),
                            );
                          }
                          FocusScope.of(ctx).unfocus();
                          Navigator.pop(ctx);
                          AppMotion.showSnackBar(
                            context,
                            const SnackBar(
                              content: Text('Alamat berhasil disimpan.'),
                            ),
                          );
                        } on Exception {
                          if (!mounted) return;
                          AppMotion.showSnackBar(
                            context,
                            const SnackBar(
                              content: Text(
                                'Alamat belum tersimpan. Silakan coba lagi.',
                              ),
                            ),
                          );
                        } on StateError {
                          if (!mounted) return;
                          AppMotion.showSnackBar(
                            context,
                            const SnackBar(
                              content: Text(
                                'Alamat belum tersimpan. Silakan coba lagi.',
                              ),
                            ),
                          );
                        }
                      },
                      child: Ink(
                        key: const ValueKey('address-save-cta'),
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.primaryActionSurface,
                          borderRadius: BorderRadius.circular(AppRadii.control),
                        ),
                        child: Center(
                          child: Text(
                            editIndex == null
                                ? 'Simpan Alamat'
                                : 'Simpan Perubahan',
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
        ),
      ),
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
          'Alamat Pengiriman',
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
            ? const Center(child: CircularProgressIndicator())
            : _loadError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _loadError!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _loadAddresses,
                        child: const Text('Coba lagi'),
                      ),
                    ],
                  ),
                ),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final horizontalPadding = ((constraints.maxWidth - 960) / 2)
                      .clamp(16.0, double.infinity)
                      .toDouble();
                  return ListView.separated(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                      vertical: 16,
                    ),
                    itemCount: _addresses.length + (_addresses.isEmpty ? 2 : 1),
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      if (_addresses.isEmpty && index == 0) {
                        return Container(
                          key: const ValueKey('address-empty-state'),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(AppRadii.card),
                          ),
                          child: Text(
                            'Belum ada alamat tersimpan. Tambahkan alamat penerima sebelum checkout.',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        );
                      }
                      if (index ==
                          _addresses.length + (_addresses.isEmpty ? 1 : 0)) {
                        return SizedBox(
                          key: const ValueKey('address-add-cta'),
                          height: 48,
                          child: ElevatedButton.icon(
                            onPressed: _showAddAddressDialog,
                            icon: const Icon(Icons.add_rounded),
                            label: const Text(
                              'Tambah Alamat Baru',
                              style: AppTypography.authButtonLabel,
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryActionSurface,
                              foregroundColor: AppColors.primaryForeground,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadii.control,
                                ),
                              ),
                              minimumSize: const Size.fromHeight(48),
                            ),
                          ),
                        );
                      }

                      final item =
                          _addresses[index - (_addresses.isEmpty ? 1 : 0)];
                      final isPrimary = item['isPrimary'] == 'true';

                      return Container(
                        key: ValueKey('address-card-$index'),
                        decoration: BoxDecoration(
                          color: AppColors.cardSurface,
                          borderRadius: BorderRadius.circular(AppRadii.card),
                        ),
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          item['label']!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: AppColors.textPrimary,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      if (isPrimary) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.accentSoft,
                                            borderRadius: BorderRadius.circular(
                                              AppRadii.control,
                                            ),
                                          ),
                                          child: Text(
                                            'Utama',
                                            style: AppTypography.captionBadge
                                                .copyWith(
                                                  color: AppColors.primaryText,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (!isPrimary)
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppColors.primaryText,
                                      minimumSize: const Size(48, 48),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                    onPressed: () {
                                      _setPrimaryAddress(index);
                                    },
                                    child: const Text('Atur Utama'),
                                  ),
                                PopupMenuButton<String>(
                                  tooltip: 'Aksi alamat',
                                  onSelected: (action) {
                                    if (action == 'edit') {
                                      _showAddAddressDialog(editIndex: index);
                                    } else {
                                      _deleteAddress(index);
                                    }
                                  },
                                  itemBuilder: (context) => const [
                                    PopupMenuItem(
                                      value: 'edit',
                                      child: Text('Edit alamat'),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Hapus alamat'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${item['name']} • ${item['phone']}',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              item['address']!,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                            if ((item['latitude'] ?? '').isNotEmpty &&
                                (item['longitude'] ?? '').isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Titik peta tersimpan',
                                key: ValueKey('address-location-saved-$index'),
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }

  Future<void> _setPrimaryAddress(int index) async {
    final updatedAddresses = _addresses
        .map((item) => Map<String, String>.from(item))
        .toList();
    for (final address in updatedAddresses) {
      address['isPrimary'] = 'false';
    }
    updatedAddresses[index]['isPrimary'] = 'true';
    final primaryAddress = updatedAddresses[index]['address']!;
    try {
      await _saveAddresses(updatedAddresses, primaryAddress: primaryAddress);
      if (!mounted) return;
      setState(() => _addresses = updatedAddresses);
      widget.onPrimaryAddressChanged?.call(
        Map<String, String>.from(updatedAddresses[index]),
      );
      AppMotion.showSnackBar(
        context,
        const SnackBar(content: Text('Alamat utama berhasil diperbarui.')),
      );
    } on Exception {
      if (!mounted) return;
      AppMotion.showSnackBar(
        context,
        const SnackBar(
          content: Text('Alamat belum tersimpan. Silakan coba lagi.'),
        ),
      );
    } on StateError {
      if (!mounted) return;
      AppMotion.showSnackBar(
        context,
        const SnackBar(
          content: Text('Alamat belum tersimpan. Silakan coba lagi.'),
        ),
      );
    }
  }

  Future<void> _deleteAddress(int index) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialogAnimation(context),
      builder: (dialogContext) => AppMotion.dialogScaleTransition(
        AlertDialog(
          title: const Text('Hapus alamat?'),
          content: Text('Alamat "${_addresses[index]['label']}" akan dihapus.'),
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
      ),
    );
    if (shouldDelete != true || !mounted) return;

    final wasPrimary = _addresses[index]['isPrimary'] == 'true';
    final updatedAddresses =
        _addresses.map((item) => Map<String, String>.from(item)).toList()
          ..removeAt(index);
    String? primaryAddress;
    if (wasPrimary && updatedAddresses.isNotEmpty) {
      for (final address in updatedAddresses) {
        address['isPrimary'] = 'false';
      }
      updatedAddresses.first['isPrimary'] = 'true';
      primaryAddress = updatedAddresses.first['address'];
    } else {
      primaryAddress = updatedAddresses
          .where((address) => address['isPrimary'] == 'true')
          .firstOrNull?['address'];
    }

    try {
      await _saveAddresses(updatedAddresses, primaryAddress: primaryAddress);
      if (!mounted) return;
      setState(() => _addresses = updatedAddresses);
      if (wasPrimary) {
        widget.onPrimaryAddressChanged?.call(
          updatedAddresses.isEmpty
              ? null
              : Map<String, String>.from(updatedAddresses.first),
        );
      }
      AppMotion.showSnackBar(
        context,
        const SnackBar(content: Text('Alamat berhasil dihapus.')),
      );
    } on Exception {
      if (!mounted) return;
      AppMotion.showSnackBar(
        context,
        const SnackBar(
          content: Text('Alamat belum dapat dihapus. Silakan coba lagi.'),
        ),
      );
    } on StateError {
      if (!mounted) return;
      AppMotion.showSnackBar(
        context,
        const SnackBar(
          content: Text('Alamat belum dapat dihapus. Silakan coba lagi.'),
        ),
      );
    }
  }
}
