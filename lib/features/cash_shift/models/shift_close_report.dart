/// DTO laporan tutup kasir (`cash_shifts.close_report`, schema_version 1).
///
/// Laporan ini **beku**: dihitung sekali oleh server saat shift ditutup dan
/// tidak pernah dihitung ulang. Pratinjau (`preview_shift_close`) memakai
/// penyusun yang sama persis, sehingga angka pratinjau dan angka final tidak
/// mungkin berbeda; kalau toh berbeda (mis. ada transaksi baru di antara
/// pratinjau dan final), UI wajib memberi tahu pengguna.
///
/// Semua `fromJson` di sini toleran: kunci hilang menjadi 0/null, bukan
/// melempar. Laporan shift lama (sebelum PK-02) memang tidak punya isi.
library;

int _int(Object? value) => (value as num?)?.toInt() ?? 0;
int? _intOrNull(Object? value) => (value as num?)?.toInt();
String _string(Object? value) => value?.toString() ?? '';
String? _stringOrNull(Object? value) {
  final text = value?.toString();
  return text == null || text.isEmpty ? null : text;
}

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

Map<String, dynamic> _map(Object? value) => value is Map
    ? Map<String, dynamic>.from(value)
    : const <String, dynamic>{};

List<Map<String, dynamic>> _list(Object? value) => value is List
    ? value
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList()
    : const <Map<String, dynamic>>[];

/// Seluruh laporan tutup kasir.
class ShiftCloseReport {
  const ShiftCloseReport({
    required this.schemaVersion,
    required this.shift,
    required this.cash,
    required this.payments,
    required this.expenses,
    required this.itemsSold,
    required this.voids,
    required this.cashMovements,
    required this.savedOrders,
    required this.tax,
    required this.notes,
    required this.generatedAt,
  });

  final int schemaVersion;
  final ShiftCloseHeader shift;
  final ShiftCloseCash cash;
  final ShiftClosePayments payments;
  final ShiftCloseExpenses expenses;
  final ShiftCloseItemsSold itemsSold;
  final ShiftCloseVoids voids;
  final List<ShiftCloseMovement> cashMovements;
  final ShiftCloseSavedOrders savedOrders;
  final ShiftCloseTax tax;
  final List<String> notes;
  final DateTime? generatedAt;

  factory ShiftCloseReport.fromJson(Map<String, dynamic> json) {
    final meta = _map(json['meta']);
    return ShiftCloseReport(
      schemaVersion: _int(json['schema_version']) == 0
          ? 1
          : _int(json['schema_version']),
      shift: ShiftCloseHeader.fromJson(_map(json['shift'])),
      cash: ShiftCloseCash.fromJson(_map(json['cash'])),
      payments: ShiftClosePayments.fromJson(_map(json['payments'])),
      expenses: ShiftCloseExpenses.fromJson(_map(json['expenses'])),
      itemsSold: ShiftCloseItemsSold.fromJson(_map(json['items_sold'])),
      voids: ShiftCloseVoids.fromJson(_map(json['voids'])),
      cashMovements: _list(_map(json['cash_movements'])['items'])
          .map(ShiftCloseMovement.fromJson)
          .toList(),
      savedOrders: ShiftCloseSavedOrders.fromJson(
        _map(json['saved_orders_warning']),
      ),
      tax: ShiftCloseTax.fromJson(_map(json['tax'])),
      notes: (json['notes'] is List)
          ? (json['notes'] as List).map((e) => e.toString()).toList()
          : const <String>[],
      generatedAt: _date(meta['generated_at']),
    );
  }

  /// `null` bila laporan tidak tersedia (shift ditutup sebelum PK-02).
  static ShiftCloseReport? tryParse(Object? json) {
    if (json is! Map) return null;
    final map = Map<String, dynamic>.from(json);
    if (map.isEmpty) return null;
    return ShiftCloseReport.fromJson(map);
  }

  /// Selisih final menurut laporan beku.
  int get cashDifference => cash.cashDifference;
}

