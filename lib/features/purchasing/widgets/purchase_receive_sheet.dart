import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/app_theme.dart';
import '../../../utils/idempotency.dart';
import '../../../utils/outlet_change_notice.dart';
import '../models/goods_receipt.dart';
import '../models/purchase_invoice.dart';
import '../providers/purchasing_providers.dart';

/// Panel penerimaan barang: default = sisa outstanding, bisa dikurangi untuk
/// penerimaan parsial. Kunci idempotensi dibentuk sekali per panel sehingga
/// percobaan ulang tidak membuat penerimaan ganda.
class PurchaseReceiveSheet extends ConsumerStatefulWidget {
  const PurchaseReceiveSheet({super.key, required this.invoice});

  final PurchaseInvoice invoice;

  @override
  ConsumerState<PurchaseReceiveSheet> createState() =>
      _PurchaseReceiveSheetState();
}

class _PurchaseReceiveSheetState extends ConsumerState<PurchaseReceiveSheet> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _controllers = {};
  final String _idempotencyKey = Idempotency.newKey('receipt');
  final _notesController = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final item in widget.invoice.items) {
      _controllers[item.id] = TextEditingController(
        text: item.outstanding > 0 ? item.outstanding.toString() : '0',
      );
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Terima Barang',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'Isi jumlah yang benar-benar diterima. Boleh kurang dari pesanan '
              '(penerimaan parsial).',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final item in widget.invoice.items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.productName ?? 'Produk',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Sisa ${item.outstanding} dari ${item.quantity}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 90,
                            child: TextFormField(
                              controller: _controllers[item.id],
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              validator: (value) {
                                final parsed = int.tryParse(value ?? '');
                                if (parsed == null || parsed < 0) {
                                  return 'Tidak valid';
                                }
                                if (parsed > item.outstanding) {
                                  return 'Maks ${item.outstanding}';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  TextFormField(
                    controller: _notesController,
                    decoration: const InputDecoration(
                      labelText: 'Catatan penerimaan (opsional)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: Text(_saving ? 'Menyimpan...' : 'Posting Penerimaan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final lines = <ReceiveLine>[];
    for (final item in widget.invoice.items) {
      final quantity =
          int.tryParse(_controllers[item.id]?.text.trim() ?? '') ?? 0;
      if (quantity > 0) {
        lines.add(ReceiveLine(item: item, quantity: quantity));
      }
    }

    if (lines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Isi minimal satu jumlah penerimaan')),
      );
      return;
    }

    setState(() => _saving = true);
    final error = await ref
        .read(purchasingActionsProvider.notifier)
        .postReceipt(
          invoiceId: widget.invoice.id,
          lines: lines,
          idempotencyKey: _idempotencyKey,
          notes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
        );

    if (!mounted) return;
    setState(() => _saving = false);

    if (error == null) {
      final messenger = ScaffoldMessenger.of(context);
      showOutletChangeNotice(
        context,
        ref,
        'penerimaan barang',
        fallbackMessage: 'Penerimaan barang diposting',
        messenger: messenger,
      );
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    }
  }
}
