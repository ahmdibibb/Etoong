import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../models/product.dart';
import '../../../providers/product_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/outlet_change_notice.dart';
import '../../../utils/responsive.dart';
import '../models/purchase_invoice.dart';
import '../providers/purchasing_providers.dart';
import 'supplier_form_sheet.dart';

/// Formulir faktur pembelian (buat baru / ubah draft).
///
/// Harga & subtotal dihitung ulang server dari `quantity * unit_cost`;
/// client hanya mengirim data mentah baris.
class PurchaseFormScreen extends ConsumerStatefulWidget {
  const PurchaseFormScreen({super.key, this.invoiceId});

  final String? invoiceId;

  @override
  ConsumerState<PurchaseFormScreen> createState() => _PurchaseFormScreenState();
}

class _LineDraft {
  _LineDraft({this.productId, int quantity = 1, int unitCost = 0})
    : quantityController = TextEditingController(text: quantity.toString()),
      costController = TextEditingController(text: unitCost.toString());

  String? productId;
  final TextEditingController quantityController;
  final TextEditingController costController;

  int get quantity => int.tryParse(quantityController.text.trim()) ?? 0;
  int get unitCost => int.tryParse(costController.text.trim()) ?? 0;
  int get subtotal => quantity * unitCost;

  void dispose() {
    quantityController.dispose();
    costController.dispose();
  }
}

