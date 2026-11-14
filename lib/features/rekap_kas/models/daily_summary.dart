import '../../../utils/date_range.dart';
import 'daily_expense.dart';

/// Ringkasan satu hari untuk Rekap Kas.
///
/// Angka berasal dari RPC server (`get_financial_day_summary` /
/// `get_daily_summaries`). Definisi mengikuti keputusan bisnis M2D:
///
/// ```text
/// totalIncome   = penjualan bersih (subtotal − diskon, tanpa pajak)
/// grossIncome   = penerimaan bruto (termasuk pajak)
/// netProfit     = hasil operasional (penjualan bersih − semua pengeluaran)
/// cashRemaining = penjualan tunai bersih − pengeluaran dari uang laci
/// ```
///
/// [netProfit] dan [cashRemaining] sengaja dipisah: yang pertama mengukur
/// untung operasional, yang kedua mengukur uang tunai yang masih ada di laci.
class DailySummary {
  final DateTime date;

  /// Penjualan bersih: subtotal − diskon, tanpa pajak.
  final int totalIncome;

  /// Total diskon transaksi pada hari itu.
  final int totalDiscount;

  /// Total pajak yang dikumpulkan (kewajiban, bukan pendapatan).
  final int totalTax;

  /// Penerimaan bruto termasuk pajak.
  final int grossIncome;

  final int totalExpenses;
  final int netProfit;
  final int transactionCount;

  /// Pengeluaran bersumber uang laci pada hari itu.
  final int drawerExpenses;

  /// Pengeluaran yang bukan dari laci (transfer, tunai pemilik, dll).
  final int nonDrawerExpenses;

  /// Penjualan tunai bersih − pengeluaran laci (tanpa modal awal).
  /// Beda dari [netProfit] yang merupakan hasil operasional.
  final int cashRemaining;

  /// Transaksi void pada tanggal void-nya.
  final int voidedCount;
  final int voidedAmount;

  final List<DailyExpense> expenses;

  const DailySummary({
    required this.date,
    required this.totalIncome,
    this.totalDiscount = 0,
    this.totalTax = 0,
    this.grossIncome = 0,
    required this.totalExpenses,
    required this.netProfit,
    required this.transactionCount,
    this.drawerExpenses = 0,
    this.nonDrawerExpenses = 0,
    this.cashRemaining = 0,
    this.voidedCount = 0,
    this.voidedAmount = 0,
    required this.expenses,
  });

  /// Baris dari RPC agregat `get_daily_summaries`.
  factory DailySummary.fromAggregateJson(Map<String, dynamic> json) {
    return DailySummary(
      date: DateTime.parse(json['date'] as String),
      totalIncome: (json['total_income'] as num?)?.toInt() ?? 0,
      totalDiscount: (json['total_discount'] as num?)?.toInt() ?? 0,
      totalTax: (json['total_tax'] as num?)?.toInt() ?? 0,
      grossIncome: (json['gross_income'] as num?)?.toInt() ?? 0,
      totalExpenses: (json['total_expenses'] as num?)?.toInt() ?? 0,
      netProfit: (json['net_profit'] as num?)?.toInt() ?? 0,
      transactionCount: (json['transaction_count'] as num?)?.toInt() ?? 0,
      voidedCount: (json['voided_count'] as num?)?.toInt() ?? 0,
      voidedAmount: (json['voided_amount'] as num?)?.toInt() ?? 0,
      expenses: const [],
    );
  }

