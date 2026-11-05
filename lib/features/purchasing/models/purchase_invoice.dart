import 'purchase_invoice_item.dart';
import 'supplier.dart';

/// Faktur pembelian (`public.purchase_invoices`).
///
/// Status: `draft` → `partial` → `received`, atau `cancelled`.
class PurchaseInvoice {
  final String id;
  final String invoiceNumber;
  final String supplierId;
  final DateTime invoiceDate;
  final DateTime? dueDate;
  final String status;
  final int subtotal;
  final int taxAmount;
  final int totalAmount;
  final String? notes;
  final String? cancelReason;
  final DateTime? cancelledAt;
  final DateTime createdAt;

  final Supplier? supplier;
  final List<PurchaseInvoiceItem> items;

  const PurchaseInvoice({
    required this.id,
    required this.invoiceNumber,
    required this.supplierId,
    required this.invoiceDate,
    this.dueDate,
    required this.status,
    this.subtotal = 0,
    this.taxAmount = 0,
    this.totalAmount = 0,
    this.notes,
    this.cancelReason,
    this.cancelledAt,
    required this.createdAt,
    this.supplier,
    this.items = const [],
  });

  factory PurchaseInvoice.fromJson(Map<String, dynamic> json) {
    final supplierJson = json['suppliers'];
    final itemsJson = json['purchase_invoice_items'];

    return PurchaseInvoice(
      id: json['id'] as String,
      invoiceNumber: json['invoice_number'] as String,
      supplierId: json['supplier_id'] as String,
      invoiceDate:
          DateTime.tryParse(json['invoice_date'] as String? ?? '') ??
          DateTime.now(),
      dueDate: json['due_date'] != null
          ? DateTime.tryParse(json['due_date'] as String)
          : null,
      status: json['status'] as String,
      subtotal: (json['subtotal'] as num?)?.toInt() ?? 0,
      taxAmount: (json['tax_amount'] as num?)?.toInt() ?? 0,
      totalAmount: (json['total_amount'] as num?)?.toInt() ?? 0,
      notes: json['notes'] as String?,
      cancelReason: json['cancel_reason'] as String?,
      cancelledAt: json['cancelled_at'] != null
          ? DateTime.tryParse(json['cancelled_at'] as String)
          : null,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      supplier: supplierJson is Map
          ? Supplier.fromJson(Map<String, dynamic>.from(supplierJson))
          : null,
      items: itemsJson is List
          ? itemsJson
                .map(
                  (e) => PurchaseInvoiceItem.fromJson(
                    Map<String, dynamic>.from(e as Map),
                  ),
                )
                .toList()
          : const [],
    );
  }

  String get statusLabel {
    switch (status) {
      case 'draft':
        return 'Draft';
      case 'partial':
        return 'Diterima sebagian';
      case 'received':
        return 'Diterima penuh';
      case 'cancelled':
        return 'Dibatalkan';
      default:
        return status;
    }
  }

  int get receivedUnitCount =>
      items.fold<int>(0, (sum, item) => sum + item.receivedQuantity);

  int get orderedUnitCount =>
      items.fold<int>(0, (sum, item) => sum + item.quantity);

  bool get canReceive =>
      (status == 'draft' || status == 'partial') &&
      items.any((item) => item.outstanding > 0);

  bool get canCancel => status == 'draft' || status == 'partial';

  double get receivedProgress {
    if (orderedUnitCount == 0) return 0;
    return (receivedUnitCount / orderedUnitCount).clamp(0, 1);
  }
}
