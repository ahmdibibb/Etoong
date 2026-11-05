import 'product.dart';

/// Satu baris hitungan dalam sesi stok opname.
///
/// `expectedAtCount` adalah saldo sistem PADA SAAT item dihitung (dikunci
/// server). Posting memakai delta `physicalCount - expectedAtCount`, sehingga
/// penjualan yang terjadi setelah hitung tidak terhapus (perbaikan bug B09).
class StockOpnameItem {
  final String id;
  final String sessionId;
  final String productId;
  final String productName;
  final int systemStock;
  final int? physicalCount;
  final int? discrepancy;
  final String? notes;
  final DateTime? countedAt;
  final String? countedBy;
  final DateTime createdAt;

  final int? expectedAtCount;
  final int? expectedSequence;
  final int? variance;
  final String? varianceReason;
  final int countVersion;
  final int? firstPhysicalCount;
  final int? recountPhysicalCount;
  final int? varianceValue;

  /// Relasi produk bila di-join (harga untuk nilai selisih).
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
    this.expectedAtCount,
    this.expectedSequence,
    this.variance,
    this.varianceReason,
    this.countVersion = 0,
    this.firstPhysicalCount,
    this.recountPhysicalCount,
    this.varianceValue,
    this.product,
  });

  factory StockOpnameItem.fromJson(Map<String, dynamic> json) {
    int? toInt(dynamic value) => value == null ? null : (value as num).toInt();

    return StockOpnameItem(
      id: json['id'] as String,
      sessionId: json['session_id'] as String,
      productId: json['product_id'] as String,
      productName: json['product_name'] as String,
      systemStock: (json['system_stock'] as num).toInt(),
      physicalCount: toInt(json['physical_count']),
      discrepancy: toInt(json['discrepancy']),
      notes: json['notes'] as String?,
      countedAt: json['counted_at'] != null
          ? DateTime.tryParse(json['counted_at'] as String)
          : null,
      countedBy: json['counted_by'] as String?,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      expectedAtCount: toInt(json['expected_at_count']),
      expectedSequence: toInt(json['expected_sequence']),
      variance: toInt(json['variance']),
      varianceReason: json['variance_reason'] as String?,
      countVersion: (json['count_version'] as num?)?.toInt() ?? 0,
      firstPhysicalCount: toInt(json['first_physical_count']),
      recountPhysicalCount: toInt(json['recount_physical_count']),
      varianceValue: toInt(json['variance_value']),
      product: json['products'] != null
          ? Product.fromJson(json['products'] as Map<String, dynamic>)
          : null,
    );
  }

  /// Stok pembanding: saldo saat hitung bila ada, jika tidak snapshot awal.
  int get expected => expectedAtCount ?? systemStock;

  bool get isCounted => physicalCount != null;

  /// Selisih yang akan diposting (physical - expected).
  int get signedVariance =>
      variance ?? (isCounted ? physicalCount! - expected : 0);

  bool get hasDiscrepancy => isCounted && signedVariance != 0;

  String get discrepancyType {
    if (!isCounted) return 'uncounted';
    if (signedVariance == 0) return 'normal';
    return signedVariance > 0 ? 'surplus' : 'deficit';
  }

  String get discrepancyColor {
    switch (discrepancyType) {
      case 'normal':
        return '#27AE60';
      case 'surplus':
        return '#F39C12';
      case 'deficit':
        return '#E74C3C';
      default:
        return '#95A5A6';
    }
  }

  String get discrepancyLabel {
    if (!isCounted) return '-';
    if (signedVariance == 0) return 'Sesuai';
    if (signedVariance > 0) return '+$signedVariance';
    return '$signedVariance';
  }
}
