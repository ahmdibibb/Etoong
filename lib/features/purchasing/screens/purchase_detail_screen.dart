import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/outlet_change_notice.dart';
import '../../../utils/responsive.dart';
import '../models/goods_receipt.dart';
import '../models/purchase_invoice.dart';
import '../providers/purchasing_providers.dart';
import '../widgets/purchase_receive_sheet.dart';
import '../widgets/purchase_receipt_card.dart';
import '../widgets/purchase_item_row.dart';
import '../widgets/purchase_header_card.dart';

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
                maxWidth: context.isTablet
                    ? AppTheme.kMaxPageWidth
                    : double.infinity,
              ),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
                children: [
                  PurchaseHeaderCard(invoice: invoice),
                  const SizedBox(height: 16),
                  const Text(
                    'Item',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  for (final item in invoice.items) PurchaseItemRow(item: item),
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
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        );
                      }
                      return Column(
                        children: [
                          for (final receipt in receipts)
                            PurchaseReceiptCard(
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
      builder: (context) => PurchaseReceiveSheet(invoice: invoice),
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
      showOutletChangeNotice(
        context,
        ref,
        'pembelian',
        fallbackMessage: 'Faktur dibatalkan',
      );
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
      showOutletChangeNotice(
        context,
        ref,
        'penerimaan barang',
        fallbackMessage: 'Penerimaan dibatalkan',
      );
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
