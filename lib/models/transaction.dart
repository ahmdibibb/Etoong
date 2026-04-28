import 'transaction_item.dart';

class Transaction {
  final String id;
  final String invoiceNumber;
  final int totalAmount;
  final String paymentMethod;
  final String? cashierId;
  final DateTime createdAt;
  final List<TransactionItem> items;

  const Transaction({
    required this.id,
    required this.invoiceNumber,
    required this.totalAmount,
    required this.paymentMethod,
    this.cashierId,
    required this.createdAt,
    this.items = const [],
  });

  factory Transaction.fromJson(Map<String, dynamic> json) {
    final itemsList = json['transaction_items'] as List<dynamic>?;
    return Transaction(
      id: json['id'] as String,
      invoiceNumber: json['invoice_number'] as String,
      totalAmount: json['total_amount'] as int,
      paymentMethod: json['payment_method'] as String,
      cashierId: json['cashier_id'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      items: itemsList
              ?.map((e) =>
                  TransactionItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toJson() => {
        'invoice_number': invoiceNumber,
        'total_amount': totalAmount,
        'payment_method': paymentMethod,
        'cashier_id': cashierId,
      };
}
