/// Satu baris faktur pembelian (`public.purchase_invoice_items`).
class PurchaseInvoiceItem {
  final String id;
  final String invoiceId;
  final String productId;
  final String? description;
  final int quantity;
  final int unitCost;
  final int receivedQuantity;
  final int subtotal;
  final int lineNo;

  /// Nama produk dari join opsional.
  final String? productName;

  const PurchaseInvoiceItem({
    required this.id,
    required this.invoiceId,
    required this.productId,
    this.description,
    required this.quantity,
    required this.unitCost,
    this.receivedQuantity = 0,
    required this.subtotal,
    this.lineNo = 0,
    this.productName,
  });

  factory PurchaseInvoiceItem.fromJson(Map<String, dynamic> json) {
    final product = json['products'];
    final productMap = product is Map
        ? Map<String, dynamic>.from(product)
        : const <String, dynamic>{};

    return PurchaseInvoiceItem(
      id: json['id'] as String,
      invoiceId: json['invoice_id'] as String,
      productId: json['product_id'] as String,
      description: json['description'] as String?,
      quantity: (json['quantity'] as num).toInt(),
      unitCost: (json['unit_cost'] as num).toInt(),
      receivedQuantity: (json['received_quantity'] as num?)?.toInt() ?? 0,
      subtotal: (json['subtotal'] as num).toInt(),
      lineNo: (json['line_no'] as num?)?.toInt() ?? 0,
      productName:
          json['product_name'] as String? ?? productMap['name'] as String?,
    );
  }

  /// Sisa yang belum diterima — dasar validasi form penerimaan.
  int get outstanding => quantity - receivedQuantity;

  bool get isFullyReceived => outstanding <= 0;
}