  /// Payload `get_financial_day_summary` (satu hari, lengkap dengan rincian
  /// pengeluaran). RPC ini memakai nama field `totals`, bukan field datar.
  factory DailySummary.fromFinancialDayJson(Map<String, dynamic> json) {
    final totals = (json['totals'] as Map?) ?? const {};
    final rawExpenses = (json['expenses'] as List?) ?? const [];

    return DailySummary(
      date: DateTime.tryParse(json['date']?.toString() ?? '') ??
          DateRange.nowJakarta(),
      totalIncome: _int(totals['net_sales']),
      totalDiscount: _int(totals['discounts']),
      totalTax: _int(totals['tax']),
      grossIncome: _int(totals['gross_receipts']),
      totalExpenses: _int(totals['expenses']),
      netProfit: _int(totals['operating_result']),
      transactionCount: _int(totals['transaction_count']),
      drawerExpenses: _int(totals['drawer_expenses']),
      nonDrawerExpenses: _int(totals['non_drawer_expenses']),
      cashRemaining: _int(totals['cash_remaining']),
      voidedCount: _int(totals['voided_count']),
      voidedAmount: _int(totals['voided_amount']),
      expenses: rawExpenses
          .map((row) => _expenseFromJson(Map<String, dynamic>.from(row as Map)))
          .toList(growable: false),
    );
  }

  static int _int(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static DailyExpense _expenseFromJson(Map<String, dynamic> json) {
    final createdAt = DateTime.tryParse(
      json['created_at']?.toString() ?? '',
    )?.toLocal();
    return DailyExpense(
      id: json['id']?.toString() ?? '',
      expenseDate:
          DateTime.tryParse(json['expense_date']?.toString() ?? '') ??
          DateRange.nowJakarta(),
      categoryId: json['category_id']?.toString() ?? '',
      categoryName: json['category_name'] as String?,
      categoryIcon: json['category_icon'] as String?,
      amount: _int(json['amount']),
      description: json['description'] as String?,
      createdAt: createdAt ?? DateTime.now(),
      fundSource: json['fund_source'] as String? ?? 'non_drawer',
      fundSourceNote: json['fund_source_note'] as String?,
      shiftId: json['shift_id'] as String?,
    );
  }

  /// Apakah tanggal ini adalah hari ini.
  bool get isToday => DateRange.isToday(date);

  /// Hari kemarin atau sebelumnya = read-only (terkunci).
  bool get isLocked => !isToday;

  DailySummary copyWith({
    DateTime? date,
    int? totalIncome,
    int? totalDiscount,
    int? totalTax,
    int? grossIncome,
    int? totalExpenses,
    int? netProfit,
    int? transactionCount,
    int? drawerExpenses,
    int? nonDrawerExpenses,
    int? cashRemaining,
    int? voidedCount,
    int? voidedAmount,
    List<DailyExpense>? expenses,
  }) {
    return DailySummary(
      date: date ?? this.date,
      totalIncome: totalIncome ?? this.totalIncome,
      totalDiscount: totalDiscount ?? this.totalDiscount,
      totalTax: totalTax ?? this.totalTax,
      grossIncome: grossIncome ?? this.grossIncome,
      totalExpenses: totalExpenses ?? this.totalExpenses,
      netProfit: netProfit ?? this.netProfit,
      transactionCount: transactionCount ?? this.transactionCount,
      drawerExpenses: drawerExpenses ?? this.drawerExpenses,
      nonDrawerExpenses: nonDrawerExpenses ?? this.nonDrawerExpenses,
      cashRemaining: cashRemaining ?? this.cashRemaining,
      voidedCount: voidedCount ?? this.voidedCount,
      voidedAmount: voidedAmount ?? this.voidedAmount,
      expenses: expenses ?? this.expenses,
    );
  }

  /// Group expenses by category.
  Map<String, List<DailyExpense>> get expensesByCategory {
    final Map<String, List<DailyExpense>> grouped = {};
    for (final expense in expenses) {
      final categoryName = expense.categoryName ?? 'Lain-lain';
      grouped.putIfAbsent(categoryName, () => []).add(expense);
    }
    return grouped;
  }

  /// Get total amount for a specific category.
  int getTotalForCategory(String categoryName) {
    return expenses
        .where((e) => (e.categoryName ?? 'Lain-lain') == categoryName)
        .fold(0, (sum, e) => sum + e.amount);
  }
}
