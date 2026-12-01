import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/devices/providers/device_providers.dart';
import '../models/financial_report.dart';
import '../models/transaction.dart';
import '../services/financial_report_service.dart';
import 'auth_epoch_provider.dart';
import 'rbac_provider.dart';
import 'transaction_provider.dart' show transactionServiceProvider;
import 'workspace_provider.dart';
import '../models/report_filter.dart';

export '../models/report_filter.dart';

class ReportFilterNotifier extends Notifier<ReportFilterState> {
  @override
  ReportFilterState build() {
    ref.watch(authEpochProvider);
    final workspace = resolveEffectiveWorkspace(
      role: ref.watch(currentRoleProvider),
      cashierMode: ref.watch(cashierModeProvider),
      readWorkspace: () => ref.watch(workspaceProvider),
    );
    return ReportFilterState(
      scope: workspace == OwnerWorkspace.pusat
          ? ReportScope.organization
          : ReportScope.store,
    );
  }

  void update(ReportFilterState newState) => state = newState;

  /// Kembalikan filter dimensi (cabang/register/shift/metode) ke default,
  /// tanpa mengubah periode yang sedang dipilih.
  void resetDimensions() {
    final workspace = resolveEffectiveWorkspace(
      role: ref.read(currentRoleProvider),
      cashierMode: ref.read(cashierModeProvider),
      readWorkspace: () => ref.read(workspaceProvider),
    );
    state = ReportFilterState(
      period: state.period,
      startDate: state.startDate,
      endDate: state.endDate,
      scope: workspace == OwnerWorkspace.pusat
          ? ReportScope.organization
          : ReportScope.store,
    );
  }
}

final reportFilterProvider =
    NotifierProvider<ReportFilterNotifier, ReportFilterState>(
      ReportFilterNotifier.new,
    );

final financialReportServiceProvider = Provider<FinancialReportService>(
  (ref) => FinancialReportService(),
);

/// Laporan keuangan server-authoritative untuk filter aktif.
final reportDataProvider = FutureProvider<FinancialReport>((ref) async {
  ref.watch(authEpochProvider);
  final filter = ref.watch(reportFilterProvider);
  final range = resolveReportRange(filter);
  return ref
      .watch(financialReportServiceProvider)
      .fetchReport(
        start: range.start,
        end: range.end,
        scope: filter.scope,
        storeId: filter.storeId,
        registerId: filter.registerId,
        shiftId: filter.shiftId,
        paymentMethod: filter.paymentMethod,
      );
});

/// Daftar transaksi untuk bagian "Riwayat Transaksi".
///
/// Hanya untuk tampilan detail: angka uang tetap dari [reportDataProvider].
/// RLS `transactions` membatasi ke cabang aktif, jadi daftar ini tidak
/// dipakai saat scope organisasi (bisa menyesatkan bila sebagian cabang tidak
/// terbaca).
final reportTransactionsProvider = FutureProvider<List<Transaction>>((
  ref,
) async {
  ref.watch(authEpochProvider);
  final filter = ref.watch(reportFilterProvider);
  if (filter.scope == ReportScope.organization) return const [];
  final range = resolveReportRange(filter);
  final service = ref.watch(transactionServiceProvider);

  final transactions = await service.fetchTransactions(
    startDate: range.start,
    endDate: range.end,
    paymentMethod: filter.paymentMethod,
  );

  if (filter.registerId == null && filter.shiftId == null) return transactions;

  return transactions
      .where(
        (tx) =>
            (filter.registerId == null || tx.registerId == filter.registerId) &&
            (filter.shiftId == null || tx.shiftId == filter.shiftId),
      )
      .toList(growable: false);
});