/// Identitas shift dan toko, disalin saat tutup agar cetak ulang tidak berubah.
class ShiftCloseHeader {
  const ShiftCloseHeader({
    required this.id,
    required this.shiftNumber,
    required this.storeId,
    this.registerId,
    this.openedBy,
    this.openedAt,
    this.closedBy,
    this.closedAt,
    this.storeName,
    this.storeAddress,
    this.storePhone,
    this.registerName,
    this.registerCode,
    this.openedByName,
    this.closedByName,
  });

  final String id;
  final String shiftNumber;
  final String storeId;
  final String? registerId;
  final String? openedBy;
  final DateTime? openedAt;
  final String? closedBy;
  final DateTime? closedAt;
  final String? storeName;
  final String? storeAddress;
  final String? storePhone;
  final String? registerName;
  final String? registerCode;
  final String? openedByName;
  final String? closedByName;

  factory ShiftCloseHeader.fromJson(Map<String, dynamic> json) {
    return ShiftCloseHeader(
      id: _string(json['id']),
      shiftNumber: _string(json['shift_number']),
      storeId: _string(json['store_id']),
      registerId: _stringOrNull(json['register_id']),
      openedBy: _stringOrNull(json['opened_by']),
      openedAt: _date(json['opened_at']),
      closedBy: _stringOrNull(json['closed_by']),
      closedAt: _date(json['closed_at']),
      storeName: _stringOrNull(json['store_name']),
      storeAddress: _stringOrNull(json['store_address']),
      storePhone: _stringOrNull(json['store_phone']),
      registerName: _stringOrNull(json['register_name']),
      registerCode: _stringOrNull(json['register_code']),
      openedByName: _stringOrNull(json['opened_by_name']),
      closedByName: _stringOrNull(json['closed_by_name']),
    );
  }
}

/// Blok kas: rumus Lampiran F, sama persis dengan `expected_cash` server.
class ShiftCloseCash {
  const ShiftCloseCash({
    required this.openingCash,
    required this.cashSales,
    required this.nonCashSales,
    required this.cashInTotal,
    required this.cashOutTotal,
    required this.voidedCashTotal,
    required this.priorShiftVoidCash,
    required this.expectedCash,
    required this.closingCash,
    required this.cashDifference,
    required this.transactionCount,
    this.differenceReason,
    this.closingNotes,
  });

  final int openingCash;
  final int cashSales;
  final int nonCashSales;
  final int cashInTotal;
  final int cashOutTotal;
  final int voidedCashTotal;
  final int priorShiftVoidCash;
  final int expectedCash;
  final int closingCash;
  final int cashDifference;
  final int transactionCount;
  final String? differenceReason;
  final String? closingNotes;

  factory ShiftCloseCash.fromJson(Map<String, dynamic> json) {
    return ShiftCloseCash(
      openingCash: _int(json['opening_cash']),
      cashSales: _int(json['cash_sales']),
      nonCashSales: _int(json['non_cash_sales']),
      cashInTotal: _int(json['cash_in_total']),
      cashOutTotal: _int(json['cash_out_total']),
      voidedCashTotal: _int(json['voided_cash_total']),
      priorShiftVoidCash: _int(json['prior_shift_void_cash']),
      expectedCash: _int(json['expected_cash']),
      closingCash: _int(json['closing_cash']),
      cashDifference: _int(json['cash_difference']),
      transactionCount: _int(json['transaction_count']),
      differenceReason: _stringOrNull(json['difference_reason']),
      closingNotes: _stringOrNull(json['closing_notes']),
    );
  }

  bool get hasDifference => cashDifference != 0;
}

/// Pendapatan per metode bayar. Tiga metode selalu ada agar bentuk stabil.
class ShiftClosePayments {
  const ShiftClosePayments({
    required this.methods,
    required this.totalGross,
    required this.totalTax,
  });

  final List<ShiftClosePaymentMethod> methods;
  final int totalGross;
  final int totalTax;

  factory ShiftClosePayments.fromJson(Map<String, dynamic> json) {
    return ShiftClosePayments(
      methods: _list(json['methods'])
          .map(ShiftClosePaymentMethod.fromJson)
          .toList(),
      totalGross: _int(json['total_gross']),
      totalTax: _int(json['total_tax']),
    );
  }
}

