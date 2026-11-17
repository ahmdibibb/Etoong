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

  /// Buat kategori pengeluaran baru untuk toko aktif lewat RPC berizin.
  Future<ExpenseCategory> createCategory({
    required String name,
    String? icon,
  }) async {
    try {
      final response = await _supabase.rpc(
        'create_expense_category_v1',
        params: {'p_name': name, 'p_icon': icon},
      );

      return ExpenseCategory.fromJson(
        Map<String, dynamic>.from(response as Map),
      );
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
      await _supabase.rpc(
        'delete_expense_category_v1',
        params: {'p_category_id': id},
      );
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

  /// Catat pengeluaran lewat RPC server.
  ///
  /// Server memutuskan sumber dana (`drawer`/`non_drawer`), memilih shift bila
  /// sumbernya laci, dan membuat kas keluar otomatis. Kunci idempotensi dibuat
  /// sekali per isian form supaya kiriman ulang tidak menggandakan pengeluaran.
  Future<Map<String, dynamic>> addExpense({
    required String categoryId,
    required int amount,
    String? description,
    required String fundSource,
    String? fundSourceNote,
    required String idempotencyKey,
  }) async {
    try {
      final response = await _supabase.rpc(
        'record_expense_v1',
        params: {
          'p_category_id': categoryId,
          'p_amount': amount,
          'p_description': description,
          'p_fund_source': fundSource,
          'p_fund_source_note': fundSourceNote,
          'p_idempotency_key': idempotencyKey,
        },
      );

      AppLogger.info('Expense recorded', tag: 'RekapKasRepository');

      return Map<String, dynamic>.from(response as Map);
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

      await _supabase.rpc('delete_expense_v1', params: {'p_expense_id': id});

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

  /// Pesan server apa adanya untuk SnackBar.
  ///
  /// Pemetaan pesan terpusat menyusul di PK-07; untuk sekarang hanya membuang
  /// pembungkus `PostgrestException(...)` agar pesan penolakan server terbaca.
  static String serverMessage(
    Object error, {
    String? permissionDenied,
    String? notFound,
  }) {
    final text = error.toString();
    final match = RegExp(r'message: ([^,\n]+)').firstMatch(text);
    final message =
        match?.group(1)?.trim() ?? text.replaceFirst('Exception: ', '');

    if (text.contains('0A000')) {
      return 'Perbarui aplikasi untuk melanjutkan.';
    }
    if (text.contains('42501') && permissionDenied != null) {
      return permissionDenied;
    }
    if (text.contains('P0002') && notFound != null) {
      return notFound;
    }
    return message;
  }

  // ============================================
  // DAILY SUMMARY
  // ============================================

  /// Ringkasan satu hari.
  ///
  /// Angka dihitung server lewat `get_financial_day_summary` — RPC yang sama
  /// dengan laporan dan Excel — sehingga diskon, pajak, void, dan pengeluaran
  /// tidak lagi di-`fold` di perangkat dan tidak ada `totalDiscount: 0`
  /// hardcode.
  Future<DailySummary> getDailySummary(DateTime date) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('User not authenticated');

      final response = await _supabase.rpc(
        'get_financial_day_summary',
        params: {'p_date': DateRange.toDateString(date)},
      );

      return DailySummary.fromFinancialDayJson(
        Map<String, dynamic>.from(response as Map),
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
