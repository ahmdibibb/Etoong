/// DTO tunggal laporan keuangan.
///
/// Sumber: RPC `get_financial_report`, `get_financial_day_summary`, dan
/// `get_shift_ledger_reconciliation`. Semua angka uang di dashboard, layar
/// Laporan, PDF, dan Excel berasal dari objek ini — tidak ada agregasi ulang
/// di perangkat.
///
/// Definisi angka (lihat `docs/M2C_M3_FINANCIAL_LEDGER_PLAN.md`):
///
/// ```text
/// penjualan_bersih  = subtotal − diskon_transaksi   (tanpa pajak)
/// pajak             = total_amount − penjualan_bersih
/// penerimaan_bruto  = penjualan_bersih + pajak
/// hasil_operasional = penjualan_bersih − pengeluaran
/// ```
library;

int _asInt(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

String? _asNullableString(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

DateTime? _asDate(Object? value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}

Map<String, dynamic> _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return const {};
}

List<Map<String, dynamic>> _asMapList(Object? value) {
  if (value is! List) return const [];
  return value.map(_asMap).toList(growable: false);
}

/// Cakupan agregasi laporan.
enum ReportScope {
  store('store', 'Cabang ini'),
  organization('organization', 'Semua cabang');

  const ReportScope(this.dbValue, this.label);

  /// Nilai yang dikirim ke parameter `p_scope`.
  final String dbValue;

  /// Label yang ditampilkan di UI.
  final String label;

  static ReportScope fromDb(String? value) {
    return value == organization.dbValue ? organization : store;
  }
}

/// Metadata permintaan laporan: periode, cakupan, dan filter yang aktif.
class FinancialReportMeta {
  const FinancialReportMeta({
    required this.startDate,
    required this.endDate,
    required this.timezone,
    required this.scope,
    required this.storeIds,
    required this.storeNames,
    required this.registerId,
    required this.shiftId,
    required this.paymentMethod,
    required this.expensesIncluded,
    this.expensesScope = 'all',
    required this.days,
    required this.generatedAt,
  });

  final DateTime startDate;
  final DateTime endDate;
  final String timezone;
  final ReportScope scope;
  final List<String> storeIds;
  final List<String> storeNames;
  final String? registerId;
  final String? shiftId;

  /// Metode bayar yang dipakai sebagai filter (nilai DB), `null` = semua.
  final String? paymentMethod;

  /// `false` bila filter register/shift aktif: pengeluaran tidak punya
  /// register/shift sehingga tidak ikut dihitung dan selisihnya dinyatakan.
  final bool expensesIncluded;
  final String expensesScope;
  final int days;
  final DateTime? generatedAt;

  factory FinancialReportMeta.fromJson(Map<String, dynamic> json) {
    final stores = json['store_ids'];
    final names = json['store_names'];
    return FinancialReportMeta(
      startDate: _asDate(json['start_date']) ?? DateTime(1970),
      endDate: _asDate(json['end_date']) ?? DateTime(1970),
      timezone: json['timezone']?.toString() ?? 'Asia/Jakarta',
      scope: ReportScope.fromDb(json['scope']?.toString()),
      storeIds: stores is List
          ? stores.map((e) => e.toString()).toList(growable: false)
          : const [],
      storeNames: names is List
          ? names.map((e) => e.toString()).toList(growable: false)
          : const [],
      registerId: _asNullableString(json['register_id']),
      shiftId: _asNullableString(json['shift_id']),
      paymentMethod: _asNullableString(json['payment_method']),
      expensesIncluded: json['expenses_included'] as bool? ?? true,
      expensesScope: json['expenses_scope']?.toString() ?? 'all',
      days: _asInt(json['days']),
      generatedAt: _asDate(json['generated_at']),
    );
  }

  /// Nama cabang untuk header laporan; beberapa cabang digabung dengan koma.
  String get storeLabel {
    if (storeNames.isEmpty) return 'Cabang aktif';
    return storeNames.join(', ');
  }
}

/// Total periode. Semua nominal dalam rupiah penuh.
class FinancialReportTotals {
  const FinancialReportTotals({
    this.netSales = 0,
    this.discounts = 0,
    this.tax = 0,
    this.grossReceipts = 0,
    this.cashReceipts = 0,
    this.nonCashReceipts = 0,
    this.expenses = 0,
    this.drawerExpenses = 0,
    this.nonDrawerExpenses = 0,
    this.cashRemaining = 0,
    this.operatingResult = 0,
    this.transactionCount = 0,
    this.averageTicket = 0,
    this.voidedCount = 0,
    this.voidedAmount = 0,
    this.productSubtotal = 0,
    this.productQuantity = 0,
    this.cashLedgerNet = 0,
    this.openingCashTotal = 0,
  });

  /// Penjualan bersih = subtotal − diskon, tanpa pajak.
  final int netSales;
  final int discounts;

  /// Pajak keluaran: kewajiban, bukan pendapatan.
  final int tax;

  /// Penerimaan bruto = penjualan bersih + pajak.
  final int grossReceipts;
  final int cashReceipts;
  final int nonCashReceipts;
  final int expenses;
  final int drawerExpenses;
  final int nonDrawerExpenses;
  final int cashRemaining;
  final int operatingResult;
  final int transactionCount;
  final int averageTicket;
  final int voidedCount;
  final int voidedAmount;
  final int productSubtotal;
  final int productQuantity;

  /// Perubahan kas fisik menurut ledger (`cash_impact`).
  final int cashLedgerNet;
  final int openingCashTotal;

  factory FinancialReportTotals.fromJson(Map<String, dynamic> json) {
    return FinancialReportTotals(
      netSales: _asInt(json['net_sales']),
      discounts: _asInt(json['discounts']),
      tax: _asInt(json['tax']),
      grossReceipts: _asInt(json['gross_receipts']),
      cashReceipts: _asInt(json['cash_receipts']),
      nonCashReceipts: _asInt(json['non_cash_receipts']),
      expenses: _asInt(json['expenses']),
      drawerExpenses: _asInt(json['drawer_expenses']),
      nonDrawerExpenses: _asInt(json['non_drawer_expenses']),
      cashRemaining: _asInt(json['cash_remaining']),
      operatingResult: _asInt(json['operating_result']),
      transactionCount: _asInt(json['transaction_count']),
      averageTicket: _asInt(json['average_ticket']),
      voidedCount: _asInt(json['voided_count']),
      voidedAmount: _asInt(json['voided_amount']),
      productSubtotal: _asInt(json['product_subtotal']),
      productQuantity: _asInt(json['product_quantity']),
      cashLedgerNet: _asInt(json['cash_ledger_net']),
      openingCashTotal: _asInt(json['opening_cash_total']),
    );
  }

  bool get hasSales => transactionCount > 0 || netSales != 0 || grossReceipts != 0;
}

/// Satu baris breakdown metode bayar.
class FinancialPaymentMethodRow {
  const FinancialPaymentMethodRow({
    required this.method,
    this.count = 0,
    this.netSales = 0,
    this.tax = 0,
    this.gross = 0,
    this.cashImpact = 0,
  });

  /// Nilai DB: `Cash`, `EDC`, atau `Transfer`.
  final String method;
  final int count;
  final int netSales;
  final int tax;
  final int gross;
  final int cashImpact;

  factory FinancialPaymentMethodRow.fromJson(Map<String, dynamic> json) {
    return FinancialPaymentMethodRow(
      method: json['method']?.toString() ?? '',
      count: _asInt(json['count']),
      netSales: _asInt(json['net_sales']),
      tax: _asInt(json['tax']),
      gross: _asInt(json['gross']),
      cashImpact: _asInt(json['cash_impact']),
    );
  }
}

/// Satu hari dalam rentang laporan; selalu lengkap termasuk hari nol.
class FinancialDailyRow {
  const FinancialDailyRow({
    required this.date,
    this.netSales = 0,
    this.tax = 0,
    this.gross = 0,
    this.expenses = 0,
    this.operatingResult = 0,
    this.transactionCount = 0,
  });

  final DateTime date;
  final int netSales;
  final int tax;
  final int gross;
  final int expenses;
  final int operatingResult;
  final int transactionCount;

  factory FinancialDailyRow.fromJson(Map<String, dynamic> json) {
    return FinancialDailyRow(
      date: _asDate(json['date']) ?? DateTime(1970),
      netSales: _asInt(json['net_sales']),
      tax: _asInt(json['tax']),
      gross: _asInt(json['gross']),
      expenses: _asInt(json['expenses']),
      operatingResult: _asInt(json['operating_result']),
      transactionCount: _asInt(json['transaction_count']),
    );
  }
}

/// Satu jam pada laporan harian (hanya terisi bila rentang satu hari).
class FinancialHourlyRow {
  const FinancialHourlyRow({
    required this.hour,
    this.netSales = 0,
    this.transactionCount = 0,
  });

  final int hour;
  final int netSales;
  final int transactionCount;

  factory FinancialHourlyRow.fromJson(Map<String, dynamic> json) {
    return FinancialHourlyRow(
      hour: _asInt(json['hour']),
      netSales: _asInt(json['net_sales']),
      transactionCount: _asInt(json['transaction_count']),
    );
  }
}

/// Baris produk terlaris. `revenue` = subtotal item sebelum diskon transaksi.
class FinancialProductRow {
  const FinancialProductRow({
    required this.productName,
    this.quantity = 0,
    this.revenue = 0,
  });

  final String productName;
  final int quantity;
  final int revenue;

  factory FinancialProductRow.fromJson(Map<String, dynamic> json) {
    return FinancialProductRow(
      productName: json['product_name']?.toString() ?? '',
      quantity: _asInt(json['quantity']),
      revenue: _asInt(json['revenue']),
    );
  }
}

/// Satu pengeluaran operasional pada periode laporan.
class FinancialExpenseRow {
  const FinancialExpenseRow({
    required this.id,
    required this.date,
    this.categoryId,
    this.categoryName,
    this.categoryIcon,
    this.description,
    this.amount = 0,
    this.storeId,
    this.fundSource = 'non_drawer',
    this.fundSourceNote,
    this.shiftId,
    this.registerId,
    this.createdAt,
  });

  final String id;
  final DateTime date;
  final String? categoryId;
  final String? categoryName;
  final String? categoryIcon;
  final String? description;
  final int amount;
  final String? storeId;
  final String fundSource;
  final String? fundSourceNote;
  final String? shiftId;
  final String? registerId;
  final DateTime? createdAt;

  factory FinancialExpenseRow.fromJson(Map<String, dynamic> json) {
    return FinancialExpenseRow(
      id: json['id']?.toString() ?? '',
      date: _asDate(json['date']) ?? DateTime(1970),
      categoryId: _asNullableString(json['category_id']),
      categoryName: _asNullableString(json['category']),
      categoryIcon: _asNullableString(json['category_icon']),
      description: _asNullableString(json['description']),
      amount: _asInt(json['amount']),
      storeId: _asNullableString(json['store_id']),
      fundSource: _asNullableString(json['fund_source']) ?? 'non_drawer',
      fundSourceNote: _asNullableString(json['fund_source_note']),
      shiftId: _asNullableString(json['shift_id']),
      registerId: _asNullableString(json['register_id']),
      createdAt: _asDate(json['created_at']),
    );
  }

  String get displayCategory => categoryName ?? 'Lain-lain';
}

/// Satu pemeriksaan rekonsiliasi ledger terhadap tabel sumber.
class FinancialReconciliationCheck {
  const FinancialReconciliationCheck({
    required this.name,
    this.ledger = 0,
    this.source,
    this.recorded,
    this.difference = 0,
    this.matches = true,
  });

  /// Nama teknis dari server: `net_sales`, `tax`, `gross_receipts`, dst.
  final String name;
  final int ledger;

  /// Pembanding dari tabel sumber (laporan periode).
  final int? source;

  /// Pembanding dari snapshot tersimpan (rekonsiliasi shift).
  final int? recorded;
  final int difference;
  final bool matches;

  factory FinancialReconciliationCheck.fromJson(Map<String, dynamic> json) {
    return FinancialReconciliationCheck(
      name: json['name']?.toString() ?? '',
      ledger: _asInt(json['ledger']),
      source: _asNullableInt(json['source']),
      recorded: _asNullableInt(json['recorded']),
      difference: _asInt(json['difference']),
      matches: json['matches'] as bool? ?? true,
    );
  }

  /// Label manusia untuk nama teknis di atas.
  String get label {
    switch (name) {
      case 'net_sales':
        return 'Penjualan bersih';
      case 'tax':
        return 'Pajak';
      case 'gross_receipts':
        return 'Penerimaan bruto';
      case 'expenses':
        return 'Pengeluaran';
      case 'product_bridge':
        return 'Jembatan produk';
      case 'cash_sales':
        return 'Penjualan tunai';
      case 'non_cash_sales':
        return 'Penjualan non-tunai';
      case 'voided_cash_total':
        return 'Void tunai';
      case 'cash_in_total':
        return 'Kas masuk';
      case 'cash_out_total':
        return 'Kas keluar';
      case 'transaction_count':
        return 'Jumlah transaksi';
      case 'expected_cash':
        return 'Kas diharapkan';
      case 'cash_variance':
        return 'Selisih kas';
      case 'cash_on_hand':
        return 'Kas fisik';
      default:
        return name;
    }
  }

  /// Angka pembanding yang tersedia (sumber atau snapshot).
  int get comparison => source ?? recorded ?? 0;
}

/// Hasil rekonsiliasi: `balanced = false` berarti ada selisih yang harus
/// dijelaskan, bukan diperbaiki diam-diam.
class FinancialReconciliation {
  const FinancialReconciliation({
    required this.balanced,
    required this.checks,
  });

  final bool balanced;
  final List<FinancialReconciliationCheck> checks;

  static const FinancialReconciliation empty = FinancialReconciliation(
    balanced: true,
    checks: [],
  );

  factory FinancialReconciliation.fromJson(Map<String, dynamic> json) {
    return FinancialReconciliation(
      balanced: json['balanced'] as bool? ?? true,
      checks: _asMapList(json['checks'])
          .map(FinancialReconciliationCheck.fromJson)
          .toList(growable: false),
    );
  }

  List<FinancialReconciliationCheck> get failingChecks =>
      checks.where((check) => !check.matches).toList(growable: false);
}

/// Laporan keuangan lengkap untuk satu permintaan filter.
class FinancialReport {
  const FinancialReport({
    required this.meta,
    required this.totals,
    this.paymentMethods = const [],
    this.daily = const [],
    this.hourly = const [],
    this.products = const [],
    this.expenses = const [],
    this.reconciliation = FinancialReconciliation.empty,
  });

  final FinancialReportMeta meta;
  final FinancialReportTotals totals;
  final List<FinancialPaymentMethodRow> paymentMethods;
  final List<FinancialDailyRow> daily;
  final List<FinancialHourlyRow> hourly;
  final List<FinancialProductRow> products;
  final List<FinancialExpenseRow> expenses;
  final FinancialReconciliation reconciliation;

  factory FinancialReport.fromJson(Map<String, dynamic> json) {
    return FinancialReport(
      meta: FinancialReportMeta.fromJson(_asMap(json['meta'])),
      totals: FinancialReportTotals.fromJson(_asMap(json['totals'])),
      paymentMethods: _asMapList(json['payment_methods'])
          .map(FinancialPaymentMethodRow.fromJson)
          .toList(growable: false),
      daily: _asMapList(json['daily'])
          .map(FinancialDailyRow.fromJson)
          .toList(growable: false),
      hourly: _asMapList(json['hourly'])
          .map(FinancialHourlyRow.fromJson)
          .toList(growable: false),
      products: _asMapList(json['products'])
          .map(FinancialProductRow.fromJson)
          .toList(growable: false),
      expenses: _asMapList(json['expenses'])
          .map(FinancialExpenseRow.fromJson)
          .toList(growable: false),
      reconciliation: FinancialReconciliation.fromJson(
        _asMap(json['reconciliation']),
      ),
    );
  }

  /// `true` bila tidak ada transaksi maupun pengeluaran pada periode ini.
  bool get isEmpty =>
      totals.transactionCount == 0 && expenses.isEmpty && totals.netSales == 0;

  /// Baris metode bayar untuk nilai DB tertentu; nol bila tidak ada transaksi.
  FinancialPaymentMethodRow paymentMethod(String dbMethod) {
    for (final row in paymentMethods) {
      if (row.method.toLowerCase() == dbMethod.toLowerCase()) return row;
    }
    return FinancialPaymentMethodRow(method: dbMethod);
  }

  /// Deret grafik: per jam untuk rentang satu hari, per hari untuk sisanya.
  bool get usesHourlySeries => hourly.isNotEmpty && meta.days <= 1;
}

/// Rekonsiliasi satu shift: ledger vs snapshot `cash_shifts`.
class FinancialShiftReconciliation {
  const FinancialShiftReconciliation({
    required this.shiftId,
    required this.status,
    this.storeId,
    this.registerId,
    this.shiftNumber,
    this.expectedCash = 0,
    this.cashVariance = 0,
    this.cashOnHand = 0,
    this.checks = const [],
    this.balanced = true,
  });

  final String shiftId;
  final String status;
  final String? storeId;
  final String? registerId;
  final String? shiftNumber;
  final int expectedCash;
  final int cashVariance;
  final int cashOnHand;
  final List<FinancialReconciliationCheck> checks;
  final bool balanced;

  factory FinancialShiftReconciliation.fromJson(Map<String, dynamic> json) {
    return FinancialShiftReconciliation(
      shiftId: json['shift_id']?.toString() ?? '',
      status: json['status']?.toString() ?? 'open',
      storeId: _asNullableString(json['store_id']),
      registerId: _asNullableString(json['register_id']),
      shiftNumber: _asNullableString(json['shift_number']),
      expectedCash: _asInt(json['expected_cash']),
      cashVariance: _asInt(json['cash_variance']),
      cashOnHand: _asInt(json['cash_on_hand']),
      checks: _asMapList(json['checks'])
          .map(FinancialReconciliationCheck.fromJson)
          .toList(growable: false),
      balanced: json['balanced'] as bool? ?? true,
    );
  }

  List<FinancialReconciliationCheck> get failingChecks =>
      checks.where((check) => !check.matches).toList(growable: false);
}
