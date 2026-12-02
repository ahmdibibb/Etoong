import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/cash_shift/models/cash_shift_report.dart';
import '../../../features/cash_shift/providers/cash_shift_providers.dart';
import '../../../models/financial_report.dart';
import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/report_provider.dart';
import '../../../providers/settings_provider.dart';

final reportActiveOutletIdProvider = Provider<String?>((ref) {
  return ref.watch(
        branchesProvider.select(
          (value) => value.asData?.value
              .where((branch) => branch.isCurrent)
              .firstOrNull
              ?.id,
        ),
      ) ??
      ref.watch(settingsProvider.select((value) => value.storeId));
});

final _queryProvider = Provider((ref) {
  final filter = ref.watch(reportFilterProvider);
  final storeId = filter.scope == ReportScope.organization
      ? filter.storeId
      : ref.watch(reportActiveOutletIdProvider);
  final range = resolveReportRange(filter);
  return (
    storeId: storeId,
    range: range,
    needsOutlet: filter.scope == ReportScope.store,
  );
});

typedef ShiftReportPage = ({
  List<CashShiftReport> rows,
  bool hasMore,
  bool loadingMore,
  bool loadMoreError,
});

final reportShiftProvider =
    AsyncNotifierProvider.autoDispose<ReportShiftNotifier, ShiftReportPage>(
      ReportShiftNotifier.new,
    );

class ReportShiftNotifier extends AsyncNotifier<ShiftReportPage> {
  static const _pageSize = 30;
  int _generation = 0;

  @override
  Future<ShiftReportPage> build() async {
    _generation++;
    ref.watch(authEpochProvider);
    final query = ref.watch(_queryProvider);
    final repository = ref.watch(cashShiftRepositoryProvider);
    final empty =
        query.needsOutlet && (query.storeId == null || query.storeId!.isEmpty);
    final rows = empty
        ? <CashShiftReport>[]
        : await repository.fetchShiftReports(
            storeIds: query.storeId == null ? null : [query.storeId!],
            start: query.range.start,
            end: query.range.end,
            limit: _pageSize,
          );
    return (
      rows: rows,
      hasMore: rows.length == _pageSize,
      loadingMore: false,
      loadMoreError: false,
    );
  }

  Future<void> loadMore() async {
    final previous = state.asData?.value;
    if (previous == null || !previous.hasMore || previous.loadingMore) return;
    final generation = _generation;
    final query = ref.read(_queryProvider);
    state = AsyncData((
      rows: previous.rows,
      hasMore: true,
      loadingMore: true,
      loadMoreError: false,
    ));
    try {
      final next = await ref
          .read(cashShiftRepositoryProvider)
          .fetchShiftReports(
            storeIds: query.storeId == null ? null : [query.storeId!],
            start: query.range.start,
            end: query.range.end,
            before: previous.rows.last,
            limit: _pageSize,
          );
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData((
        rows: [...previous.rows, ...next],
        hasMore: next.length == _pageSize,
        loadingMore: false,
        loadMoreError: false,
      ));
    } catch (_) {
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData((
        rows: previous.rows,
        hasMore: true,
        loadingMore: false,
        loadMoreError: true,
      ));
    }
  }
}
