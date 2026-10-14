import 'daily_expense.dart';

class DailySummary {
  final DateTime date;
  final int totalIncome;
  final int totalExpenses;
  final int netProfit;
  final int transactionCount;
  final List<DailyExpense> expenses;

  const DailySummary({
    required this.date,
    required this.totalIncome,
    required this.totalExpenses,
    required this.netProfit,
    required this.transactionCount,
    required this.expenses,
  });

  DailySummary copyWith({
    DateTime? date,
    int? totalIncome,
    int? totalExpenses,
    int? netProfit,
    int? transactionCount,
    List<DailyExpense>? expenses,
  }) {
    return DailySummary(
      date: date ?? this.date,
      totalIncome: totalIncome ?? this.totalIncome,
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
