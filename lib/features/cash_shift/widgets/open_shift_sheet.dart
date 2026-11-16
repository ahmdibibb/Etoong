import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../utils/idempotency.dart';
import '../../../utils/responsive.dart';
import '../providers/cash_shift_providers.dart';

/// Form buka shift yang dipakai di dua tempat:
/// 1. kartu "Belum ada shift terbuka" pada layar Shift Kasir;
/// 2. sheet pada gate "Buka Kasir" di POS.
///
/// Satu implementasi supaya aturan (modal awal wajib, catatan opsional,
/// idempotency key sekali pakai) tidak bisa menyimpang antar layar.
class OpenShiftForm extends ConsumerStatefulWidget {
  const OpenShiftForm({
    super.key,
    required this.enabled,
    this.missingRegister = false,
    this.onOpened,
    this.compact = false,
    this.submitLabel = 'Buka Shift',
  });

  /// `false` bila peran tidak punya `shift.open` atau register belum dipilih.
  final bool enabled;

  /// Pesan bantu dibedakan: register belum dipilih vs peran tidak berhak.
  final bool missingRegister;

  /// Dipanggil setelah server menerima pembukaan shift.
  final VoidCallback? onOpened;

  /// `true` di dalam sheet (tanpa kartu & judul besar).
  final bool compact;

  final String submitLabel;

  @override
  ConsumerState<OpenShiftForm> createState() => _OpenShiftFormState();
}

class _OpenShiftFormState extends ConsumerState<OpenShiftForm> {
  final _formKey = GlobalKey<FormState>();
  final _openingController = TextEditingController(text: '0');
  final _notesController = TextEditingController();
  final String _idempotencyKey = Idempotency.newKey('shift-open');
  bool _saving = false;

  @override
  void dispose() {
    _openingController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _openingController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Modal awal (Rp)',
              border: OutlineInputBorder(),
            ),
            validator: (value) {
              final parsed = int.tryParse(value ?? '');
              if (parsed == null) return 'Masukkan angka';
              if (parsed < 0) return 'Tidak boleh negatif';
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _notesController,
            decoration: const InputDecoration(
              labelText: 'Catatan (opsional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: widget.enabled && !_saving ? _submit : null,
            icon: const Icon(Icons.play_arrow),
            label: Text(_saving ? 'Membuka...' : widget.submitLabel),
          ),
          if (!widget.enabled)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                widget.missingRegister
                    ? 'Pilih register terlebih dahulu.'
                    : 'Peran Anda tidak memiliki izin membuka shift.',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final error = await ref
        .read(cashShiftActionsProvider.notifier)
        .openShift(
          openingCash: int.parse(_openingController.text.trim()),
          notes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
          idempotencyKey: _idempotencyKey,
        );

    if (!mounted) return;
    setState(() => _saving = false);

    if (error == null) {
      widget.onOpened?.call();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Shift dibuka')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    }
  }
}

/// Isi sheet "Buka Kasir": judul sapaan + form buka shift.
class OpenShiftSheet extends ConsumerWidget {
  const OpenShiftSheet({
    super.key,
    required this.enabled,
    this.missingRegister = false,
    this.greeting,
    this.onOpened,
  });

  final bool enabled;
  final bool missingRegister;
  final String? greeting;
  final VoidCallback? onOpened;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          maxWidth: context.isTablet ? 480 : double.infinity,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            const Text(
              'Buka Kasir',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            if (greeting != null && greeting!.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                greeting!,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
            ],
            const SizedBox(height: 12),
            OpenShiftForm(
              enabled: enabled,
              missingRegister: missingRegister,
              onOpened: onOpened,
              compact: true,
            ),
          ],
        ),
      ),
    );
  }
}
