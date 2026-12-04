import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/app_page.dart';
import '../models/purchase_invoice.dart';
import '../providers/purchasing_providers.dart';
import 'supplier_form_sheet.dart';

/// Daftar faktur pembelian dengan filter status.
class PurchaseListScreen extends ConsumerWidget {
  const PurchaseListScreen({super.key});

  static const List<MapEntry<String, String>> _filters = [
    MapEntry('all', 'Semua'),
    MapEntry('draft', 'Draft'),
    MapEntry('partial', 'Sebagian'),
    MapEntry('received', 'Diterima'),
    MapEntry('cancelled', 'Dibatalkan'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoicesAsync = ref.watch(purchaseInvoicesProvider);
    final status = ref.watch(purchaseStatusFilterProvider);
    final canManage = canWidget(ref, Perm.purchasingManage);
    final isTablet = context.isTablet;
    final scale = MediaQuery.textScalerOf(context).scale(1);

    return AppPage(
      title: 'Pembelian',
      scrollable: false,
      actions: [
        Tooltip(
          message: 'Pemasok',
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => _openSuppliers(context),
            icon: const Icon(Icons.local_shipping_outlined, size: 18),
            label: const Text('Pemasok'),
          ),
        ),
        IconButton(
          tooltip: 'Muat ulang',
          style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
          icon: const Icon(Icons.refresh),
          onPressed: () =>
              ref.read(purchaseInvoicesProvider.notifier).refresh(),
        ),
        if (canManage)
          FilledButton.icon(
            key: const Key('purchase-create-button'),
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => context.push('/purchasing/create'),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Faktur Baru'),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in _filters)
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: ChoiceChip(
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      label: Text(entry.value),
                      selected: status == entry.key,
                      onSelected: (_) => ref
                          .read(purchaseStatusFilterProvider.notifier)
                          .select(entry.key),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: invoicesAsync.when(
              data: (invoices) {
                if (invoices.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Belum ada faktur pembelian',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () =>
                      ref.read(purchaseInvoicesProvider.notifier).refresh(),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(top: 12, bottom: 24),
                    child: AppResponsiveGrid(
                      minTileWidth: isTablet ? 300 : 260,
                      spacing: 16,
                      maxColumns: isTablet && scale < 2.0 ? 3 : 1,
                      children: [
                        for (final invoice in invoices)
                          _InvoiceCard(invoice: invoice),
                      ],
                    ),
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(userMessage(error)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openSuppliers(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => const _SupplierSheet(),
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  const _InvoiceCard({required this.invoice});

  final PurchaseInvoice invoice;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(invoice.status);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push('/purchasing/${invoice.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    invoice.invoiceNumber,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      invoice.statusLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                invoice.supplier?.name ?? 'Pemasok',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.event_outlined,
                        size: 14,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          AppDateFormat.dateShortId.format(invoice.invoiceDate),
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    CurrencyFormatter.format(invoice.totalAmount),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'received':
        return AppColors.success;
      case 'partial':
        return AppColors.warning;
      case 'cancelled':
        return AppColors.error;
      default:
        return AppColors.info;
    }
  }
}

class _SupplierSheet extends ConsumerWidget {
  const _SupplierSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suppliersAsync = ref.watch(suppliersProvider);
    final canManage = canWidget(ref, Perm.purchasingManage);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      builder: (context, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Pemasok',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                if (canManage)
                  TextButton.icon(
                    onPressed: () => showSupplierForm(context, ref),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Tambah'),
                  ),
              ],
            ),
          ),
          Expanded(
            child: suppliersAsync.when(
              data: (suppliers) {
                if (suppliers.isEmpty) {
                  return const Center(child: Text('Belum ada pemasok'));
                }
                return ListView.builder(
                  controller: controller,
                  itemCount: suppliers.length,
                  itemBuilder: (context, index) {
                    final supplier = suppliers[index];
                    final contact = [supplier.phone, supplier.email]
                        .whereType<String>()
                        .where((e) => e.trim().isNotEmpty)
                        .join(' · ');
                    return ListTile(
                      leading: const Icon(Icons.local_shipping_outlined),
                      title: Text(supplier.name),
                      subtitle: Text(
                        contact.isEmpty ? 'Tanpa kontak' : contact,
                      ),
                      trailing: canManage
                          ? IconButton(
                              tooltip: 'Ubah pemasok',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => showSupplierForm(
                                context,
                                ref,
                                supplier: supplier,
                              ),
                            )
                          : null,
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(child: Text(userMessage(error))),
            ),
          ),
        ],
      ),
    );
  }
}
