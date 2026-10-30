import '../../../utils/app_logger.dart';
import '../../../config/supabase_config.dart';
import '../../../config/supabase_tables.dart';
import '../../../utils/date_range.dart';
import '../models/expense_category.dart';
import '../models/daily_expense.dart';
import '../models/daily_summary.dart';

class RekapKasRepository {
  final _supabase = SupabaseConfig.client;

  // ============================================
  // HELPERS
  // ============================================

  /// Validasi: hanya hari ini yang boleh diedit
  bool _isToday(DateTime date) => DateRange.isToday(date);

  // ============================================
  // EXPENSE CATEGORIES
  // ============================================

  /// Get all expense categories of the current store.
  ///
  /// Tidak perlu filter tambahan: RLS `expense_categories` membatasi
  /// `store_id = current_store_id()`, jadi kategori toko lain tidak terlihat.
  Future<List<ExpenseCategory>> getCategories() async {
    try {
      final response = await _supabase
          .from(SupaTables.expenseCategories)
          .select('id, name, icon, is_default, store_id')
          .order('is_default', ascending: false)
          .order('name');

      return (response as List)
          .map((json) => ExpenseCategory.fromJson(json))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error getting categories',
        tag: 'RekapKasRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Buat kategori pengeluaran baru untuk toko aktif.
  /// `store_id` diisi otomatis oleh trigger DB.
  Future<ExpenseCategory> createCategory({
    required String name,
    String? icon,
  }) async {
    try {
      final response = await _supabase
          .from(SupaTables.expenseCategories)
          .insert({'name': name, 'icon': icon, 'is_default': false})
          .select('id, name, icon, is_default, store_id')
          .single();

      return ExpenseCategory.fromJson(response);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error creating category',
        tag: 'RekapKasRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Hapus kategori. Gagal (FK RESTRICT) bila masih dipakai pengeluaran.
  Future<void> deleteCategory(String id) async {
    try {
      await _supabase
          .from(SupaTables.expenseCategories)
          .delete()
          .eq('id', id);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error deleting category',
        tag: 'RekapKasRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // ============================================
  // DAILY EXPENSES
  // ============================================

  /// Add new expense — HANYA untuk hari ini
  Future<DailyExpense> addExpense({
    required String categoryId,
    required int amount,
    String? description,
  }) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('User not authenticated');

      final data = {
        'expense_date': DateRange.toDateString(DateRange.nowJakarta()),
        'category_id': categoryId,
        'amount': amount,
        'description': description,
      };
      // `store_id` & `created_by` TIDAK dikirim dari client — trigger
      // `set_daily_expense_store_id` mengisinya dari current_store_id()
      // dan auth.uid() sehingga data selalu terikat ke toko yang benar.

      final response = await _supabase
          .from(SupaTables.dailyExpenses)
          .insert(data)
          .select('*, ${SupaTables.expenseCategories}(*)')
          .single();

      AppLogger.info('Expense added successfully', tag: 'RekapKasRepository');

      return DailyExpense.fromJson(response);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error adding expense',
        tag: 'RekapKasRepository',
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

      final dateStr = DateRange.toDateString(date);

      final response = await _supabase
          .from(SupaTables.dailyExpenses)
          .select('*, ${SupaTables.expenseCategories}(*)')
          .eq('expense_date', dateStr)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => DailyExpense.fromJson(json))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error getting expenses by date',
        tag: 'RekapKasRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Get expenses whose local calendar date falls in `[startDate, endDate]`.
  Future<List<DailyExpense>> getExpensesInRange({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('User not authenticated');

      final startStr = DateRange.toDateString(startDate);
      final endStr = DateRange.toDateString(endDate);

      final response = await _supabase
          .from(SupaTables.dailyExpenses)
          .select('*, ${SupaTables.expenseCategories}(*)')
          .gte('expense_date', startStr)
          .lte('expense_date', endStr)
          .order('expense_date', ascending: false)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => DailyExpense.fromJson(json))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error getting expenses in range',
        tag: 'RekapKasRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Delete expense — HANYA jika expenseDate == today
  Future<void> deleteExpense(String id, DateTime expenseDate) async {
    try {
      if (!_isToday(expenseDate)) {
        throw Exception('Hanya pengeluaran hari ini yang bisa dihapus');
      }

      await _supabase.from(SupaTables.dailyExpenses).delete().eq('id', id);

      AppLogger.info('Expense deleted successfully', tag: 'RekapKasRepository');
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error deleting expense',
        tag: 'RekapKasRepository',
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

      final startOfDay = DateRange.startOfDay(date);
      final endOfDay = DateRange.startOfNextDay(date);

      // Query transactions (income) and expenses separately
      final transactionsResponse = await _supabase
          .from(SupaTables.transactions)
          .select('subtotal, tax_amount, total_amount, status')
          .eq('status', 'completed') // Hanya hitung transaksi completed
          .gte('created_at', startOfDay.toUtc().toIso8601String())
          .lt('created_at', endOfDay.toUtc().toIso8601String());

      final expenses = await getExpensesByDate(date);

      // Calculate income (subtotal, tanpa pajak)
      final totalIncome = transactionsResponse.fold<int>(
        0,
        (sum, row) =>
            sum + ((row['subtotal'] ?? row['total_amount']) as num).toInt(),
      );

      // Calculate tax
      final totalTax = transactionsResponse.fold<int>(
        0,
        (sum, row) => sum + ((row['tax_amount'] ?? 0) as num).toInt(),
      );

      // Calculate gross total
      final grossTotal = transactionsResponse.fold<int>(
        0,
        (sum, row) => sum + (row['total_amount'] as num).toInt(),
      );

      final transactionCount = transactionsResponse.length;

      // Calculate total expenses
      final totalExpenses = expenses.fold<int>(
        0,
        (sum, expense) => sum + expense.amount,
      );

      // Calculate net profit (income tanpa pajak - expenses)
      final netProfit = totalIncome - totalExpenses;

      AppLogger.debug(
        'Daily summary: Income=$totalIncome, Discount=0, Tax=$totalTax, Gross=$grossTotal, Expenses=$totalExpenses, Net=$netProfit',
        tag: 'RekapKasRepository',
      );

      return DailySummary(
        date: startOfDay,
        totalIncome: totalIncome,
        totalDiscount: 0,
        totalTax: totalTax,
        grossIncome: grossTotal,
        totalExpenses: totalExpenses,
        netProfit: netProfit,
        transactionCount: transactionCount,
        expenses: expenses,
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error getting daily summary',
        tag: 'RekapKasRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Last N days of income/expense totals in a single SQL RPC.
  Future<List<DailySummary>> getRecentSummaries({int days = 7}) async {
    try {
      final response = await _supabase.rpc(
        'get_daily_summaries',
        params: {'p_days': days},
      );

      final rows = response as List;
      return rows
          .map(
            (row) => DailySummary.fromAggregateJson(
              Map<String, dynamic>.from(row as Map),
            ),
          )
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error getting recent summaries',
        tag: 'RekapKasRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}
