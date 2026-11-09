import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/branch.dart';

class BranchFormDialog extends StatefulWidget {
  const BranchFormDialog({
    super.key,
    this.branch,
    required this.onSubmit,
  });

  final Branch? branch;
  final Future<String?> Function({
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
  })
  onSubmit;

  @override
  State<BranchFormDialog> createState() => _BranchFormDialogState();
}

class _BranchFormDialogState extends State<BranchFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _addressController;
  late final TextEditingController _phoneController;
  late String _businessType;
  late bool _inventoryEnabled;
  bool _saving = false;

  static const _businessTypes = <String, String>{
    'culinary_cafe': 'Kuliner atau kafe',
    'retail_store': 'Toko retail',
    'minimarket': 'Minimarket',
    'services': 'Jasa',
    'other': 'Lainnya',
  };

  @override
  void initState() {
    super.initState();
    final branch = widget.branch;
    _nameController = TextEditingController(text: branch?.name ?? '');
    _addressController = TextEditingController(text: branch?.address ?? '');
    _phoneController = TextEditingController(text: branch?.phone ?? '');
    _businessType = branch?.businessType ?? 'other';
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

    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 16 : 40,
        vertical: 24,
      ),
      title: Text(editing ? 'Ubah cabang' : 'Buat cabang'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppTheme.kMaxModalWidth),
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom > 0 ? 16 : 0,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _nameController,
                  autofocus: !editing,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Nama cabang'),
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Nama cabang wajib diisi'
                      : null,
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
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _businessType,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Jenis usaha'),
                  items: [
                    for (final entry in _businessTypes.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(
                          () => _businessType = value ?? 'other',
                        ),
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
                      : (value) => setState(
                          () => _inventoryEnabled = value,
                        ),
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
      actionsOverflowDirection: VerticalDirection.up,
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(editing ? 'Simpan perubahan' : 'Simpan cabang'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final error = await widget.onSubmit(
      name: _nameController.text.trim(),
      address: _nullable(_addressController.text),
      phone: _nullable(_phoneController.text),
      businessType: _businessType,
      inventoryEnabled: _inventoryEnabled,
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