class _PurchaseFormScreenState extends ConsumerState<PurchaseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _invoiceNumberController = TextEditingController();
  final _notesController = TextEditingController();
  final List<_LineDraft> _lines = [_LineDraft()];

  String? _supplierId;
  DateTime _invoiceDate = DateTime.now();
  DateTime? _dueDate;
  bool _saving = false;
  bool _prefilled = false;

  bool get isEditing => widget.invoiceId != null;

  @override
  void dispose() {
    _invoiceNumberController.dispose();
    _notesController.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  void _prefill(PurchaseInvoice invoice) {
    if (_prefilled) return;
    _prefilled = true;
    _supplierId = invoice.supplierId;
    _invoiceNumberController.text = invoice.invoiceNumber;
    _notesController.text = invoice.notes ?? '';
    _invoiceDate = invoice.invoiceDate;
    _dueDate = invoice.dueDate;
    for (final line in _lines) {
      line.dispose();
    }
    _lines
      ..clear()
      ..addAll(
        invoice.items.map(
          (item) => _LineDraft(
            productId: item.productId,
            quantity: item.quantity,
            unitCost: item.unitCost,
          ),
        ),
      );
    if (_lines.isEmpty) _lines.add(_LineDraft());
  }

  @override
  Widget build(BuildContext context) {
    final suppliersAsync = ref.watch(suppliersProvider);
    final products = ref.watch(productsProvider).value ?? const <Product>[];
    // Pemasok hanya boleh ditambah/diubah pemegang `purchasing.manage`;
    // server menolak juga, tombolnya disembunyikan agar tidak menawarkan
    // tindakan yang pasti gagal.
    final canManage = canWidget(ref, Perm.purchasingManage);

    if (isEditing) {
      final invoiceAsync = ref.watch(
        purchaseInvoiceDetailProvider(widget.invoiceId!),
      );
      final invoice = invoiceAsync.value;
      if (invoice != null) _prefill(invoice);
    }

    final total = _lines.fold<int>(0, (sum, line) => sum + line.subtotal);

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Ubah Faktur' : 'Faktur Pembelian Baru'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: context.isTablet
                  ? AppTheme.kMaxPageWidth
                  : double.infinity,
            ),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
                children: [
                  suppliersAsync.when(
                    data: (suppliers) => Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _supplierId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Pemasok',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final supplier in suppliers)
                                DropdownMenuItem(
                                  value: supplier.id,
                                  child: Text(
                                    supplier.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (value) =>
                                setState(() => _supplierId = value),
                            validator: (value) =>
                                value == null ? 'Pilih pemasok' : null,
                          ),
                        ),
                        if (canManage) ...[
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'Tambah pemasok',
                            onPressed: () => showSupplierForm(context, ref),
                            icon: const Icon(Icons.add),
                          ),
                        ],
                      ],
                    ),
                    loading: () => const LinearProgressIndicator(),
                    error: (error, _) => Text(userMessage(error)),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _invoiceNumberController,
                    decoration: const InputDecoration(
                      labelText: 'Nomor faktur pemasok',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) =>
                        (value == null || value.trim().isEmpty)
                        ? 'Nomor faktur wajib diisi'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _DateField(
                          label: 'Tanggal faktur',
                          value: _invoiceDate,
                          onPick: (date) => setState(() => _invoiceDate = date),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _DateField(
                          label: 'Jatuh tempo (opsional)',
                          value: _dueDate,
                          onPick: (date) => setState(() => _dueDate = date),
                          onClear: () => setState(() => _dueDate = null),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Item pembelian',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            setState(() => _lines.add(_LineDraft())),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Tambah item'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  for (var i = 0; i < _lines.length; i++)
                    _buildLine(i, products),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _notesController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Catatan (opsional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        const Text(
                          'Total faktur',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const Spacer(),
                        Text(
                          CurrencyFormatter.format(total),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _saving ? null : _submit,
            icon: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(_saving ? 'Menyimpan...' : 'Simpan Faktur'),
          ),
        ),
      ),
    );
  }

  Widget _buildLine(int index, List<Product> products) {
    final line = _lines[index];
    final choices = products
        .where((product) => product.isActive || product.id == line.productId)
        .toList();

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: line.productId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Produk',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      for (final product in choices)
                        DropdownMenuItem(
                          value: product.id,
                          child: Text(
                            product.isActive
                                ? product.name
                                : '${product.name} (Nonaktif)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      line.productId = value;
                      final product = products
                          .where((p) => p.id == value)
                          .firstOrNull;
                      if (product?.purchasePrice != null &&
                          line.unitCost == 0) {
                        line.costController.text = product!.purchasePrice!
                            .toString();
                      }
                    }),
                    validator: (value) => value == null ? 'Pilih produk' : null,
                  ),
                ),
                if (_lines.length > 1)
                  IconButton(
                    tooltip: 'Hapus baris',
                    onPressed: () => setState(() {
                      _lines.removeAt(index).dispose();
                    }),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: line.quantityController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Jumlah',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (value) => setState(() {}),
                    validator: (value) {
                      final parsed = int.tryParse(value ?? '');
                      if (parsed == null || parsed <= 0) {
                        return 'Jumlah > 0';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: line.costController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Harga beli / unit',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (value) => setState(() {}),
                    validator: (value) {
                      final parsed = int.tryParse(value ?? '');
                      if (parsed == null || parsed < 0) {
                        return 'Harga tidak valid';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Subtotal ${CurrencyFormatter.format(line.subtotal)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_supplierId == null) return;

    setState(() => _saving = true);

    final items = _lines
        .where((line) => line.productId != null && line.quantity > 0)
        .map(
          (line) => {
            'product_id': line.productId,
            'quantity': line.quantity,
            'unit_cost': line.unitCost,
          },
        )
        .toList();

    final error = await ref
        .read(purchasingActionsProvider.notifier)
        .saveInvoice(
          id: widget.invoiceId,
          supplierId: _supplierId!,
          invoiceNumber: _invoiceNumberController.text.trim(),
          invoiceDate: _invoiceDate,
          dueDate: _dueDate,
          notes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
          items: items,
        );

    if (!mounted) return;
    setState(() => _saving = false);

    if (error == null) {
      final messenger = ScaffoldMessenger.of(context);
      showOutletChangeNotice(
        context,
        ref,
        'pembelian',
        fallbackMessage: 'Faktur pembelian disimpan',
        messenger: messenger,
      );
      context.pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    }
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onPick,
    this.onClear,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final now = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: value ?? now,
          firstDate: DateTime(now.year - 3),
          lastDate: DateTime(now.year + 3),
        );
        if (picked != null) onPick(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
          suffixIcon: value != null && onClear != null
              ? IconButton(
                  icon: const Icon(Icons.close, size: 16),
                  onPressed: onClear,
                )
              : const Icon(Icons.event_outlined, size: 18),
        ),
        child: Text(
          value == null ? '-' : AppDateFormat.dateShortId.format(value!),
          style: const TextStyle(fontSize: 14),
        ),
      ),
    );
  }
}
