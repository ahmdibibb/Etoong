import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/idempotency.dart';
import '../../../utils/responsive.dart';
import '../models/goods_receipt.dart';
import '../models/purchase_invoice.dart';
import '../models/purchase_invoice_item.dart';
import '../providers/purchasing_providers.dart';

/// Detail faktur pembelian + penerimaan barang (boleh parsial).
class PurchaseDetailScreen extends ConsumerWidget {
  const PurchaseDetailScreen({super.key, required this.invoiceId});

  final String invoiceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoiceAsync = ref.watch(purchaseInvoiceDetailProvider(invoiceId));
    final receiptsAsync = ref.watch(goodsReceiptsProvider(invoiceId));
    final canManage = canWidget(ref, Perm.purchasingManage);
    final canReceive = canWidget(ref, Perm.purchasingReceive);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail Pembelian'),
        actions: [
          invoiceAsync.maybeWhen(
            data: (invoice) => invoice.canCancel && canManage
                ? IconButton(
                    tooltip: 'Batalkan faktur',
                    icon: const Icon(Icons.block_outlined),
                    onPressed: () => _cancelInvoice(context, ref, invoice),
                  )
                : const SizedBox.shrink(),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: SafeArea(
        child: invoiceAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(userMessage(error)),
            ),
          ),
          data: (invoice) => Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: context.isTablet ? 900 : double.infinity,
              ),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
                children: [
                  _HeaderCard(invoice: invoice),
                  const SizedBox(height: 16),
                  const Text(
                    'Item',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  for (final item in invoice.items) _ItemRow(item: item),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Riwayat penerimaan',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (canManage && invoice.status == 'draft')
                        TextButton.icon(
                          onPressed: () =>
                              context.push('/purchasing/${invoice.id}/edit'),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Ubah'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  receiptsAsync.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (error, _) =>
                        Text(userMessage(error)),
                    data: (receipts) {
                      if (receipts.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Belum ada barang yang diterima',
                            style: TextStyle(color: AppColors.textMuted),
                          ),
                        );
                      }
                      return Column(
                        children: [
                          for (final receipt in receipts)
                            _ReceiptCard(
                              receipt: receipt,
                              canReverse: canManage,
                              onReverse: () => _reverseReceipt(
                                context,
                                ref,
                                invoice,
                                receipt,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: invoiceAsync.maybeWhen(
        data: (invoice) => invoice.canReceive && canReceive
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton.icon(
                    onPressed: () => _openReceiveSheet(context, ref, invoice),
                    icon: const Icon(Icons.inventory_outlined),
                    label: const Text('Terima Barang'),
                  ),
                ),
              )
            : null,
        orElse: () => null,
      ),
    );
  }

  Future<void> _openReceiveSheet(
    BuildContext context,
    WidgetRef ref,
    PurchaseInvoice invoice,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _ReceiveSheet(invoice: invoice),
    );
  }

  Future<void> _cancelInvoice(
    BuildContext context,
    WidgetRef ref,
    PurchaseInvoice invoice,
  ) async {
    final reason = await _askReason(
      context,
      title: 'Batalkan Faktur',
      hint: 'Alasan pembatalan faktur',
    );
    if (reason == null) return;

    final error = await ref
        .read(purchasingActionsProvider.notifier)
        .cancelInvoice(invoice.id, reason);

    if (!context.mounted) return;
    if (error == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Faktur dibatalkan')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    }
  }

  Future<void> _reverseReceipt(
    BuildContext context,
    WidgetRef ref,
    PurchaseInvoice invoice,
    GoodsReceipt receipt,
  ) async {
    final reason = await _askReason(
      context,
      title: 'Batalkan Penerimaan',
      hint: 'Alasan pembatalan penerimaan',
    );
    if (reason == null) return;

    final error = await ref
        .read(purchasingActionsProvider.notifier)
        .reverseReceipt(
          receiptId: receipt.id,
          invoiceId: invoice.id,
          reason: reason,
        );

    if (!context.mounted) return;
    if (error == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Penerimaan dibatalkan')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    }
  }
}

Future<String?> _askReason(
  BuildContext context, {
  required String title,
  required String hint,
}) async {
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        maxLines: 3,
        autofocus: true,
        decoration: InputDecoration(
          hintText: hint,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            final text = controller.text.trim();
            Navigator.of(context).pop(text.length < 3 ? null : text);
          },
          child: const Text('Lanjutkan'),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.invoice});

  final PurchaseInvoice invoice;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  invoice.invoiceNumber,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.accentContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  invoice.statusLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            invoice.supplier?.name ?? 'Pemasok',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _kv(
                  'Tanggal',
                  AppDateFormat.dateShortId.format(invoice.invoiceDate),
                ),
              ),
              Expanded(
                child: _kv(
                  'Jatuh tempo',
                  invoice.dueDate == null
                      ? '-'
                      : AppDateFormat.dateShortId.format(invoice.dueDate!),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _kv(
                  'Total',
                  CurrencyFormatter.format(invoice.totalAmount),
                ),
              ),
              Expanded(
                child: _kv(
                  'Diterima',
                  '${invoice.receivedUnitCount}/${invoice.orderedUnitCount} unit',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: invoice.receivedProgress,
              minHeight: 6,
              backgroundColor: AppColors.surfaceLight,
              color: AppColors.accent,
            ),
          ),
          if (invoice.cancelReason != null) ...[
            const SizedBox(height: 12),
            Text(
              'Dibatalkan: ${invoice.cancelReason}',
              style: const TextStyle(fontSize: 12, color: AppColors.error),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kv(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});

  final PurchaseInvoiceItem item;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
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
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.quantity} × ${CurrencyFormatter.format(item.unitCost)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                CurrencyFormatter.format(item.subtotal),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                item.isFullyReceived
                    ? 'Diterima penuh'
                    : 'Sisa ${item.outstanding}',
                style: TextStyle(
                  fontSize: 11,
                  color: item.isFullyReceived
                      ? AppColors.success
                      : AppColors.warning,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReceiptCard extends StatelessWidget {
  const _ReceiptCard({
    required this.receipt,
    required this.canReverse,
    required this.onReverse,
  });

  final GoodsReceipt receipt;
  final bool canReverse;
  final VoidCallback onReverse;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  receipt.receiptNumber,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                receipt.statusLabel,
                style: TextStyle(
                  fontSize: 11,
                  color: receipt.isPosted ? AppColors.success : AppColors.error,
                ),
              ),
              if (receipt.isPosted && canReverse)
                IconButton(
                  tooltip: 'Batalkan penerimaan',
                  icon: const Icon(Icons.undo, size: 18),
                  onPressed: onReverse,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            AppDateFormat.dateTimeShortId.format(receipt.receivedAt),
            style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
          const SizedBox(height: 4),
          Text(
            '${receipt.totalUnits} unit diterima',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          if (receipt.reversalReason != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Dibatalkan: ${receipt.reversalReason}',
                style: const TextStyle(fontSize: 11, color: AppColors.error),
              ),
            ),
        ],
      ),
    );
  }
}

/// Panel penerimaan barang: default = sisa outstanding, bisa dikurangi untuk
/// penerimaan parsial. Kunci idempotensi dibentuk sekali per panel sehingga
/// percobaan ulang tidak membuat penerimaan ganda.
class _ReceiveSheet extends ConsumerStatefulWidget {
  const _ReceiveSheet({required this.invoice});

  final PurchaseInvoice invoice;

  @override
  ConsumerState<_ReceiveSheet> createState() => _ReceiveSheetState();
}

class _ReceiveSheetState extends ConsumerState<_ReceiveSheet> {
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
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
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
                                    color: AppColors.textMuted,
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
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Penerimaan barang diposting')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    }
  }
}
