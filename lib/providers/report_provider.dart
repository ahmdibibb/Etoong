import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/financial_report.dart';
import '../models/transaction.dart';
import '../services/financial_report_service.dart';
import '../utils/date_range.dart';
import 'auth_epoch_provider.dart';
import 'transaction_provider.dart' show transactionServiceProvider;

// Report period enum
enum ReportPeriod { daily, weekly, monthly, custom }

/// Filter laporan. Angka uang TIDAK dihitung dari state ini di perangkat:
/// semua nilai dikirim ke RPC `get_financial_report` dan hasilnya dipakai apa
/// adanya, sehingga layar, PDF, dan Excel memakai definisi angka yang sama.
class ReportFilterState {
  ReportFilterState({
    this.period = ReportPeriod.daily,
    DateTime? startDate,
    DateTime? endDate,
    this.scope = ReportScope.store,
    this.storeId,
    this.registerId,
    this.shiftId,
    this.paymentMethod,
  }) : startDate = startDate ?? DateRange.nowJakarta(),
       endDate = endDate ?? DateRange.nowJakarta();

  final ReportPeriod period;
  final DateTime startDate;
  final DateTime endDate;
  final ReportScope scope;

  /// Filter satu cabang di dalam scope. `null` = cabang aktif / semua cabang
  /// pada scope organisasi.
  final String? storeId;

  /// Filter register. `null` = semua register.
  final String? registerId;

  /// Filter shift. `null` = semua shift.
  final String? shiftId;

  /// Metode bayar (nilai DB: `Cash`/`EDC`/`Transfer`). `null` = semua.
  final String? paymentMethod;

  /// Apakah ada filter register/shift aktif. Saat aktif, laporan memuat
  /// pengeluaran yang dicatat pada register/shift itu. Pengeluaran lama sebelum
  /// M2D yang belum memiliki atribusi shift tidak ikut.
  bool get hasOperationalFilter => registerId != null || shiftId != null;

  bool get hasAnyDimensionFilter =>
      scope != ReportScope.store ||
      storeId != null ||
      registerId != null ||
      shiftId != null ||
      paymentMethod != null;

  ReportFilterState copyWith({
    ReportPeriod? period,
    DateTime? startDate,
    DateTime? endDate,
    ReportScope? scope,
    String? storeId,
    String? registerId,
    String? shiftId,
    String? paymentMethod,
    bool clearStoreId = false,
    bool clearRegisterId = false,
    bool clearShiftId = false,
    bool clearPaymentMethod = false,
  }) {
    return ReportFilterState(
      period: period ?? this.period,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      scope: scope ?? this.scope,
      storeId: clearStoreId ? null : (storeId ?? this.storeId),
      registerId: clearRegisterId ? null : (registerId ?? this.registerId),
      shiftId: clearShiftId ? null : (shiftId ?? this.shiftId),
      paymentMethod: clearPaymentMethod
          ? null
          : (paymentMethod ?? this.paymentMethod),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ReportFilterState &&
        other.period == period &&
        other.startDate == startDate &&
        other.endDate == endDate &&
        other.scope == scope &&
        other.storeId == storeId &&
        other.registerId == registerId &&
        other.shiftId == shiftId &&
        other.paymentMethod == paymentMethod;
  }

  @override
  int get hashCode => Object.hash(
    period,
    startDate,
    endDate,
    scope,
    storeId,
    registerId,
    shiftId,
    paymentMethod,
  );
}

class ReportFilterNotifier extends Notifier<ReportFilterState> {
  @override
  ReportFilterState build() {
    ref.watch(authEpochProvider);
    return ReportFilterState();
  }

  void update(ReportFilterState newState) => state = newState;

  /// Kembalikan filter dimensi (cabang/register/shift/metode) ke default,
  /// tanpa mengubah periode yang sedang dipilih.
  void resetDimensions() {
    state = ReportFilterState(
      period: state.period,
      startDate: state.startDate,
      endDate: state.endDate,
    );
  }
}

final reportFilterProvider =
    NotifierProvider<ReportFilterNotifier, ReportFilterState>(
      ReportFilterNotifier.new,
    );

/// Rentang tanggal kalender Asia/Jakarta untuk filter periode.
({DateTime start, DateTime end}) resolveReportRange(ReportFilterState filter) {
  switch (filter.period) {
    case ReportPeriod.daily:
      final day = DateRange.startOfDay(filter.endDate);
      return (start: day, end: day);
    case ReportPeriod.weekly:
      final weekEnd = DateRange.startOfDay(filter.endDate);
      final weekStart = weekEnd.subtract(const Duration(days: 6));
      return (start: weekStart, end: weekEnd);
    case ReportPeriod.monthly:
      final monthEnd = DateRange.startOfDay(filter.endDate);
      final start = DateTime(monthEnd.year, monthEnd.month, 1);
      final lastDay = DateTime(monthEnd.year, monthEnd.month + 1, 0);
      return (start: start, end: lastDay);
    case ReportPeriod.custom:
      return (
        start: DateRange.startOfDay(filter.startDate),
        end: DateRange.startOfDay(filter.endDate),
      );
  }
}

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
