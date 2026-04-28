import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/transaction.dart';
// Import shared transactionServiceProvider dari transaction_provider
import 'transaction_provider.dart' show transactionServiceProvider;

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
  final int transferCount;
  final int cashTotal;
  final int edcTotal;
  final int transferTotal;
  final List<Transaction> transactions;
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
    required this.period,
    required this.startDate,
    required this.endDate,
  });

  factory ReportData.fromTransactions(List<Transaction> transactions, ReportPeriod period, DateTime startDate, DateTime endDate) {
    final totalSales = transactions.fold(0, (sum, tx) => sum + tx.totalAmount);

    // Klasifikasi berdasarkan nilai DB: 'Cash', 'EDC', 'Transfer'
    final cashTx = transactions.where((tx) {
      final m = tx.paymentMethod.toLowerCase();
      return m == 'cash' || m == 'tunai';
    });
    final edcTx = transactions.where((tx) {
      return tx.paymentMethod.toLowerCase() == 'edc';
    });
    final transferTx = transactions.where((tx) {
      return tx.paymentMethod.toLowerCase() == 'transfer';
    });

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
      period: period,
      startDate: startDate,
      endDate: endDate,
    );
  }

  double get cashPercentage =>
      totalTransactions == 0 ? 0 : (cashCount / totalTransactions) * 100;
  double get edcPercentage =>
      totalTransactions == 0 ? 0 : (edcCount / totalTransactions) * 100;
  double get transferPercentage =>
      totalTransactions == 0 ? 0 : (transferCount / totalTransactions) * 100;

  /// Total quantity of all products sold across all transactions
  int get totalProductsSold {
    return transactions.fold(0, (sum, tx) =>
      sum + tx.items.fold(0, (s, item) => s + item.quantity));
  }

  /// Aggregates product sales from all transaction items, sorted by qty desc
  List<ProductSalesSummary> get productSales {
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
    final result = agg.entries.map((e) => ProductSalesSummary(
      productName: e.key,
      totalQuantity: e.value[0],
      totalRevenue: e.value[1],
    )).toList();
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
