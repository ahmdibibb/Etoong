import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/register.dart';

class RegisterFormDialog extends StatefulWidget {
  const RegisterFormDialog({super.key, this.register, required this.onSubmit});

  final Register? register;
  final Future<String?> Function({required String code, required String name})
  onSubmit;

  @override
  State<RegisterFormDialog> createState() => _RegisterFormDialogState();
}

class _RegisterFormDialogState extends State<RegisterFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _codeController;
  late final TextEditingController _nameController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _codeController = TextEditingController(text: widget.register?.code ?? '');
    _nameController = TextEditingController(text: widget.register?.name ?? '');
  }

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.register != null;
    final compact = MediaQuery.sizeOf(context).width < 600;

    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 16 : 40,
        vertical: 24,
      ),
      title: Text(editing ? 'Ubah register' : 'Tambah register'),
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
                Text(
                  'Kode membantu staf mengenali titik kasir pada cabang ini.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _codeController,
                  autofocus: !editing,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Kode register'),
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Kode register wajib diisi'
                      : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _nameController,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: _saving ? null : (_) => _submit(),
                  decoration: const InputDecoration(labelText: 'Nama register'),
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Nama register wajib diisi'
                      : null,
                ),
                if (_saving) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                ],
              ],
            ),
          ),
        ),
      ),
      actionsOverflowDirection: VerticalDirection.up,
      actions: [
        SizedBox(
          height: 44,
          child: TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('Batal'),
          ),
        ),
        SizedBox(
          height: 44,
          child: FilledButton(
            onPressed: _saving ? null : _submit,
            child: Text(editing ? 'Simpan perubahan' : 'Simpan register'),
          ),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final error = await widget.onSubmit(
      code: _codeController.text.trim().toUpperCase(),
      name: _nameController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
  }
}
