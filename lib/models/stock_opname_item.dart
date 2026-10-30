import 'product.dart';

class StockOpnameItem {
  final String id;
  final String sessionId;
  final String productId;
  final String productName;
  final int systemStock;
  final int? physicalCount;
  final int? discrepancy; // Generated column
  final String? notes;
  final DateTime? countedAt;
  final String? countedBy;
  final DateTime createdAt;

  // Optional: relasi ke product jika di-join
  final Product? product;

  const StockOpnameItem({
    required this.id,
    required this.sessionId,
    required this.productId,
    required this.productName,
    required this.systemStock,
    this.physicalCount,
    this.discrepancy,
    this.notes,
    this.countedAt,
    this.countedBy,
    required this.createdAt,
    this.product,
  });

  factory StockOpnameItem.fromJson(Map<String, dynamic> json) {
    return StockOpnameItem(
      id: json['id'] as String,
      sessionId: json['session_id'] as String,
      productId: json['product_id'] as String,
      productName: json['product_name'] as String,
      systemStock: (json['system_stock'] as num).toInt(),
      physicalCount: json['physical_count'] != null
          ? (json['physical_count'] as num).toInt()
          : null,
      discrepancy: json['discrepancy'] != null
          ? (json['discrepancy'] as num).toInt()
          : null,
      notes: json['notes'] as String?,
      countedAt: json['counted_at'] != null
          ? DateTime.parse(json['counted_at'] as String)
          : null,
      countedBy: json['counted_by'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      product: json['product'] != null
          ? Product.fromJson(json['product'] as Map<String, dynamic>)
          : null,
    );
  }

  Map<String, dynamic> toUpdateJson() => {
    'physical_count': physicalCount,
    'notes': notes,
    'counted_at': countedAt?.toIso8601String(),
    'counted_by': countedBy,
  };

  StockOpnameItem copyWith({
    String? id,
    String? sessionId,
    String? productId,
    String? productName,
    int? systemStock,
    int? physicalCount,
    int? discrepancy,
    String? notes,
    DateTime? countedAt,
    String? countedBy,
    DateTime? createdAt,
    Product? product,
  }) {
    return StockOpnameItem(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      systemStock: systemStock ?? this.systemStock,
      physicalCount: physicalCount ?? this.physicalCount,
      discrepancy: discrepancy ?? this.discrepancy,
      notes: notes ?? this.notes,
      countedAt: countedAt ?? this.countedAt,
      countedBy: countedBy ?? this.countedBy,
      createdAt: createdAt ?? this.createdAt,
      product: product ?? this.product,
    );
  }

  /// Status hitungan
  bool get isCounted => physicalCount != null;

  /// Ada selisih atau tidak
  bool get hasDiscrepancy {
    if (discrepancy == null) return false;
    return discrepancy != 0;
  }

  /// Tipe selisih
  String get discrepancyType {
    if (discrepancy == null || discrepancy == 0) return 'normal';
    if (discrepancy! > 0) return 'surplus'; // Kelebihan
    return 'deficit'; // Kekurangan
  }

  /// Warna badge selisih
  String get discrepancyColor {
    switch (discrepancyType) {
      case 'normal':
        return '#27AE60'; // Hijau
      case 'surplus':
        return '#F39C12'; // Kuning/Orange
      case 'deficit':
        return '#E74C3C'; // Merah
      default:
        return '#95A5A6'; // Abu-abu
    }
  }

  /// Label selisih
  String get discrepancyLabel {
    if (discrepancy == null) return '-';
    if (discrepancy == 0) return 'Sesuai';
    if (discrepancy! > 0) return '+$discrepancy';
    return '$discrepancy';
  }
}
