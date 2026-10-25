import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/transaction.dart';
import '../services/transaction_service.dart';

final transactionServiceProvider = Provider<TransactionService>(
  (ref) => TransactionService(),
);

// Lightweight today stats (count + total only, no items join)
final todayStatsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final service = ref.watch(transactionServiceProvider);
  return service.getTodayStats();
});

// Lightweight recent transactions (last 10, no items join)
final recentTransactionsProvider = FutureProvider<List<Transaction>>((
  ref,
) async {
  final service = ref.watch(transactionServiceProvider);
  // Fetch with items so detail sheet can show order details
  return service.fetchTodayTransactions();
});

// Today's transactions provider (full data - used only when needed)
final todayTransactionsProvider = FutureProvider<List<Transaction>>((
  ref,
) async {
  final service = ref.watch(transactionServiceProvider);
  return service.fetchTodayTransactions();
});

// Daily sales (last 7 days) provider
final dailySalesProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  final service = ref.watch(transactionServiceProvider);
  return service.getDailySalesSummary();
});

// Today's total sales (derived from lightweight stats)
final todayTotalSalesProvider = Provider<int>((ref) {
  final statsAsync = ref.watch(todayStatsProvider);
  return statsAsync.when(
    data: (stats) => stats['total'] as int,
    loading: () => 0,
    error: (_, _) => 0,
  );
});

// All transactions with filter
class TransactionFilterState {
  final DateTime? startDate;
  final DateTime? endDate;
  final String? paymentMethod;

  const TransactionFilterState({
    this.startDate,
    this.endDate,
    this.paymentMethod,
  });

  TransactionFilterState copyWith({
    DateTime? startDate,
    DateTime? endDate,
    String? paymentMethod,
    bool clearStartDate = false,
    bool clearEndDate = false,
    bool clearPaymentMethod = false,
  }) {
    return TransactionFilterState(
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      paymentMethod: clearPaymentMethod
          ? null
          : (paymentMethod ?? this.paymentMethod),
    );
  }
}

class TransactionFilterNotifier extends Notifier<TransactionFilterState> {
  @override
  TransactionFilterState build() => const TransactionFilterState();

  void update(TransactionFilterState newState) => state = newState;
}

final transactionFilterProvider =
    NotifierProvider<TransactionFilterNotifier, TransactionFilterState>(
      TransactionFilterNotifier.new,
    );

final filteredTransactionsProvider = FutureProvider<List<Transaction>>((
  ref,
) async {
  final service = ref.watch(transactionServiceProvider);
  final filter = ref.watch(transactionFilterProvider);

  return service.fetchTransactions(
    startDate: filter.startDate,
    endDate: filter.endDate,
    paymentMethod: filter.paymentMethod,
  );
});
