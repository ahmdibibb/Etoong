import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:developer' as dev;

import '../models/expense_category.dart';
import '../models/daily_expense.dart';
import '../models/daily_summary.dart';
import '../repositories/kalkulasi_repository.dart';

// ============================================
// REPOSITORY PROVIDER
// ============================================

final kalkulasiRepositoryProvider = Provider<KalkulasiRepository>((ref) {
  return KalkulasiRepository();
});

// ============================================
// EXPENSE CATEGORIES PROVIDER
// ============================================

final expenseCategoriesProvider =
    AsyncNotifierProvider<ExpenseCategoriesNotifier, List<ExpenseCategory>>(
  ExpenseCategoriesNotifier.new,
);

class ExpenseCategoriesNotifier
    extends AsyncNotifier<List<ExpenseCategory>> {
  @override
  Future<List<ExpenseCategory>> build() async {
    return _fetchCategories();
  }

  Future<List<ExpenseCategory>> _fetchCategories() async {
    try {
      final repository = ref.read(kalkulasiRepositoryProvider);
      return await repository.getCategories();
    } catch (e, stackTrace) {
      dev.log(
        'Error in ExpenseCategoriesNotifier',
        name: 'KalkulasiProviders',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Refresh categories
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _fetchCategories());
  }
}

// ============================================
// TODAY EXPENSES PROVIDER
// ============================================

final todayExpensesProvider =
    AsyncNotifierProvider<TodayExpensesNotifier, List<DailyExpense>>(
  TodayExpensesNotifier.new,
);

class TodayExpensesNotifier extends AsyncNotifier<List<DailyExpense>> {
  @override
  Future<List<DailyExpense>> build() async {
    return _fetchTodayExpenses();
  }

  Future<List<DailyExpense>> _fetchTodayExpenses() async {
    try {
      final repository = ref.read(kalkulasiRepositoryProvider);
      final today = DateTime.now();
      return await repository.getExpensesByDate(today);
    } catch (e, stackTrace) {
      dev.log(
        'Error in TodayExpensesNotifier',
        name: 'KalkulasiProviders',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Add new expense
  Future<void> addExpense({
    required String categoryId,
    required int amount,
    String? description,
  }) async {
    try {
      final repository = ref.read(kalkulasiRepositoryProvider);
      await repository.addExpense(
        categoryId: categoryId,
        amount: amount,
        description: description,
      );
      
      // Refresh the list
      await refresh();
      
      dev.log(
        'Expense added and list refreshed',
        name: 'TodayExpensesNotifier',
      );
    } catch (e, stackTrace) {
      dev.log(
        'Error adding expense',
        name: 'TodayExpensesNotifier',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Update expense
  Future<void> updateExpense(
    String id, {
    int? amount,
    String? description,
    String? categoryId,
  }) async {
    try {
      final repository = ref.read(kalkulasiRepositoryProvider);
      await repository.updateExpense(
        id,
        amount: amount,
        description: description,
        categoryId: categoryId,
      );
      
      // Refresh the list
      await refresh();
      
      dev.log(
        'Expense updated and list refreshed',
        name: 'TodayExpensesNotifier',
      );
    } catch (e, stackTrace) {
      dev.log(
        'Error updating expense',
        name: 'TodayExpensesNotifier',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Delete expense
  Future<void> deleteExpense(String id) async {
    try {
      final repository = ref.read(kalkulasiRepositoryProvider);
      await repository.deleteExpense(id);
      
      // Refresh the list
      await refresh();
      
      dev.log(
        'Expense deleted and list refreshed',
        name: 'TodayExpensesNotifier',
      );
    } catch (e, stackTrace) {
      dev.log(
        'Error deleting expense',
        name: 'TodayExpensesNotifier',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Refresh expenses
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _fetchTodayExpenses());
  }
}

// ============================================
// DAILY SUMMARY PROVIDER (with date parameter)
// ============================================

final dailySummaryProvider = FutureProvider.family<DailySummary, DateTime>(
  (ref, date) async {
    try {
      final repository = ref.read(kalkulasiRepositoryProvider);
      return await repository.getDailySummary(date);
    } catch (e, stackTrace) {
      dev.log(
        'Error in dailySummaryProvider',
        name: 'KalkulasiProviders',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  },
);
