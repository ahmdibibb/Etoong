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
import '../../../widgets/app_bar_navigation_lead.dart';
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

    return Scaffold(
      appBar: AppBar(
        leading: appBarNavigationLead(context),
        automaticallyImplyLeading: false,
        title: const Text('Pembelian'),
        actions: [
          IconButton(
            tooltip: 'Pemasok',
            icon: const Icon(Icons.local_shipping_outlined),
            onPressed: () => _openSuppliers(context),
          ),
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh),
            onPressed: () =>
                ref.read(purchaseInvoicesProvider.notifier).refresh(),
          ),
        ],
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/purchasing/create'),
              icon: const Icon(Icons.add),
              label: const Text('Faktur Baru'),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: context.isTablet
                  ? AppTheme.kMaxPageWidth
                  : double.infinity,
            ),
            child: Column(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      for (final entry in _filters) ...[
                        ChoiceChip(
                          label: Text(entry.value),
                          selected: status == entry.key,
                          onSelected: (_) => ref
                              .read(purchaseStatusFilterProvider.notifier)
                              .select(entry.key),
                        ),
                        const SizedBox(width: 8),
                      ],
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
                        onRefresh: () => ref
                            .read(purchaseInvoicesProvider.notifier)
                            .refresh(),
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                          itemCount: invoices.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) =>
                              _InvoiceCard(invoice: invoices[index]),
                        ),
                      );
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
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
          ),
        ),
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

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => context.push('/purchasing/${invoice.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      invoice.invoiceNumber,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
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
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      invoice.statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                invoice.supplier?.name ?? 'Pemasok',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.event_outlined,
                    size: 14,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    AppDateFormat.dateShortId.format(invoice.invoiceDate),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const Spacer(),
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
