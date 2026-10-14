import 'dart:developer' as dev;
import '../../../config/supabase_config.dart';
import '../models/expense_category.dart';
import '../models/daily_expense.dart';
import '../models/daily_summary.dart';

class KalkulasiRepository {
  final _supabase = SupabaseConfig.client;

  // ============================================
  // EXPENSE CATEGORIES
  // ============================================

  /// Get all expense categories
  Future<List<ExpenseCategory>> getCategories() async {
    try {
      final response = await _supabase
          .from('expense_categories')
          .select()
          .order('is_default', ascending: false)
          .order('name');

      return (response as List)
          .map((json) => ExpenseCategory.fromJson(json))
          .toList();
    } catch (e, stackTrace) {
      dev.log(
        'Error getting categories',
        name: 'KalkulasiRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // ============================================
  // DAILY EXPENSES
  // ============================================

  /// Add new expense
  Future<DailyExpense> addExpense({
    required String categoryId,
    required int amount,
    String? description,
    DateTime? date,
  }) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('User not authenticated');

      final expenseDate = date ?? DateTime.now();

      final data = {
        'expense_date': expenseDate.toIso8601String().split(
          'T',
        )[0], // YYYY-MM-DD
        'category_id': categoryId,
        'amount': amount,
        'description': description,
        'created_by': userId,
      };

      final response = await _supabase
          .from('daily_expenses')
          .insert(data)
          .select('*, expense_categories(*)')
          .single();

      dev.log('Expense added successfully', name: 'KalkulasiRepository');

      return DailyExpense.fromJson(response);
    } catch (e, stackTrace) {
      dev.log(
        'Error adding expense',
        name: 'KalkulasiRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Get expenses for a specific date
  Future<List<DailyExpense>> getExpensesByDate(DateTime date) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('User not authenticated');

      final dateStr = date.toIso8601String().split('T')[0]; // YYYY-MM-DD

      final response = await _supabase
          .from('daily_expenses')
          .select('*, expense_categories(*)')
          .eq('created_by', userId)
          .eq('expense_date', dateStr)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => DailyExpense.fromJson(json))
          .toList();
    } catch (e, stackTrace) {
      dev.log(
        'Error getting expenses by date',
        name: 'KalkulasiRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Update expense
  Future<DailyExpense> updateExpense(
    String id, {
    int? amount,
    String? description,
    String? categoryId,
  }) async {
    try {
      final data = <String, dynamic>{};
      if (amount != null) data['amount'] = amount;
      if (description != null) data['description'] = description;
      if (categoryId != null) data['category_id'] = categoryId;

      if (data.isEmpty) {
        throw Exception('No fields to update');
      }

      final response = await _supabase
          .from('daily_expenses')
          .update(data)
          .eq('id', id)
          .select('*, expense_categories(*)')
          .single();

      dev.log('Expense updated successfully', name: 'KalkulasiRepository');

      return DailyExpense.fromJson(response);
    } catch (e, stackTrace) {
      dev.log(
        'Error updating expense',
        name: 'KalkulasiRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Delete expense
  Future<void> deleteExpense(String id) async {
    try {
      await _supabase.from('daily_expenses').delete().eq('id', id);

      dev.log('Expense deleted successfully', name: 'KalkulasiRepository');
    } catch (e, stackTrace) {
      dev.log(
        'Error deleting expense',
        name: 'KalkulasiRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // ============================================
  // DAILY SUMMARY
  // ============================================

  /// Get daily summary for a specific date
  Future<DailySummary> getDailySummary(DateTime date) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('User not authenticated');

      final startOfDay = DateTime(date.year, date.month, date.day);
      final endOfDay = startOfDay.add(const Duration(days: 1));

      // Get total income from transactions
      final transactionsResponse = await _supabase
          .from('transactions')
          .select('total_amount')
          .eq('cashier_id', userId)
          .gte('created_at', startOfDay.toUtc().toIso8601String())
          .lt('created_at', endOfDay.toUtc().toIso8601String());

      final totalIncome = (transactionsResponse as List).fold<int>(
        0,
        (sum, row) => sum + (row['total_amount'] as num).toInt(),
      );

      final transactionCount = (transactionsResponse as List).length;

      // Get expenses
      final expenses = await getExpensesByDate(date);

      // Calculate total expenses
      final totalExpenses = expenses.fold<int>(
        0,
        (sum, expense) => sum + expense.amount,
      );

      // Calculate net profit
      final netProfit = totalIncome - totalExpenses;

      dev.log(
        'Daily summary retrieved: Income=$totalIncome, Expenses=$totalExpenses, Net=$netProfit',
        name: 'KalkulasiRepository',
      );

      return DailySummary(
        date: date,
        totalIncome: totalIncome,
        totalExpenses: totalExpenses,
        netProfit: netProfit,
        transactionCount: transactionCount,
        expenses: expenses,
      );
    } catch (e, stackTrace) {
      dev.log(
        'Error getting daily summary',
        name: 'KalkulasiRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Get monthly summaries (per day)
  Future<List<DailySummary>> getMonthlySummaries(int year, int month) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('User not authenticated');

      final lastDay = DateTime(year, month + 1, 0);

      final summaries = <DailySummary>[];

      // Loop through each day of the month
      for (int day = 1; day <= lastDay.day; day++) {
        final date = DateTime(year, month, day);
        final summary = await getDailySummary(date);
        summaries.add(summary);
      }

      dev.log(
        'Monthly summaries retrieved for $year-$month',
        name: 'KalkulasiRepository',
      );

      return summaries;
    } catch (e, stackTrace) {
      dev.log(
        'Error getting monthly summaries',
        name: 'KalkulasiRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}