class ShiftClosePaymentMethod {
  const ShiftClosePaymentMethod({
    required this.method,
    required this.count,
    required this.gross,
    required this.tax,
    required this.net,
  });

  final String method;
  final int count;
  final int gross;
  final int tax;
  final int net;

  factory ShiftClosePaymentMethod.fromJson(Map<String, dynamic> json) {
    return ShiftClosePaymentMethod(
      method: _string(json['method']),
      count: _int(json['count']),
      gross: _int(json['gross']),
      tax: _int(json['tax']),
      net: _int(json['net']),
    );
  }
}

/// Pengeluaran yang teratribusi ke shift ini (dana laci dan non-laci).
class ShiftCloseExpenses {
  const ShiftCloseExpenses({
    required this.drawerTotal,
    required this.nonDrawerTotal,
    required this.total,
    required this.items,
    this.attributedOnly = true,
    this.unattributedNote,
  });

  final int drawerTotal;
  final int nonDrawerTotal;
  final int total;
  final List<ShiftCloseExpenseItem> items;
  final bool attributedOnly;
  final String? unattributedNote;

  factory ShiftCloseExpenses.fromJson(Map<String, dynamic> json) {
    return ShiftCloseExpenses(
      drawerTotal: _int(json['drawer_total']),
      nonDrawerTotal: _int(json['non_drawer_total']),
      total: _int(json['total']),
      items: _list(json['items']).map(ShiftCloseExpenseItem.fromJson).toList(),
      attributedOnly: json['attributed_only'] != false,
      unattributedNote: _stringOrNull(json['unattributed_note']),
    );
  }
}

class ShiftCloseExpenseItem {
  const ShiftCloseExpenseItem({
    required this.id,
    required this.amount,
    required this.fundSource,
    this.category,
    this.description,
    this.fundSourceNote,
    this.occurredAt,
    this.recordedByName,
  });

  final String id;
  final int amount;
  final String fundSource;
  final String? category;
  final String? description;
  final String? fundSourceNote;
  final DateTime? occurredAt;
  final String? recordedByName;

  factory ShiftCloseExpenseItem.fromJson(Map<String, dynamic> json) {
    return ShiftCloseExpenseItem(
      id: _string(json['id']),
      amount: _int(json['amount']),
      fundSource: _string(json['fund_source']),
      category: _stringOrNull(json['category']),
      description: _stringOrNull(json['description']),
      fundSourceNote: _stringOrNull(json['fund_source_note']),
      occurredAt: _date(json['occurred_at']),
      recordedByName: _stringOrNull(json['recorded_by_name']),
    );
  }

  bool get isDrawer => fundSource == 'drawer';
}

/// Barang/jasa terjual: hanya transaksi `completed`, digabung per nama produk.
class ShiftCloseItemsSold {
  const ShiftCloseItemsSold({
    required this.lines,
    required this.lineCount,
    required this.totalQuantity,
    required this.totalSubtotal,
  });

  final List<ShiftCloseItemLine> lines;
  final int lineCount;
  final int totalQuantity;
  final int totalSubtotal;

  factory ShiftCloseItemsSold.fromJson(Map<String, dynamic> json) {
    return ShiftCloseItemsSold(
      lines: _list(json['lines']).map(ShiftCloseItemLine.fromJson).toList(),
      lineCount: _int(json['line_count']),
      totalQuantity: _int(json['total_quantity']),
      totalSubtotal: _int(json['total_subtotal']),
    );
  }

  bool get isEmpty => lines.isEmpty;
}

class ShiftCloseItemLine {
  const ShiftCloseItemLine({
    required this.productName,
    required this.quantity,
    required this.subtotal,
    this.isService = false,
  });

  final String productName;
  final int quantity;
  final int subtotal;
  final bool isService;

  factory ShiftCloseItemLine.fromJson(Map<String, dynamic> json) {
    return ShiftCloseItemLine(
      productName: _string(json['product_name']),
      quantity: _int(json['quantity']),
      subtotal: _int(json['subtotal']),
      isService: json['is_service'] == true,
    );
  }
}

