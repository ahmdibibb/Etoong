/// Satu baris ledger stok (`public.stock_movements`).
///
/// Ledger bersifat append-only: setiap perubahan `products.current_stock`
/// menghasilkan tepat satu baris di sini (ditegakkan trigger DB).
class StockMovement {
  final String id;
  final int? sequence;
  final String storeId;
  final String productId;
  final String movementType;
  final int quantityDelta;
  final int balanceAfter;
  final String? sourceType;
  final String? sourceId;
  final String? actorId;
  final String? notes;
  final DateTime occurredAt;

  /// Nama produk dari join opsional.
  final String? productName;

  const StockMovement({
    required this.id,
    this.sequence,
    required this.storeId,
    required this.productId,
    required this.movementType,
    required this.quantityDelta,
    required this.balanceAfter,
    this.sourceType,
    this.sourceId,
    this.actorId,
    this.notes,
    required this.occurredAt,
    this.productName,
  });

  factory StockMovement.fromJson(Map<String, dynamic> json) {
    final product = json['products'];
    final productMap = product is Map
        ? Map<String, dynamic>.from(product)
        : const <String, dynamic>{};

    return StockMovement(
      id: json['id'] as String,
      sequence: (json['sequence'] as num?)?.toInt(),
      storeId: json['store_id'] as String,
      productId: json['product_id'] as String,
      movementType: json['movement_type'] as String,
      quantityDelta: (json['quantity_delta'] as num).toInt(),
      balanceAfter: (json['balance_after'] as num).toInt(),
      sourceType: json['source_type'] as String?,
      sourceId: json['source_id'] as String?,
      actorId: json['actor_id'] as String?,
      notes: json['notes'] as String?,
      occurredAt:
          DateTime.tryParse(json['occurred_at'] as String? ?? '') ??
          DateTime.now(),
      productName:
          json['product_name'] as String? ?? productMap['name'] as String?,
    );
  }

  bool get isInbound => quantityDelta > 0;

  String get typeLabel {
    switch (movementType) {
      case 'opening_stock':
        return 'Stok awal';
      case 'sale':
        return 'Penjualan';
      case 'void':
        return 'Pembatalan penjualan';
      case 'purchase_receipt':
        return 'Penerimaan barang';
      case 'receipt_reversal':
        return 'Pembatalan penerimaan';
      case 'opname_adjustment':
        return 'Penyesuaian opname';
      case 'manual_adjustment':
        return 'Penyesuaian manual';
      case 'return':
        return 'Retur';
      default:
        return movementType;
    }
  }

  /// Label sumber dokumen (untuk tautan ke detail transaksi/faktur).
  String? get sourceLabel {
    switch (sourceType) {
      case 'transaction':
        return 'Transaksi';
      case 'goods_receipt':
        return 'Penerimaan';
      case 'stock_opname':
        return 'Opname';
      default:
        return sourceType;
    }
  }
}
