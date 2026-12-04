import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../models/product.dart';
import '../../../models/stock_movement.dart';
import '../../../providers/inventory_provider.dart';
import '../../../providers/product_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/outlet_change_notice.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/app_page.dart';

/// Riwayat mutasi stok (ledger) + koreksi stok berizin.
///
/// Layar ini hanya membaca. Penulisan stok tetap lewat RPC ledger di server:
/// transaksi, penerimaan barang, opname, atau `set_product_opening_stock`.
class StockMovementScreen extends ConsumerStatefulWidget {
  const StockMovementScreen({super.key});

  @override
  ConsumerState<StockMovementScreen> createState() =>
      _StockMovementScreenState();
}

class _StockMovementScreenState extends ConsumerState<StockMovementScreen> {
  static const List<MapEntry<String?, String>> _typeFilters = [
    MapEntry(null, 'Semua'),
    MapEntry('sale', 'Penjualan'),
    MapEntry('void', 'Pembatalan'),
    MapEntry('purchase_receipt', 'Penerimaan'),
    MapEntry('opname_adjustment', 'Opname'),
    MapEntry('adjustment', 'Koreksi'),
  ];

  @override
  Widget build(BuildContext context) {
    final movementsAsync = ref.watch(stockMovementsProvider);
    final filter = ref.watch(inventoryFilterProvider);
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    final selectedProduct = filter.productId == null
        ? null
        : products.where((p) => p.id == filter.productId).firstOrNull;

    return AppPage(
      title: 'Mutasi Stok',
      scrollable: false,
      actions: [
        IconButton(
          tooltip: 'Muat ulang',
          style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
          icon: const Icon(Icons.refresh),
          onPressed: () => ref.invalidate(stockMovementsProvider),
        ),
        if (canWidget(ref, Perm.inventoryAdjust))
          FilledButton.icon(
            key: const Key('movement-adjust-button'),
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => _openAdjustmentSheet(context, products),
            icon: const Icon(Icons.tune, size: 18),
            label: const Text('Koreksi Stok'),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildFilters(filter, products, selectedProduct),
          const Divider(height: 1),
          Expanded(
            child: movementsAsync.when(
              data: (movements) {
                if (movements.isEmpty) {
                  return _buildEmpty();
                }
                return RefreshIndicator(
                  onRefresh: () async =>
                      ref.invalidate(stockMovementsProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.only(top: 12, bottom: 24),
                    itemCount: movements.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) =>
                        _MovementTile(movement: movements[index]),
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.cloud_off_outlined,
                        size: 44,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        userMessage(error),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters(
    InventoryFilter filter,
    List<Product> products,
    Product? selectedProduct,
  ) {
    final isTablet = context.isTablet;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final chipWrap = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in _typeFilters)
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: ChoiceChip(
              materialTapTargetSize: MaterialTapTargetSize.padded,
              label: Text(entry.value),
              selected: filter.movementType == entry.key,
              onSelected: (_) => ref
                  .read(inventoryFilterProvider.notifier)
                  .selectType(entry.key),
            ),
          ),
      ],
    );
    final productPicker = Row(
      children: [
        Expanded(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 48),
              ),
              onPressed: () => _pickProduct(context, products),
              icon: const Icon(Icons.inventory_2_outlined, size: 18),
              label: Text(
                selectedProduct == null
                    ? 'Semua produk'
                    : (selectedProduct.isActive
                          ? selectedProduct.name
                          : '${selectedProduct.name} (Nonaktif)'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
        if (filter.productId != null) ...[
          const SizedBox(width: 8),
          IconButton(
            style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
            tooltip: 'Hapus filter produk',
            onPressed: () =>
                ref.read(inventoryFilterProvider.notifier).selectProduct(null),
            icon: const Icon(Icons.close),
          ),
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: isTablet && scale < 1.5
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: chipWrap),
                const SizedBox(width: 12),
                SizedBox(width: 260, child: productPicker),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                chipWrap,
                const SizedBox(height: 8),
                productPicker,
              ],
            ),
    );
  }

  Widget _buildEmpty() {
    return const Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.swap_vert_circle_outlined,
              size: 56,
              color: AppColors.textSecondary,
            ),
            SizedBox(height: 12),
            Text(
              'Belum ada mutasi stok',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickProduct(
    BuildContext context,
    List<Product> products,
  ) async {
    final tracked = products.where((p) => p.tracksInventory).toList();
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (context, controller) => ListView.builder(
          controller: controller,
          itemCount: tracked.length,
          itemBuilder: (context, index) {
            final product = tracked[index];
            return ListTile(
              title: Text(
                product.isActive ? product.name : '${product.name} (Nonaktif)',
              ),
              subtitle: Text('Stok ${product.currentStock} ${product.unit}'),
              onTap: () => Navigator.of(context).pop(product.id),
            );
          },
        ),
      ),
    );

    if (selected != null) {
      ref.read(inventoryFilterProvider.notifier).selectProduct(selected);
    }
  }

  Future<void> _openAdjustmentSheet(
    BuildContext context,
    List<Product> products,
  ) async {
    final tracked = products.where((p) => p.tracksInventory).toList();
    if (tracked.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak ada produk bersaldo stok')),
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _StockAdjustmentSheet(products: tracked),
    );
  }
}

class _MovementTile extends StatelessWidget {
  const _MovementTile({required this.movement});

  final StockMovement movement;

  @override
  Widget build(BuildContext context) {
    final inbound = movement.isInbound;
    final color = inbound ? AppColors.success : AppColors.error;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                inbound ? Icons.south_west : Icons.north_east,
                size: 18,
                color: color,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    movement.productName ?? 'Produk',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    movement.typeLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (movement.notes != null &&
                      movement.notes!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      movement.notes!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    AppDateFormat.dateTimeShortId.format(movement.occurredAt),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${inbound ? '+' : ''}${CurrencyFormatter.formatNumber(movement.quantityDelta)}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: color),
                ),
                const SizedBox(height: 2),
                Text(
                  'Saldo ${movement.balanceAfter}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Panel koreksi stok: memanggil `set_product_opening_stock` (izin
/// `inventory.adjust`, alasan wajib, tercatat di ledger).
class _StockAdjustmentSheet extends ConsumerStatefulWidget {
  const _StockAdjustmentSheet({required this.products});

  final List<Product> products;

  @override
  ConsumerState<_StockAdjustmentSheet> createState() =>
      _StockAdjustmentSheetState();
}

class _StockAdjustmentSheetState extends ConsumerState<_StockAdjustmentSheet> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController();
  final _reasonController = TextEditingController();
  String? _productId;
  bool _saving = false;

  @override
  void dispose() {
    _quantityController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + bottomInset),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Koreksi Stok',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'Koreksi dicatat sebagai mutasi stok beserta alasannya. '
              'Gunakan stok opname untuk penghitungan menyeluruh.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _productId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Produk',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final product in widget.products)
                  DropdownMenuItem(
                    value: product.id,
                    child: Text(
                      '${product.name}${product.isActive ? '' : ' (Nonaktif)'} '
                      '(stok ${product.currentStock})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _productId = value),
              validator: (value) =>
                  value == null ? 'Pilih produk terlebih dahulu' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _quantityController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Stok hasil koreksi',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final parsed = int.tryParse(value?.trim() ?? '');
                if (parsed == null) return 'Masukkan angka';
                if (parsed < 0) return 'Stok tidak boleh negatif';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _reasonController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alasan koreksi',
                border: OutlineInputBorder(),
              ),
              validator: (value) => (value == null || value.trim().length < 3)
                  ? 'Alasan wajib diisi (min. 3 karakter)'
                  : null,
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
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Menyimpan...' : 'Simpan Koreksi'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final error = await ref
        .read(stockAdjustmentProvider.notifier)
        .setOpeningStock(
          productId: _productId!,
          quantity: int.parse(_quantityController.text.trim()),
          reason: _reasonController.text.trim(),
        );

    if (!mounted) return;
    setState(() => _saving = false);

    if (error == null) {
      final messenger = ScaffoldMessenger.of(context);
      showOutletChangeNotice(
        context,
        ref,
        'penyesuaian stok',
        fallbackMessage: 'Stok berhasil dikoreksi',
        messenger: messenger,
      );
      Navigator.of(context).pop();
      ref.invalidate(stockMovementsProvider);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    }
  }
}