/// Pembatalan: lokal (shift ini) dan yang dibukukan dari shift lain.
class ShiftCloseVoids {
  const ShiftCloseVoids({
    required this.voidedCashTotal,
    required this.priorShiftVoidCash,
    required this.items,
  });

  final int voidedCashTotal;
  final int priorShiftVoidCash;
  final List<ShiftCloseVoidItem> items;

  factory ShiftCloseVoids.fromJson(Map<String, dynamic> json) {
    return ShiftCloseVoids(
      voidedCashTotal: _int(json['voided_cash_total']),
      priorShiftVoidCash: _int(json['prior_shift_void_cash']),
      items: _list(json['items']).map(ShiftCloseVoidItem.fromJson).toList(),
    );
  }

  bool get isEmpty => items.isEmpty;
}

class ShiftCloseVoidItem {
  const ShiftCloseVoidItem({
    required this.invoiceNumber,
    required this.totalAmount,
    required this.paymentMethod,
    required this.carried,
    this.voidedAt,
    this.voidReason,
    this.originalShiftNumber,
  });

  final String invoiceNumber;
  final int totalAmount;
  final String paymentMethod;
  final bool carried;
  final DateTime? voidedAt;
  final String? voidReason;
  final String? originalShiftNumber;

  factory ShiftCloseVoidItem.fromJson(Map<String, dynamic> json) {
    return ShiftCloseVoidItem(
      invoiceNumber: _string(json['invoice_number']),
      totalAmount: _int(json['total_amount']),
      paymentMethod: _string(json['payment_method']),
      carried: json['carried'] == true,
      voidedAt: _date(json['voided_at']),
      voidReason: _stringOrNull(json['void_reason']),
      originalShiftNumber: _stringOrNull(json['original_shift_number']),
    );
  }
}

/// Kas masuk/keluar selama shift.
class ShiftCloseMovement {
  const ShiftCloseMovement({
    required this.movementType,
    required this.amount,
    this.reason,
    this.createdAt,
    this.createdByName,
    this.fromExpense = false,
  });

  final String movementType;
  final int amount;
  final String? reason;
  final DateTime? createdAt;
  final String? createdByName;
  final bool fromExpense;

  factory ShiftCloseMovement.fromJson(Map<String, dynamic> json) {
    return ShiftCloseMovement(
      movementType: _string(json['movement_type']),
      amount: _int(json['amount']),
      reason: _stringOrNull(json['reason']),
      createdAt: _date(json['created_at']),
      createdByName: _stringOrNull(json['created_by_name']),
      fromExpense: json['from_expense'] == true,
    );
  }

  bool get isCashIn => movementType == 'cash_in';
}

/// Peringatan pesanan tersimpan. Tidak memblokir tutup (Lampiran F).
class ShiftCloseSavedOrders {
  const ShiftCloseSavedOrders({
    required this.syncedCount,
    required this.syncedTotal,
    this.label = 'sudah tersinkron',
    this.blocking = false,
  });

  final int syncedCount;
  final int syncedTotal;
  final String label;
  final bool blocking;

  factory ShiftCloseSavedOrders.fromJson(Map<String, dynamic> json) {
    return ShiftCloseSavedOrders(
      syncedCount: _int(json['synced_count']),
      syncedTotal: _int(json['synced_total']),
      label: _stringOrNull(json['label']) ?? 'sudah tersinkron',
      blocking: json['blocking'] == true,
    );
  }

  bool get hasOrders => syncedCount > 0;
}

/// Pajak dari `transactions.tax_amount` yang tersimpan.
class ShiftCloseTax {
  const ShiftCloseTax({
    required this.enabled,
    required this.rate,
    required this.total,
    this.source = 'transactions.tax_amount',
    this.isEstimate = false,
  });

  final bool enabled;
  final double rate;
  final int total;
  final String source;
  final bool isEstimate;

