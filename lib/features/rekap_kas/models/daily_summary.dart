import 'package:flutter/material.dart';
import 'daily_expense.dart';

class DailySummary {
  final DateTime date;
  final int totalIncome; // Subtotal (tanpa pajak dan tanpa diskon transaksi)
  final int totalDiscount; // Total diskon transaksi
  final int totalTax; // Total pajak yang dikumpulkan
  final int grossIncome; // Yang masuk ke kas (total_amount)
  final int totalExpenses;
  final int netProfit;
  final int transactionCount;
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
    required this.expenses,
  });

  factory DailySummary.fromAggregateJson(Map<String, dynamic> json) {
    return DailySummary(
      date: DateTime.parse(json['date'] as String),
      totalIncome: (json['total_income'] as num).toInt(),
      totalDiscount: (json['total_discount'] as num?)?.toInt() ?? 0,
      totalTax: (json['total_tax'] as num?)?.toInt() ?? 0,
      grossIncome: (json['gross_income'] as num?)?.toInt() ?? 0,
      totalExpenses: (json['total_expenses'] as num).toInt(),
      netProfit: (json['net_profit'] as num).toInt(),
      transactionCount: (json['transaction_count'] as num).toInt(),
      expenses: const [],
    );
  }

  /// Apakah tanggal ini adalah hari ini
  bool get isToday => DateUtils.isSameDay(date, DateTime.now());

  /// Hari kemarin atau sebelumnya = read-only (terkunci)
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
      expenses: expenses ?? this.expenses,
    );
  }

  /// Group expenses by category
  Map<String, List<DailyExpense>> get expensesByCategory {
    final Map<String, List<DailyExpense>> grouped = {};
    for (final expense in expenses) {
      final categoryName = expense.categoryName ?? 'Lain-lain';
      grouped.putIfAbsent(categoryName, () => []).add(expense);
    }
    return grouped;
  }

  /// Get total amount for a specific category
  int getTotalForCategory(String categoryName) {
    return expenses
        .where((e) => (e.categoryName ?? 'Lain-lain') == categoryName)
        .fold(0, (sum, e) => sum + e.amount);
  }
}
