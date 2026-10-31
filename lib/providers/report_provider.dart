import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/transaction.dart';
import 'transaction_provider.dart' show transactionServiceProvider;
import '../config/app_constants.dart';
import '../features/rekap_kas/models/daily_expense.dart';
import '../features/rekap_kas/providers/rekap_kas_providers.dart';
import '../utils/date_range.dart';
import 'auth_epoch_provider.dart';

// Report period enum
enum ReportPeriod { daily, weekly, monthly, custom }

// Report filter state
class ReportFilterState {
  final ReportPeriod period;
  final DateTime startDate;
  final DateTime endDate;

  ReportFilterState({
    this.period = ReportPeriod.daily,
    DateTime? startDate,
    DateTime? endDate,
  }) : startDate = startDate ?? DateRange.nowJakarta(),
       endDate = endDate ?? DateRange.nowJakarta();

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
  ReportFilterState build() {
    ref.watch(authEpochProvider);
    return ReportFilterState();
  }

  void update(ReportFilterState newState) => state = newState;
}

final reportFilterProvider =
    NotifierProvider<ReportFilterNotifier, ReportFilterState>(
      ReportFilterNotifier.new,
    );

// Report data provider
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

final reportDataProvider = FutureProvider<ReportData>((ref) async {
  ref.watch(authEpochProvider);
  final filter = ref.watch(reportFilterProvider);
  final service = ref.watch(transactionServiceProvider);
  final expensesRepo = ref.watch(rekapKasRepositoryProvider);

  final range = resolveReportRange(filter);

  final txFuture = service.fetchTransactions(
    startDate: range.start,
    endDate: range.end,
  );
  final expFuture = expensesRepo.getExpensesInRange(
    startDate: range.start,
    endDate: range.end,
  );

  final transactions = await txFuture;
  final expenses = await expFuture;

  return ReportData.fromTransactions(
    transactions,
    filter.period,
    range.start,
    range.end,
    expenses: expenses,
  );
});

// Report data model
class ReportData {
  final int totalSales;
  final int totalTransactions;
  final int cashCount;
  final int edcCount;
  final int transferCount;
  final int cashTotal;
  final int edcTotal;
  final int transferTotal;
  final List<Transaction> transactions;
  final List<DailyExpense> expenses;
  final int totalExpenses;
  final int operatingResult;
  final ReportPeriod period;
  final DateTime startDate;
  final DateTime endDate;

  ReportData({
    required this.totalSales,
    required this.totalTransactions,
    required this.cashCount,
    required this.edcCount,
    required this.transferCount,
    required this.cashTotal,
    required this.edcTotal,
    required this.transferTotal,
    required this.transactions,
    required this.expenses,
    required this.totalExpenses,
    required this.operatingResult,
    required this.period,
    required this.startDate,
    required this.endDate,
  });

  bool get includesToday =>
      DateRange.containsDay(startDate, endDate, DateRange.nowJakarta());

  factory ReportData.fromTransactions(
    List<Transaction> transactions,
    ReportPeriod period,
    DateTime startDate,
    DateTime endDate, {
    List<DailyExpense> expenses = const [],
  }) {
    final totalSales = transactions.fold(0, (sum, tx) => sum + tx.totalAmount);
    final totalExpenses = expenses.fold(
      0,
      (sum, expense) => sum + expense.amount,
    );

    final cashTx = transactions.where(
      (tx) => PaymentMethods.isCash(tx.paymentMethod),
    );
    final edcTx = transactions.where(
      (tx) => PaymentMethods.isEdc(tx.paymentMethod),
    );
    final transferTx = transactions.where(
      (tx) => PaymentMethods.isTransfer(tx.paymentMethod),
    );

    return ReportData(
      totalSales: totalSales,
      totalTransactions: transactions.length,
      cashCount: cashTx.length,
      edcCount: edcTx.length,
      transferCount: transferTx.length,
      cashTotal: cashTx.fold(0, (sum, tx) => sum + tx.totalAmount),
      edcTotal: edcTx.fold(0, (sum, tx) => sum + tx.totalAmount),
      transferTotal: transferTx.fold(0, (sum, tx) => sum + tx.totalAmount),
      transactions: transactions,
      expenses: expenses,
      totalExpenses: totalExpenses,
      operatingResult: totalSales - totalExpenses,
      period: period,
      startDate: startDate,
      endDate: endDate,
    );
  }

  double get cashPercentage =>
      totalSales == 0 ? 0 : (cashTotal / totalSales) * 100;
  double get edcPercentage =>
      totalSales == 0 ? 0 : (edcTotal / totalSales) * 100;
  double get transferPercentage =>
      totalSales == 0 ? 0 : (transferTotal / totalSales) * 100;

  /// Total quantity of all products sold across all transactions.
  ///
  /// Dihitung sekali saat pertama dibaca (bukan setiap akses) karena dipakai
  /// di beberapa widget dan di PDF dalam satu layar.
  late final int totalProductsSold = transactions.fold(
    0,
    (sum, tx) => sum + tx.items.fold(0, (s, item) => s + item.quantity),
  );

  /// Aggregates product sales from all transaction items, sorted by qty desc.
  ///
  /// Sama seperti [totalProductsSold]: agregasi O(n·m) ini di-cache supaya
  /// rebuild widget tidak menghitung ulang seluruh item transaksi.
  late final List<ProductSalesSummary> productSales = _aggregateProductSales();

  List<ProductSalesSummary> _aggregateProductSales() {
    final Map<String, List<int>> agg = {};
    for (final tx in transactions) {
      for (final item in tx.items) {
        final existing = agg[item.productName];
        if (existing != null) {
          existing[0] += item.quantity;
          existing[1] += item.subtotal;
        } else {
          agg[item.productName] = [item.quantity, item.subtotal];
        }
      }
    }
    final result = agg.entries
        .map(
          (e) => ProductSalesSummary(
            productName: e.key,
            totalQuantity: e.value[0],
            totalRevenue: e.value[1],
          ),
        )
        .toList();
    result.sort((a, b) => b.totalQuantity.compareTo(a.totalQuantity));
    return result;
  }
}

/// Summary of a single product's sales within a report period
class ProductSalesSummary {
  final String productName;
  final int totalQuantity;
  final int totalRevenue;

  const ProductSalesSummary({
    required this.productName,
    required this.totalQuantity,
    required this.totalRevenue,
  });
}