  factory ShiftCloseTax.fromJson(Map<String, dynamic> json) {
    return ShiftCloseTax(
      enabled: json['enabled'] == true,
      rate: (json['rate'] as num?)?.toDouble() ?? 0,
      total: _int(json['total']),
      source: _stringOrNull(json['source']) ?? 'transactions.tax_amount',
      isEstimate: json['is_estimate'] == true,
    );
  }
}

/// Hasil `preview_shift_close`.
class ShiftClosePreview {
  const ShiftClosePreview({
    required this.shiftId,
    required this.expectedCash,
    required this.closingCash,
    required this.cashDifference,
    required this.differenceReasonRequired,
    required this.report,
  });

  final String shiftId;
  final int expectedCash;
  final int closingCash;
  final int cashDifference;
  final bool differenceReasonRequired;
  final ShiftCloseReport? report;

  factory ShiftClosePreview.fromJson(Map<String, dynamic> json) {
    return ShiftClosePreview(
      shiftId: _string(json['shift_id']),
      expectedCash: _int(json['expected_cash']),
      closingCash: _int(json['closing_cash']),
      cashDifference: _int(json['cash_difference']),
      differenceReasonRequired: json['difference_reason_required'] == true,
      report: ShiftCloseReport.tryParse(json['close_report']),
    );
  }
}

/// Hasil `get_shift_close_report` (cetak ulang).
class ShiftCloseReportEnvelope {
  const ShiftCloseReportEnvelope({
    required this.shiftId,
    required this.status,
    required this.reportAvailable,
    this.closeReportVersion,
    this.closedAt,
    this.report,
    this.postCloseCorrections,
  });

  final String shiftId;
  final String status;
  final bool reportAvailable;
  final int? closeReportVersion;
  final DateTime? closedAt;
  final ShiftCloseReport? report;

  /// Koreksi setelah tutup dicetak terpisah, tidak menyatu dengan angka beku.
  final PostCloseCorrectionsView? postCloseCorrections;

  factory ShiftCloseReportEnvelope.fromJson(Map<String, dynamic> json) {
    final corrections = json['post_close_corrections'];
    return ShiftCloseReportEnvelope(
      shiftId: _string(json['shift_id']),
      status: _string(json['status']),
      reportAvailable: json['report_available'] == true,
      closeReportVersion: _intOrNull(json['close_report_version']),
      closedAt: _date(json['closed_at']),
      report: ShiftCloseReport.tryParse(json['close_report']),
      postCloseCorrections: corrections is Map
          ? PostCloseCorrectionsView.fromJson(
              Map<String, dynamic>.from(corrections),
            )
          : null,
    );
  }
}

/// Blok "Koreksi setelah tutup" untuk cetak ulang.
class PostCloseCorrectionsView {
  const PostCloseCorrectionsView({
    required this.count,
    required this.cashEffect,
    this.items = const [],
  });

  final int count;
  final int cashEffect;
  final List<PostCloseCorrectionView> items;

  bool get isEmpty => count == 0;

  factory PostCloseCorrectionsView.fromJson(Map<String, dynamic> json) {
    return PostCloseCorrectionsView(
      count: _int(json['count']),
      cashEffect: _int(json['cash_effect']),
      items: _list(json['items']).map(PostCloseCorrectionView.fromJson).toList(),
    );
  }
}

class PostCloseCorrectionView {
  const PostCloseCorrectionView({
    required this.type,
    required this.amount,
    required this.cashImpact,
    this.reference,
    this.reason,
    this.occurredAt,
  });

  final String type;
  final int amount;
  final int cashImpact;
  final String? reference;
  final String? reason;
  final DateTime? occurredAt;

  factory PostCloseCorrectionView.fromJson(Map<String, dynamic> json) {
    return PostCloseCorrectionView(
      type: _string(json['type']),
      amount: _int(json['amount']),
      cashImpact: _int(json['cash_impact']),
      reference: _stringOrNull(json['reference']),
      reason: _stringOrNull(json['reason']),
      occurredAt: _date(json['occurred_at']),
    );
  }

  String get typeLabel => switch (type) {
    'sale_void' => 'Pembatalan penjualan',
    'cash_movement' => 'Kas masuk/keluar',
    'expense' => 'Pengeluaran',
    _ => type,
  };
}
