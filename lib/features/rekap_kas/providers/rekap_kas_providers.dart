import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../utils/app_logger.dart';

import '../../../utils/date_range.dart';

import '../models/expense_category.dart';
import '../models/daily_summary.dart';
import '../repositories/rekap_kas_repository.dart';
import '../../../providers/auth_epoch_provider.dart';

// ============================================
// REPOSITORY PROVIDER
// ============================================

final rekapKasRepositoryProvider = Provider<RekapKasRepository>((ref) {
  return RekapKasRepository();
});


// ============================================
// SELECTED DATE PROVIDER (Notifier-based for Riverpod 3.x)
// ============================================

class SelectedDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    ref.watch(authEpochProvider);
    return DateRange.nowJakarta();
  }

  void select(DateTime date) => state = date;

  void goToToday() => state = DateRange.nowJakarta();
}

final selectedDateProvider = NotifierProvider<SelectedDateNotifier, DateTime>(
  SelectedDateNotifier.new,
);

// ============================================
// EXPENSE CATEGORIES PROVIDER
// ============================================

final expenseCategoriesProvider =
    AsyncNotifierProvider<ExpenseCategoriesNotifier, List<ExpenseCategory>>(
      ExpenseCategoriesNotifier.new,
    );

class ExpenseCategoriesNotifier extends AsyncNotifier<List<ExpenseCategory>> {
  @override
  Future<List<ExpenseCategory>> build() async {
    ref.watch(authEpochProvider);
    return _fetchCategories();
  }

  Future<List<ExpenseCategory>> _fetchCategories() async {
    try {
      final repository = ref.read(rekapKasRepositoryProvider);
      return await repository.getCategories();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error in ExpenseCategoriesNotifier',
        tag: 'RekapKasProviders',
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
// DAILY SUMMARY PROVIDER (per tanggal, using FutureProvider.family)
// ============================================

final dailySummaryProvider = FutureProvider.family<DailySummary, DateTime>((
  ref,
  date,
) async {
  ref.watch(authEpochProvider);
  try {
    final repository = ref.read(rekapKasRepositoryProvider);
    return await repository.getDailySummary(date);
  } catch (e, stackTrace) {
    AppLogger.error(
      'Error in dailySummaryProvider',
      tag: 'RekapKasProviders',
      error: e,
      stackTrace: stackTrace,
    );
    rethrow;
  }
});

// ============================================
// RECENT SUMMARIES PROVIDER (untuk riwayat)
// ============================================

final recentSummariesProvider = FutureProvider.family<List<DailySummary>, int>((
  ref,
  days,
) async {
  ref.watch(authEpochProvider);
  try {
    final repository = ref.read(rekapKasRepositoryProvider);
    return await repository.getRecentSummaries(days: days);
  } catch (e, stackTrace) {
    AppLogger.error(
      'Error in recentSummariesProvider',
      tag: 'RekapKasProviders',
      error: e,
      stackTrace: stackTrace,
    );
    rethrow;
  }
});

// ============================================
// TODAY SUMMARY PROVIDER (Shortcut)
// ============================================

final todaySummaryProvider = Provider<AsyncValue<DailySummary>>((ref) {
  final now = DateRange.nowJakarta();
  final today = DateTime(now.year, now.month, now.day);
  return ref.watch(dailySummaryProvider(today));
});
