import '../config/supabase_config.dart';
import '../models/transaction.dart';

class TransactionService {
  final _client = SupabaseConfig.client;

  /// Create a transaction with its items
  Future<Transaction> createTransaction({
    required String invoiceNumber,
    required int totalAmount,
    required String paymentMethod,
    required String cashierId,
    required List<Map<String, dynamic>> items,
  }) async {
    // Insert transaction
    final txResponse = await _client
        .from('transactions')
        .insert({
          'invoice_number': invoiceNumber,
          'total_amount': totalAmount,
          'payment_method': paymentMethod,
          'cashier_id': cashierId,
        })
        .select()
        .single();

    final transactionId = txResponse['id'] as String;

    // Insert items with transaction_id
    final itemsWithTxId = items.map((item) {
      return {
        ...item,
        'transaction_id': transactionId,
      };
    }).toList();

    await _client.from('transaction_items').insert(itemsWithTxId);

    // Fetch the complete transaction with items
    return await fetchTransactionById(transactionId);
  }

  /// Fetch a single transaction with its items
  Future<Transaction> fetchTransactionById(String id) async {
    final response = await _client
        .from('transactions')
        .select('*, transaction_items(*)')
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
        .from('transactions')
        .select('*, transaction_items(*)');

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
        .from('transactions')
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
        .from('transactions')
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
        .from('transactions')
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
