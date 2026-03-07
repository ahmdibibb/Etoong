class TransactionItem {
  final String id;
  final String transactionId;
  final String? productId;
  final String productName;
  final int productPrice;
  final int quantity;
  final int subtotal;

  const TransactionItem({
    required this.id,
    required this.transactionId,
    this.productId,
    required this.productName,
    required this.productPrice,
    required this.quantity,
    required this.subtotal,
  });

  factory TransactionItem.fromJson(Map<String, dynamic> json) {
    return TransactionItem(
      id: json['id'] as String,
      transactionId: json['transaction_id'] as String,
      productId: json['product_id'] as String?,
      productName: json['product_name'] as String,
      productPrice: json['product_price'] as int,
      quantity: json['quantity'] as int,
      subtotal: json['subtotal'] as int,
    );
  }

  Map<String, dynamic> toJson() => {
        'transaction_id': transactionId,
        'product_id': productId,
        'product_name': productName,
        'product_price': productPrice,
        'quantity': quantity,
        'subtotal': subtotal,
      };
}
