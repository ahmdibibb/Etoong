import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/transaction.dart';
import '../services/transaction_service.dart';

// Report period enum
enum ReportPeriod { daily, weekly, monthly, custom }

/// Provider for TransactionService — ensures a single, shared instance.
final transactionServiceProvider =
    Provider<TransactionService>((ref) => TransactionService());

// Report filter state
class ReportFilterState {
  final ReportPeriod period;
  final DateTime startDate;
  final DateTime endDate;

  ReportFilterState({
    this.period = ReportPeriod.daily,
    DateTime? startDate,
    DateTime? endDate,
  })  : startDate = startDate ?? DateTime.now(),
        endDate = endDate ?? DateTime.now();

  ReportFilterState copyWith({
    ReportPeriod? period,
    DateTime? startDate,
    DateTime? endDate,
  }) {
    return ReportFilterState(
      period: period ?? this.period,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
    );
  }
}

class ReportFilterNotifier extends Notifier<ReportFilterState> {
  @override
  ReportFilterState build() => ReportFilterState();

  void update(ReportFilterState newState) => state = newState;
}

final reportFilterProvider =
    NotifierProvider<ReportFilterNotifier, ReportFilterState>(
        ReportFilterNotifier.new);

// Report data provider
final reportDataProvider = FutureProvider<ReportData>((ref) async {
  final filter = ref.watch(reportFilterProvider);
  final service = ref.watch(transactionServiceProvider);

  late DateTime start;
  late DateTime end;

  switch (filter.period) {
    case ReportPeriod.daily:
      start = DateTime(filter.endDate.year, filter.endDate.month, filter.endDate.day);
      end = DateTime(filter.endDate.year, filter.endDate.month, filter.endDate.day, 23, 59, 59);
      break;
    case ReportPeriod.weekly:
      final weekEnd = filter.endDate;
      final weekStart = weekEnd.subtract(const Duration(days: 6));
      start = DateTime(weekStart.year, weekStart.month, weekStart.day);
      end = DateTime(weekEnd.year, weekEnd.month, weekEnd.day, 23, 59, 59);
      break;
    case ReportPeriod.monthly:
      start = DateTime(filter.endDate.year, filter.endDate.month, 1);
      final lastDay = DateTime(filter.endDate.year, filter.endDate.month + 1, 0);
      end = DateTime(lastDay.year, lastDay.month, lastDay.day, 23, 59, 59);
      break;
    case ReportPeriod.custom:
      start = DateTime(filter.startDate.year, filter.startDate.month, filter.startDate.day);
      end = DateTime(filter.endDate.year, filter.endDate.month, filter.endDate.day, 23, 59, 59);
      break;
  }

  final transactions = await service.fetchTransactions(
    startDate: start,
    endDate: end,
  );

  return ReportData.fromTransactions(transactions, filter.period, start, end);
});

// Report data model
class ReportData {
  final int totalSales;
  final int totalTransactions;
  final int cashCount;
  final int edcCount;
  final int cashTotal;
  final int edcTotal;
  final List<Transaction> transactions;
  final ReportPeriod period;
  final DateTime startDate;
  final DateTime endDate;

  ReportData({
    required this.totalSales,
    required this.totalTransactions,
    required this.cashCount,
    required this.edcCount,
    required this.cashTotal,
    required this.edcTotal,
    required this.transactions,
    required this.period,
    required this.startDate,
    required this.endDate,
  });

  factory ReportData.fromTransactions(List<Transaction> transactions, ReportPeriod period, DateTime startDate, DateTime endDate) {
    final totalSales =
        transactions.fold(0, (sum, tx) => sum + tx.totalAmount);
    final cashTx = transactions.where((tx) => tx.paymentMethod == 'Tunai' || tx.paymentMethod == 'Cash');
    final edcTx = transactions.where((tx) => tx.paymentMethod != 'Tunai' && tx.paymentMethod != 'Cash');

    return ReportData(
      totalSales: totalSales,
      totalTransactions: transactions.length,
      cashCount: cashTx.length,
      edcCount: edcTx.length,
      cashTotal: cashTx.fold(0, (sum, tx) => sum + tx.totalAmount),
      edcTotal: edcTx.fold(0, (sum, tx) => sum + tx.totalAmount),
      transactions: transactions,
      period: period,
      startDate: startDate,
      endDate: endDate,
    );
  }

  double get cashPercentage =>
      totalTransactions == 0 ? 0 : (cashCount / totalTransactions) * 100;
  double get edcPercentage =>
      totalTransactions == 0 ? 0 : (edcCount / totalTransactions) * 100;
}
