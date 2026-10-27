import '../config/supabase_config.dart';
import '../config/supabase_tables.dart';
import '../models/transaction.dart';
import '../utils/date_range.dart';

class TransactionService {
  final _client = SupabaseConfig.client;

  /// Create a transaction with its items atomically via Supabase RPC.
  ///
  /// PENTING: Setelah migrasi Phase 3:
  /// - Harga tetap dari client (bukan dari database)
  /// - Diskon bisa per item DAN per transaksi
  /// - Pajak dihitung server berdasarkan stores.tax_rate
  /// - Kasir bisa pilih tax exempt dengan alasan
  /// - Parameter totalAmount hanya untuk validasi (toleransi ±1 rupiah)
  ///
  /// Parameter items harus berisi:
  /// - product_id: UUID produk (optional, bisa null)
  /// - product_name: Nama produk (wajib)
  /// - product_price: Harga produk (wajib, dari client)
  /// - discount_amount: Diskon per item dalam rupiah (optional, default 0)
  /// - quantity: Jumlah item (wajib)
  ///
  /// cashier_id is enforced as auth.uid() on the database; the client value
  /// is sent only for compatibility and must match the session user.
  Future<Transaction> createTransaction({
    required String invoiceNumber,
    required int totalAmount,
    required String paymentMethod,
    required String cashierId,
    required List<Map<String, dynamic>> items,
    int discountAmount = 0,
    bool isTaxExempt = false,
    String? taxExemptReason,
  }) async {
    final result = await _client.rpc(
      'create_transaction_with_items',
      params: {
        'p_invoice_number': invoiceNumber,
        'p_total_amount': totalAmount,
        'p_payment_method': paymentMethod,
        'p_cashier_id': cashierId,
        'p_items': items,
        'p_discount_amount': discountAmount,
        'p_is_tax_exempt': isTaxExempt,
        'p_tax_exempt_reason': taxExemptReason,
      },
    );

    return Transaction.fromJson(result as Map<String, dynamic>);
  }

  /// Batalkan transaksi (void) dengan alasan tertentu.
  /// Transaksi yang dibatalkan tidak bisa dikembalikan dan tidak akan
  /// dihitung dalam ringkasan harian.
  Future<void> voidTransaction(String transactionId, String reason) async {
    await _client.rpc(
      'void_transaction',
      params: {'p_transaction_id': transactionId, 'p_reason': reason},
    );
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
        .select('*, ${SupaTables.transactionItems}(*)')
        .eq('status', 'completed');

    if (startDate != null) {
      query = query.gte(
        'created_at',
        DateRange.startOfDay(startDate).toUtc().toIso8601String(),
      );
    }
    if (endDate != null) {
      query = query.lt(
        'created_at',
        DateRange.startOfNextDay(endDate).toUtc().toIso8601String(),
      );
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
    final today = DateRange.startOfDay(DateRange.nowJakarta());
    return fetchTransactions(startDate: today, endDate: today);
  }

  /// Lightweight: get today's transaction count and total (no items join)
  Future<Map<String, dynamic>> getTodayStats() async {
    final today = DateRange.startOfDay(DateRange.nowJakarta());

    final response = await _client
        .from(SupaTables.transactions)
        .select('total_amount, payment_method')
        .eq('status', 'completed')
        .gte('created_at', today.toUtc().toIso8601String())
        .lt(
          'created_at',
          DateRange.startOfNextDay(today).toUtc().toIso8601String(),
        );

    final data = response as List;
    final total = data.fold<int>(
      0,
      (sum, tx) => sum + (tx['total_amount'] as num).toInt(),
    );
    return {'count': data.length, 'total': total};
  }

  /// Lightweight: fetch today's transactions without items (for list display)
  Future<List<Transaction>> fetchTodayTransactionsLight() async {
    final today = DateRange.startOfDay(DateRange.nowJakarta());

    final response = await _client
        .from(SupaTables.transactions)
        .select(
          'id, invoice_number, subtotal, tax_amount, total_amount, payment_method, cashier_id, created_at, status',
        )
        .eq('status', 'completed')
        .gte('created_at', today.toUtc().toIso8601String())
        .lt(
          'created_at',
          DateRange.startOfNextDay(today).toUtc().toIso8601String(),
        )
        .order('created_at', ascending: false)
        .limit(10);

    return (response as List)
        .map(
          (json) => Transaction.fromJson({
            ...json as Map<String, dynamic>,
            'transaction_items': [],
          }),
        )
        .toList();
  }

  /// Get daily sales summary for chart (last 7 days)
  Future<List<Map<String, dynamic>>> getDailySalesSummary() async {
    final today = DateRange.startOfDay(DateRange.nowJakarta());
    final startOfDay = today.subtract(const Duration(days: 6));

    final response = await _client
        .from(SupaTables.transactions)
        .select('created_at, total_amount')
        .eq('status', 'completed')
        .gte('created_at', startOfDay.toUtc().toIso8601String())
        .lt(
          'created_at',
          DateRange.startOfNextDay(today).toUtc().toIso8601String(),
        )
        .limit(5000);

    final transactionsData = response as List;

    // Group by date in Asia/Jakarta timezone
    final Map<String, int> dailySales = {};
    for (var i = 0; i < 7; i++) {
      final date = startOfDay.add(Duration(days: i));
      final key = DateRange.toDateString(date);
      dailySales[key] = 0;
    }

    for (final tx in transactionsData) {
      final rawUtc = DateTime.parse(tx['created_at'] as String);
      final createdAtJakarta = DateRange.toJakarta(rawUtc);
      final key = DateRange.toDateString(createdAtJakarta);
      if (dailySales.containsKey(key)) {
        dailySales[key] =
            dailySales[key]! + (tx['total_amount'] as num).toInt();
      }
    }

    return dailySales.entries
        .map((e) => {'date': e.key, 'total': e.value})
        .toList();
  }
}
