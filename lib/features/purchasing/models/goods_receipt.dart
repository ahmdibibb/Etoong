import 'purchase_invoice_item.dart';

/// Penerimaan barang (`public.goods_receipts` + itemnya).
class GoodsReceipt {
  final String id;
  final String receiptNumber;
  final String invoiceId;
  final String status;
  final DateTime receivedAt;
  final String? notes;
  final DateTime? reversedAt;
  final String? reversalReason;
  final List<GoodsReceiptItem> items;

  const GoodsReceipt({
    required this.id,
    required this.receiptNumber,
    required this.invoiceId,
    required this.status,
    required this.receivedAt,
    this.notes,
    this.reversedAt,
    this.reversalReason,
    this.items = const [],
  });

  factory GoodsReceipt.fromJson(Map<String, dynamic> json) {
    final itemsJson = json['goods_receipt_items'];
    return GoodsReceipt(
      id: json['id'] as String,
      receiptNumber: json['receipt_number'] as String,
      invoiceId: json['invoice_id'] as String,
      status: json['status'] as String,
      receivedAt:
          DateTime.tryParse(json['received_at'] as String? ?? '') ??
          DateTime.now(),
      notes: json['notes'] as String?,
      reversedAt: json['reversed_at'] != null
          ? DateTime.tryParse(json['reversed_at'] as String)
          : null,
      reversalReason: json['reversal_reason'] as String?,
      items: itemsJson is List
          ? itemsJson
                .map(
                  (e) => GoodsReceiptItem.fromJson(
                    Map<String, dynamic>.from(e as Map),
                  ),
                )
                .toList()
          : const [],
    );
  }

  bool get isPosted => status == 'posted';

  String get statusLabel {
    switch (status) {
      case 'posted':
        return 'Diterima';
      case 'reversed':
        return 'Dibatalkan';
      default:
        return status;
    }
  }

  int get totalUnits =>
      items.fold<int>(0, (sum, item) => sum + item.quantityReceived);
}

/// Item penerimaan — jumlah yang benar-benar datang untuk satu baris faktur.
class GoodsReceiptItem {
  final String id;
  final String receiptId;
  final String invoiceItemId;
  final String productId;
  final int quantityReceived;
  final int unitCost;
  final String? productName;

  const GoodsReceiptItem({
    required this.id,
    required this.receiptId,
    required this.invoiceItemId,
    required this.productId,
    required this.quantityReceived,
    required this.unitCost,
    this.productName,
  });

  factory GoodsReceiptItem.fromJson(Map<String, dynamic> json) {
    final product = json['products'];
    final productMap = product is Map
        ? Map<String, dynamic>.from(product)
        : const <String, dynamic>{};

    return GoodsReceiptItem(
      id: json['id'] as String,
      receiptId: json['receipt_id'] as String,
      invoiceItemId: json['invoice_item_id'] as String,
      productId: json['product_id'] as String,
      quantityReceived: (json['quantity_received'] as num).toInt(),
      unitCost: (json['unit_cost'] as num).toInt(),
      productName: productMap['name'] as String?,
    );
  }
}

/// Baris input form penerimaan (bukan model DB).
class ReceiveLine {
  final PurchaseInvoiceItem item;
  final int quantity;

  const ReceiveLine({required this.item, required this.quantity});
}
