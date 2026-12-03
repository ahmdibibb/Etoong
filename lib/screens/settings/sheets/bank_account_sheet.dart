import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/settings_provider.dart';
import '../../../utils/adaptive_modal.dart';
import '../../../utils/outlet_change_notice.dart';

/// Rekening tujuan transfer yang dicetak di struk pembayaran.
///
/// Hanya tiga field ini yang dibaca layar struk, jadi sheet tidak memuat
/// pilihan metode bayar yang tidak pernah dipakai kasir.
class BankAccountSheet extends ConsumerStatefulWidget {
  const BankAccountSheet({
    super.key,
    this.embedded = false,
    this.onDirtyChanged,
  });

  final bool embedded;
  final ValueChanged<bool>? onDirtyChanged;

  static Future<void> show(BuildContext context) {
    return showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const BankAccountSheet(),
    );
  }

  @override
  ConsumerState<BankAccountSheet> createState() => _BankAccountSheetState();
}

class _BankAccountSheetState extends ConsumerState<BankAccountSheet> {
  late final TextEditingController _bankNameController;
  late final TextEditingController _bankAccountController;
  late final TextEditingController _holderController;
  late (String, String, String) _savedValues;
  bool _isSaving = false;
  (String, String, String) get _values => (
    _bankNameController.text,
    _bankAccountController.text,
    _holderController.text,
  );

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _bankNameController = TextEditingController(text: settings.bankName);
    _bankAccountController = TextEditingController(text: settings.bankAccount);
    _holderController = TextEditingController(text: settings.bankAccountHolder);
    _savedValues = _values;
  }

  @override
  void dispose() {
    _bankNameController.dispose();
    _bankAccountController.dispose();
    _holderController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    bool saved;
    try {
      saved = await ref
          .read(settingsProvider.notifier)
          .updateBankAccount(
            bankName: _bankNameController.text.trim(),
            bankAccount: _bankAccountController.text.trim(),
            bankAccountHolder: _holderController.text.trim(),
          );
    } catch (_) {
      saved = false;
    }

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (saved) {
      showOutletChangeNotice(
        context,
        ref,
        'rekening',
        fallbackMessage: 'Rekening transfer berhasil disimpan.',
        backgroundColor: const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        messenger: messenger,
      );
      if (widget.embedded) {
        _savedValues = _values;
        widget.onDirtyChanged?.call(false);
      } else {
        navigator.pop();
      }
    } else {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Gagal menyimpan ke server. Periksa koneksi lalu coba lagi.',
          ),
          backgroundColor: Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.embedded) ...[
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDBEAFE),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.account_balance_rounded,
                    color: Color(0xFF2563EB),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rekening Transfer',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Rekening ini tercetak di struk pembayaran',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: _isSaving
                      ? null
                      : () => Navigator.of(context).pop(),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],

          _buildField(
            label: 'Nama Bank',
            hint: 'Contoh: BCA / Mandiri / BRI',
            controller: _bankNameController,
          ),
          const SizedBox(height: 12),

          _buildField(
            label: 'Nomor Rekening',
            hint: 'Contoh: 1234567890',
            controller: _bankAccountController,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 12),

          _buildField(
            label: 'Nama Pemilik Rekening',
            hint: 'Contoh: ETOONG JAYA',
            controller: _holderController,
          ),
          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isSaving ? null : _save,
              icon: const Icon(Icons.check_circle_outline, size: 20),
              label: Text(
                _isSaving ? 'Menyimpan...' : 'Simpan Rekening',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: const Color(0xFF1A2B48),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (widget.embedded) return form;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: form,
    );
  }

  Widget _buildField({
    required String label,
    required String hint,
    required TextEditingController controller,
    TextInputType? keyboardType,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          readOnly: _isSaving,
          onChanged: (_) =>
              widget.onDirtyChanged?.call(_values != _savedValues),
          keyboardType: keyboardType,
          style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B)),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: Color(0xFF1A2B48),
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
