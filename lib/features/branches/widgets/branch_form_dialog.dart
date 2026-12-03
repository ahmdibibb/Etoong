import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../models/branch.dart';
import '../../business_onboarding/models/business_type.dart';
import '../../business_onboarding/providers/business_types_provider.dart';
import '../../business_onboarding/widgets/searchable_picker_sheet.dart';
import '../../regions/providers/region_provider.dart';
import 'branch_create_wizard_picker_button.dart';
import 'branch_location_fields.dart';

class BranchFormDialog extends ConsumerStatefulWidget {
  const BranchFormDialog({super.key, this.branch, required this.onSubmit});

  final Branch? branch;
  final Future<String?> Function({
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
    String? province,
    String? city,
    required bool setRegion,
  })
  onSubmit;

  @override
  ConsumerState<BranchFormDialog> createState() => _BranchFormDialogState();
}

class _BranchFormDialogState extends ConsumerState<BranchFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _addressController;
  late final TextEditingController _phoneController;
  String? _businessTypeCode;
  String? _province;
  String? _city;
  bool _regionModified = false;
  late bool _inventoryEnabled;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final branch = widget.branch;
    _nameController = TextEditingController(text: branch?.name ?? '');
    _addressController = TextEditingController(text: branch?.address ?? '');
    _phoneController = TextEditingController(text: branch?.phone ?? '');
    _businessTypeCode = branch?.businessTypeCode ?? branch?.businessType;
    _province = _nullable(branch?.province ?? '');
    _city = _nullable(branch?.city ?? '');
    _inventoryEnabled = branch?.inventoryEnabled ?? false;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.branch != null;
    final compact = MediaQuery.sizeOf(context).width < 600;
    final typesAsync = ref.watch(businessTypesProvider);
    final catalog = typesAsync.value;
    final types = catalog?.types ?? const <BusinessType>[];
    final currentType = types
        .where((type) => type.code == _businessTypeCode)
        .firstOrNull;
    final regionsAsync = ref.watch(regionCatalogProvider);
    final regionCatalogReady =
        regionsAsync.hasValue && (regionsAsync.value?.provinces.isNotEmpty ?? false);

    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 16 : 40,
        vertical: 24,
      ),
      title: Text(editing ? 'Ubah cabang' : 'Buat cabang'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppTheme.kMaxModalWidth),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom > 0 ? 16 : 0,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _nameController,
                    autofocus: !editing,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Nama outlet'),
                    validator: (value) => (value?.trim().isEmpty ?? true)
                        ? 'Nama outlet wajib diisi'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  BranchCreateWizardPickerButton(
                    key: const Key('branch-business-type-picker'),
                    label: 'Jenis usaha',
                    value: currentType?.label,
                    onPressed: _saving || types.isEmpty
                        ? null
                        : () async {
                            final selected =
                                await showSearchablePicker<BusinessType>(
                              context: context,
                              title: 'Pilih jenis usaha',
                              items: types,
                              labelOf: (type) => type.label,
                              valueOf: (type) => type.code,
                              subtitleOf: (type) =>
                                  catalog!.groupLabel(type.groupCode),
                              selectedValue: _businessTypeCode,
                              searchHint: 'Cari jenis usaha',
                            );
                            if (!mounted || selected == null) return;
                            setState(() => _businessTypeCode = selected.code);
                          },
                  ),
                  if (typesAsync.isLoading && types.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text('Memuat jenis usaha…'),
                    )
                  else if (typesAsync.hasError || types.isEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Daftar jenis usaha belum termuat',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: _saving
                            ? null
                            : () => ref.invalidate(businessTypesProvider),
                        child: const Text('Muat ulang daftar jenis usaha'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  BranchLocationFields(
                    provinceName: _province,
                    cityName: _city,
                    enabled: !_saving,
                    onProvinceSelected: (selected) {
                      setState(() {
                        _province = selected?.name;
                        _city = null;
                        _regionModified = true;
                      });
                    },
                    onCitySelected: (selected) {
                      setState(() {
                        _city = selected?.name;
                        _regionModified = true;
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _addressController,
                    textInputAction: TextInputAction.next,
                    minLines: 2,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Alamat'),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Nomor telepon'),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Aktifkan pencatatan stok'),
                    subtitle: const Text(
                      'Produk di cabang ini dapat memakai stok dan mutasi.',
                    ),
                    value: _inventoryEnabled,
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _inventoryEnabled = value),
                  ),
                  if (_saving) ...[
                    const SizedBox(height: 8),
                    const LinearProgressIndicator(),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      actionsOverflowDirection: VerticalDirection.up,
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _saving
              ? null
              : () => _submit(setRegion: regionCatalogReady || _regionModified),
          child: Text(editing ? 'Simpan perubahan' : 'Simpan cabang'),
        ),
      ],
    );
  }

  Future<void> _submit({required bool setRegion}) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final error = await widget.onSubmit(
      name: _nameController.text.trim(),
      address: _nullable(_addressController.text),
      phone: _nullable(_phoneController.text),
      businessType:
          _businessTypeCode ?? widget.branch?.businessTypeCode ?? 'other',
      inventoryEnabled: _inventoryEnabled,
      province: setRegion ? _province : null,
      city: setRegion ? _city : null,
      setRegion: setRegion,
    );

    if (!mounted) return;
    setState(() => _saving = false);
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error), backgroundColor: AppColors.error),
    );
  }

  String? _nullable(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}