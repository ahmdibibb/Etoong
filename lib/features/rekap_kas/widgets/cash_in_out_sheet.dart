import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/idempotency.dart';
import '../../cash_shift/models/cash_shift.dart';
import '../../cash_shift/providers/cash_register_status_provider.dart';
import '../../cash_shift/providers/cash_shift_providers.dart';

class CashInOutSheet extends ConsumerStatefulWidget {
  const CashInOutSheet({super.key, required this.shift, required this.type});

  final CashShift shift;
  final String type;

  @override
  ConsumerState<CashInOutSheet> createState() => _CashInOutSheetState();
}

class _CashInOutSheetState extends ConsumerState<CashInOutSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _reasonController = TextEditingController();
  final String _idempotencyKey = Idempotency.newKey('cash-movement');
  bool _saving = false;

  bool get _isCashIn => widget.type == 'cash_in';

  @override
  void dispose() {
    _amountController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isCashIn ? 'Kas masuk' : 'Kas keluar',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Jumlah (Rp)',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final parsed = int.tryParse(value ?? '');
                if (parsed == null || parsed <= 0) {
                  return 'Jumlah harus lebih dari 0';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _reasonController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: _isCashIn ? 'Sumber dana' : 'Alasan penggunaan',
                border: const OutlineInputBorder(),
              ),
              validator: (value) => (value == null || value.trim().length < 3)
                  ? 'Alasan wajib diisi'
                  : null,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Menyimpan...' : 'Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    final status = ref.read(cashRegisterStatusProvider);
    if (status.mode != CashRegisterMode.open ||
        status.shift?.id != widget.shift.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status.paymentBlockReason(
                  canManageRegisters: false,
                  canSelectRegister: ref.read(canProvider(Perm.shiftManage)),
                ) ??
                'Status laci berubah. Tutup dan coba lagi.',
          ),
        ),
      );
      return;
    }
    setState(() => _saving = true);

    final error = await ref
        .read(cashShiftActionsProvider.notifier)
        .recordMovement(
          shiftId: widget.shift.id,
          type: widget.type,
          amount: int.parse(_amountController.text.trim()),
          reason: _reasonController.text.trim(),
          idempotencyKey: _idempotencyKey,
        );

    if (!mounted) return;
    setState(() => _saving = false);

    if (error == null) {
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    }
  }
}
