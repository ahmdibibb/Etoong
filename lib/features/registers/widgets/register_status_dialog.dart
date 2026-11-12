import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/register.dart';

class RegisterStatusDialog extends StatefulWidget {
  const RegisterStatusDialog({
    super.key,
    required this.register,
    required this.onSubmit,
  });

  final Register register;
  final Future<String?> Function({required bool isActive, String? reason})
  onSubmit;

  @override
  State<RegisterStatusDialog> createState() => _RegisterStatusDialogState();
}

class _RegisterStatusDialogState extends State<RegisterStatusDialog> {
  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();
  bool _saving = false;

  bool get _activating => !widget.register.isActive;
  bool get _blocked => !_activating && widget.register.hasOpenShift;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;

    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 16 : 40,
        vertical: 24,
      ),
      title: Text(_activating ? 'Aktifkan register' : 'Nonaktifkan register'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom > 0 ? 16 : 0,
          ),
          child: _blocked
              ? Text(
                  '${widget.register.label} tidak dapat dinonaktifkan karena '
                  'shift masih terbuka. Tutup shift lebih dahulu.',
                )
              : Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _activating
                            ? '${widget.register.label} akan tersedia kembali '
                                  'untuk dipilih pada perangkat kasir.'
                            : '${widget.register.label} tidak lagi dapat dipilih '
                                  'untuk membuka shift baru.',
                      ),
                      if (!_activating) ...[
                        const SizedBox(height: 20),
                        TextFormField(
                          controller: _reasonController,
                          autofocus: true,
                          minLines: 2,
                          maxLines: 3,
                          textInputAction: TextInputAction.done,
                          decoration: const InputDecoration(
                            labelText: 'Alasan menonaktifkan',
                          ),
                          validator: (value) => (value?.trim().isEmpty ?? true)
                              ? 'Alasan wajib diisi'
                              : null,
                        ),
                      ],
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
            child: Text(_blocked ? 'Tutup' : 'Batal'),
          ),
        ),
        if (!_blocked)
          SizedBox(
            height: 44,
            child: FilledButton(
              onPressed: _saving ? null : _submit,
              style: !_activating
                  ? FilledButton.styleFrom(
                      backgroundColor: AppColors.error,
                      foregroundColor: Colors.white,
                    )
                  : null,
              child: Text(_activating ? 'Aktifkan' : 'Nonaktifkan'),
            ),
          ),
      ],
    );
  }

  Future<void> _submit() async {
    if (!_activating && !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final error = await widget.onSubmit(
      isActive: _activating,
      reason: _activating ? null : _reasonController.text.trim(),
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
