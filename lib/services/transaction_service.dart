import '../config/supabase_config.dart';
import '../config/supabase_tables.dart';
import '../models/transaction.dart';
import '../utils/app_logger.dart';

class TransactionService {
  final _client = SupabaseConfig.client;

  /// Create a transaction with its items **atomically** via Supabase RPC.
  /// If the RPC function is not deployed yet, falls back to non-atomic insert.
  Future<Transaction> createTransaction({
    required String invoiceNumber,
    required int totalAmount,
    required String paymentMethod,
    required String cashierId,
    required List<Map<String, dynamic>> items,
  }) async {
    try {
      return await _createTransactionAtomic(
        invoiceNumber: invoiceNumber,
        totalAmount: totalAmount,
        paymentMethod: paymentMethod,
        cashierId: cashierId,
        items: items,
      );
    } catch (e) {
      // If RPC doesn't exist yet (not deployed), fall back to legacy approach
      if (e.toString().contains('function') && e.toString().contains('does not exist')) {
        AppLogger.warning('RPC create_transaction_with_items not found — using legacy fallback');
        return await _createTransactionLegacy(
          invoiceNumber: invoiceNumber,
          totalAmount: totalAmount,
          paymentMethod: paymentMethod,
          cashierId: cashierId,
          items: items,
        );
      }
      rethrow;
    }
  }

  /// Atomic: single RPC call wraps everything in a DB transaction.
  Future<Transaction> _createTransactionAtomic({
    required String invoiceNumber,
    required int totalAmount,
    required String paymentMethod,
    required String cashierId,
    required List<Map<String, dynamic>> items,
  }) async {
    final result = await _client.rpc(
      'create_transaction_with_items',
      params: {
        'p_invoice_number': invoiceNumber,
        'p_total_amount': totalAmount,
        'p_payment_method': paymentMethod,
        'p_cashier_id': cashierId,
        'p_items': items,
      },
    );

    return Transaction.fromJson(result as Map<String, dynamic>);
  }

  /// Legacy fallback: 2 separate queries (non-atomic).
  /// Only used when the RPC function hasn't been deployed yet.
  Future<Transaction> _createTransactionLegacy({
    required String invoiceNumber,
    required int totalAmount,
    required String paymentMethod,
    required String cashierId,
    required List<Map<String, dynamic>> items,
  }) async {
    final txResponse = await _client
        .from(SupaTables.transactions)
        .insert({
          'invoice_number': invoiceNumber,
          'total_amount': totalAmount,
          'payment_method': paymentMethod,
          'cashier_id': cashierId,
        })
        .select()
        .single();

    final transactionId = txResponse['id'] as String;

    final itemsWithTxId = items.map((item) {
      return {
        ...item,
        'transaction_id': transactionId,
      };
    }).toList();

    await _client.from(SupaTables.transactionItems).insert(itemsWithTxId);

    return await fetchTransactionById(transactionId);
  }

  /// Fetch a single transaction with its items
  Future<Transaction> fetchTransactionById(String id) async {
    final response = await _client
        .from(SupaTables.transactions)
        .select('*, ${SupaTables.transactionItems}(*)')
        .eq('id', id)
        .single();
    return Transaction.fromJson(response);
  }

  /// Fetch transactions within a date range
  Future<List<Transaction>> fetchTransactions({
    DateTime? startDate,
    DateTime? endDate,
    String? paymentMethod,
  }) async {
    var query = _client
        .from(SupaTables.transactions)
        .select('*, ${SupaTables.transactionItems}(*)');

    if (startDate != null) {
      query = query.gte('created_at', startDate.toUtc().toIso8601String());
    }
    if (endDate != null) {
      final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
      query = query.lte('created_at', endOfDay.toUtc().toIso8601String());
    }
    if (paymentMethod != null && paymentMethod.isNotEmpty) {
      query = query.eq('payment_method', paymentMethod);
    }

    final response = await query.order('created_at', ascending: false);

    return (response as List)
        .map((json) => Transaction.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  /// Fetch today's transactions (full data with items for receipt/detail)
  Future<List<Transaction>> fetchTodayTransactions() async {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);
    return fetchTransactions(startDate: startOfDay, endDate: now);
  }

  /// Lightweight: get today's transaction count and total (no items join)
  Future<Map<String, dynamic>> getTodayStats() async {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);

    final response = await _client
        .from(SupaTables.transactions)
        .select('total_amount, payment_method')
        .gte('created_at', startOfDay.toUtc().toIso8601String())
        .lte('created_at', now.toUtc().toIso8601String());

    final data = response as List;
    final total = data.fold<int>(0, (sum, tx) => sum + (tx['total_amount'] as num).toInt());
    return {
      'count': data.length,
      'total': total,
    };
  }

  /// Lightweight: fetch today's transactions without items (for list display)
  Future<List<Transaction>> fetchTodayTransactionsLight() async {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);

    final response = await _client
        .from(SupaTables.transactions)
        .select('id, invoice_number, total_amount, payment_method, cashier_id, created_at')
        .gte('created_at', startOfDay.toUtc().toIso8601String())
        .lte('created_at', now.toUtc().toIso8601String())
        .order('created_at', ascending: false)
        .limit(10);

    return (response as List)
        .map((json) => Transaction.fromJson({
              ...json as Map<String, dynamic>,
              'transaction_items': [],
            }))
        .toList();
  }

  /// Get daily sales summary for chart (last 7 days)
  Future<List<Map<String, dynamic>>> getDailySalesSummary() async {
    final now = DateTime.now();
    final sevenDaysAgo = now.subtract(const Duration(days: 6));
    final startOfDay = DateTime(sevenDaysAgo.year, sevenDaysAgo.month, sevenDaysAgo.day);

    final response = await _client
        .from(SupaTables.transactions)
        .select('created_at, total_amount')
        .gte('created_at', startOfDay.toUtc().toIso8601String())
        .lte('created_at', now.toUtc().toIso8601String());

    final transactionsData = response as List;

    // Group by date
    final Map<String, int> dailySales = {};
    for (var i = 0; i < 7; i++) {
      final date = startOfDay.add(Duration(days: i));
      final key = '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
      dailySales[key] = 0;
    }

    for (final tx in transactionsData) {
      final createdAt = DateTime.parse(tx['created_at'] as String).toLocal();
      final key = '${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}-${createdAt.day.toString().padLeft(2, '0')}';
      if (dailySales.containsKey(key)) {
        dailySales[key] = dailySales[key]! + (tx['total_amount'] as num).toInt();
      }
    }

    return dailySales.entries.map((e) => {
      'date': e.key,
      'total': e.value,
    }).toList();
  }
}
