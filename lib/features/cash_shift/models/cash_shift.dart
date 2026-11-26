/// Shift kasir (`public.cash_shifts`).
///
/// Uang fisik yang seharusnya di laci dihitung server (`expected_cash`):
/// modal awal + penjualan tunai + kas masuk − kas keluar
/// − pembatalan tunai dari shift lain yang dibukukan ke shift ini.
/// Kas keluar sudah mencakup pengeluaran bersumber laci.
/// Penjualan non-tunai (transfer/EDC) sengaja dipisah dan TIDAK dihitung.
///
/// Shift tertutup bersifat beku; yang terjadi sesudah tutup tampil sebagai
/// [postCloseCorrections] (koreksi setelah tutup).
class CashShift {
  final String id;
  final String storeId;
  final String? registerId;
  final String shiftNumber;
  final String status;
  final bool isStale;
  final int openingCash;
  final int? expectedCash;
  final int? closingCash;
  final int? cashDifference;
  final int cashSales;
  final int nonCashSales;
  final int voidedCashTotal;
  final int priorShiftVoidCash;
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
  final PostCloseCorrections? postCloseCorrections;

  const CashShift({
    required this.id,
    required this.storeId,
    this.registerId,
    required this.shiftNumber,
    required this.status,
    this.isStale = false,
    required this.openingCash,
    this.expectedCash,
    this.closingCash,
    this.cashDifference,
    this.cashSales = 0,
    this.nonCashSales = 0,
    this.voidedCashTotal = 0,
    this.priorShiftVoidCash = 0,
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
    this.postCloseCorrections,
  });

  factory CashShift.fromJson(Map<String, dynamic> json) {
    final movementJson = json['cash_shift_movements'];

    return CashShift(
      id: json['id'] as String,
      storeId: json['store_id'] as String,
      registerId: json['register_id'] as String?,
      shiftNumber: json['shift_number'] as String,
      status: json['status'] as String,
      isStale: json['is_stale'] == true,
      openingCash: (json['opening_cash'] as num?)?.toInt() ?? 0,
      expectedCash: (json['expected_cash'] as num?)?.toInt(),
      closingCash: (json['closing_cash'] as num?)?.toInt(),
      cashDifference: (json['cash_difference'] as num?)?.toInt(),
      cashSales: (json['cash_sales'] as num?)?.toInt() ?? 0,
      nonCashSales: (json['non_cash_sales'] as num?)?.toInt() ?? 0,
      voidedCashTotal: (json['voided_cash_total'] as num?)?.toInt() ?? 0,
      priorShiftVoidCash: (json['prior_shift_void_cash'] as num?)?.toInt() ?? 0,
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
      postCloseCorrections: PostCloseCorrections.tryParse(
        json['post_close_corrections'],
      ),
    );
  }

  bool get isOpen => status == 'open';

  /// Uang yang seharusnya ada di laci. Memakai `expected_cash` dari server;
  /// rumus lokal hanya cadangan untuk baris yang tidak membawa angka itu
  /// (mis. daftar riwayat shift yang masih terbuka).
  int get computedExpectedCash =>
      expectedCash ??
      (openingCash +
          cashSales +
          cashInTotal -
          cashOutTotal -
          priorShiftVoidCash);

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

/// Koreksi setelah tutup: kejadian pada shift yang sudah tertutup, terjadi
/// sesudah `closed_at` (mis. void atau pengeluaran laci tanpa shift terbuka).
/// Snapshot shift tidak berubah; angka ini hanya tampil sebagai blok terpisah.
class PostCloseCorrections {
  final int count;

  /// Perubahan kas laci bertanda (negatif = kas berkurang).
  final int cashEffect;
  final List<PostCloseCorrectionItem> items;

  const PostCloseCorrections({
    required this.count,
    required this.cashEffect,
    this.items = const [],
  });

  bool get isEmpty => count == 0;

  /// `null` bila bukan peta (shift terbuka mengirim null).
  static PostCloseCorrections? tryParse(Object? json) {
    if (json is! Map) return null;
    final map = Map<String, dynamic>.from(json);
    final rawItems = map['items'];
    return PostCloseCorrections(
      count: (map['count'] as num?)?.toInt() ?? 0,
      cashEffect: (map['cash_effect'] as num?)?.toInt() ?? 0,
      items: rawItems is List
          ? rawItems
                .whereType<Map>()
                .map(
                  (e) => PostCloseCorrectionItem.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList()
          : const [],
    );
  }
}

class PostCloseCorrectionItem {
  final String type;
  final String? reference;
  final DateTime occurredAt;
  final int amount;
  final int cashImpact;
  final String? reason;

  const PostCloseCorrectionItem({
    required this.type,
    this.reference,
    required this.occurredAt,
    required this.amount,
    required this.cashImpact,
    this.reason,
  });

  factory PostCloseCorrectionItem.fromJson(Map<String, dynamic> json) {
    return PostCloseCorrectionItem(
      type: json['type'] as String? ?? '',
      reference: json['reference'] as String?,
      occurredAt:
          DateTime.tryParse(json['occurred_at'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      cashImpact: (json['cash_impact'] as num?)?.toInt() ?? 0,
      reason: json['reason'] as String?,
    );
  }

  String get typeLabel {
    switch (type) {
      case 'sale_void':
        return 'Pembatalan penjualan';
      case 'cash_movement':
        return cashImpact >= 0 ? 'Kas masuk' : 'Kas keluar';
      default:
        return 'Koreksi';
    }
  }
}
