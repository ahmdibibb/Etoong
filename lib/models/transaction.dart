import 'transaction_item.dart';

class Transaction {
  final String id;
  final String invoiceNumber;
  final int totalAmount;
  final String paymentMethod;
  final String? cashierId;
  final DateTime createdAt;
  final List<TransactionItem> items;

  /// Snapshot of item sum (ex-tax). Null on rows created before the tax columns.
  final int? subtotalAmount;

  /// Diskon per transaksi dalam rupiah
  final int discountAmount;

  /// Snapshot of tax. Null on rows created before the tax columns.
  final int? taxAmount;

  /// Status transaksi: completed atau voided
  final String status;

  /// TRUE jika transaksi ini bebas pajak
  final bool isTaxExempt;

  /// Alasan bebas pajak (wajib diisi jika isTaxExempt = true)
  final String? taxExemptReason;

  /// Waktu pembatalan transaksi (void)
  final DateTime? voidedAt;

  /// User yang membatalkan transaksi
  final String? voidedBy;

  /// Alasan pembatalan transaksi
  final String? voidReason;

  /// Register tempat transaksi dibuat (NULL pada data historis).
  final String? registerId;

  /// Shift kasir saat transaksi dibuat (NULL pada data historis).
  final String? shiftId;

  const Transaction({
    required this.id,
    required this.invoiceNumber,
    required this.totalAmount,
    required this.paymentMethod,
    this.cashierId,
    required this.createdAt,
    this.items = const [],
    this.subtotalAmount,
    this.discountAmount = 0,
    this.taxAmount,
    this.status = 'completed',
    this.isTaxExempt = false,
    this.taxExemptReason,
    this.voidedAt,
    this.voidedBy,
    this.voidReason,
    this.registerId,
    this.shiftId,
  });

  bool get isVoided => status == 'voided';

  int get lineItemsSubtotal =>
      items.fold(0, (sum, item) => sum + item.subtotal);

  int get resolvedSubtotal {
    if (subtotalAmount != null) return subtotalAmount!;
    if (items.isNotEmpty) return lineItemsSubtotal;
    return totalAmount;
  }

  int get resolvedTax {
    if (taxAmount != null) return taxAmount!;
    final inferred = totalAmount - resolvedSubtotal + discountAmount;
    return inferred < 0 ? 0 : inferred;
  }

  factory Transaction.fromJson(Map<String, dynamic> json) {
    final itemsList = json['transaction_items'] as List<dynamic>?;
    return Transaction(
      id: json['id'] as String,
      invoiceNumber: json['invoice_number'] as String,
      totalAmount: (json['total_amount'] as num).toInt(),
      paymentMethod: json['payment_method'] as String,
      cashierId: json['cashier_id'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      items:
          itemsList
              ?.map((e) => TransactionItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      subtotalAmount: (json['subtotal'] as num?)?.toInt(),
      discountAmount: (json['discount_amount'] as num?)?.toInt() ?? 0,
      taxAmount: (json['tax_amount'] as num?)?.toInt(),
      status: (json['status'] as String?) ?? 'completed',
      isTaxExempt: (json['is_tax_exempt'] as bool?) ?? false,
      taxExemptReason: json['tax_exempt_reason'] as String?,
      voidedAt: json['voided_at'] != null
          ? DateTime.parse(json['voided_at'] as String).toLocal()
          : null,
      voidedBy: json['voided_by'] as String?,
      voidReason: json['void_reason'] as String?,
      registerId: json['register_id'] as String?,
      shiftId: json['shift_id'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'invoice_number': invoiceNumber,
    'total_amount': totalAmount,
    'payment_method': paymentMethod,
    'cashier_id': cashierId,
    'subtotal': subtotalAmount,
    'discount_amount': discountAmount,
    'tax_amount': taxAmount,
    'is_tax_exempt': isTaxExempt,
    'tax_exempt_reason': taxExemptReason,
  };
}
