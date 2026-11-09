/// Shift kasir (`public.cash_shifts`).
///
/// Uang fisik yang diharapkan di laci saat tutup:
/// opening + penjualan cash + kas masuk − kas keluar.
/// Penjualan non-tunai (transfer/EDC) sengaja dipisah dan TIDAK dihitung.
class CashShift {
  final String id;
  final String storeId;
  final String? registerId;
  final String shiftNumber;
  final String status;
  final int openingCash;
  final int? expectedCash;
  final int? closingCash;
  final int? cashDifference;
  final int cashSales;
  final int nonCashSales;
  final int voidedCashTotal;
  final int cashInTotal;
  final int cashOutTotal;
  final int transactionCount;
  final String? notes;
  final String? closingNotes;
  final String? differenceReason;
  final String? openedBy;
  final String? closedBy;
  final DateTime openedAt;
  final DateTime? closedAt;
  final List<CashShiftMovement> movements;

  const CashShift({
    required this.id,
    required this.storeId,
    this.registerId,
    required this.shiftNumber,
    required this.status,
    required this.openingCash,
    this.expectedCash,
    this.closingCash,
    this.cashDifference,
    this.cashSales = 0,
    this.nonCashSales = 0,
    this.voidedCashTotal = 0,
    this.cashInTotal = 0,
    this.cashOutTotal = 0,
    this.transactionCount = 0,
    this.notes,
    this.closingNotes,
    this.differenceReason,
    this.openedBy,
    this.closedBy,
    required this.openedAt,
    this.closedAt,
    this.movements = const [],
  });

  factory CashShift.fromJson(Map<String, dynamic> json) {
    final movementJson = json['cash_shift_movements'];

    return CashShift(
      id: json['id'] as String,
      storeId: json['store_id'] as String,
      registerId: json['register_id'] as String?,
      shiftNumber: json['shift_number'] as String,
      status: json['status'] as String,
      openingCash: (json['opening_cash'] as num?)?.toInt() ?? 0,
      expectedCash: (json['expected_cash'] as num?)?.toInt(),
      closingCash: (json['closing_cash'] as num?)?.toInt(),
      cashDifference: (json['cash_difference'] as num?)?.toInt(),
      cashSales: (json['cash_sales'] as num?)?.toInt() ?? 0,
      nonCashSales: (json['non_cash_sales'] as num?)?.toInt() ?? 0,
      voidedCashTotal: (json['voided_cash_total'] as num?)?.toInt() ?? 0,
      cashInTotal: (json['cash_in_total'] as num?)?.toInt() ?? 0,
      cashOutTotal: (json['cash_out_total'] as num?)?.toInt() ?? 0,
      transactionCount: (json['transaction_count'] as num?)?.toInt() ?? 0,
      notes: json['notes'] as String?,
      closingNotes: json['closing_notes'] as String?,
      differenceReason: json['difference_reason'] as String?,
      openedBy: json['opened_by'] as String?,
      closedBy: json['closed_by'] as String?,
      openedAt:
          DateTime.tryParse(json['opened_at'] as String? ?? '') ??
          DateTime.now(),
      closedAt: json['closed_at'] != null
          ? DateTime.tryParse(json['closed_at'] as String)
          : null,
      movements: movementJson is List
          ? movementJson
                .map(
                  (e) => CashShiftMovement.fromJson(
                    Map<String, dynamic>.from(e as Map),
                  ),
                )
                .toList()
          : const [],
    );
  }

  bool get isOpen => status == 'open';

  /// Uang yang seharusnya ada di laci menurut server.
  int get computedExpectedCash =>
      openingCash + cashSales + cashInTotal - cashOutTotal;

  /// Selisih bila `closingCash` sudah diisi.
  int? get computedDifference =>
      closingCash == null ? null : closingCash! - computedExpectedCash;

  String get statusLabel => isOpen ? 'Berlangsung' : 'Ditutup';

  /// Ringkasan JSON dari RPC `get_cash_shift_summary_v2`.
  static CashShift fromSummary(Map<String, dynamic> json) =>
      CashShift.fromJson(json);
}

/// Kas masuk/keluar selama shift (`public.cash_shift_movements`).
class CashShiftMovement {
  final String id;
  final String shiftId;
  final String movementType;
  final int amount;
  final String reason;
  final DateTime createdAt;

  const CashShiftMovement({
    required this.id,
    required this.shiftId,
    required this.movementType,
    required this.amount,
    required this.reason,
    required this.createdAt,
  });

  factory CashShiftMovement.fromJson(Map<String, dynamic> json) {
    return CashShiftMovement(
      id: json['id'] as String,
      shiftId: json['shift_id'] as String,
      movementType: json['movement_type'] as String,
      amount: (json['amount'] as num).toInt(),
      reason: json['reason'] as String,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  bool get isCashIn => movementType == 'cash_in';

  String get typeLabel => isCashIn ? 'Kas masuk' : 'Kas keluar';
}
