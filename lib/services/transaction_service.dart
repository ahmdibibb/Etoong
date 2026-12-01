import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../config/supabase_tables.dart';
import '../models/transaction.dart';
import '../utils/app_logger.dart';
import '../utils/date_range.dart';

class TransactionService {
  TransactionService({SupabaseClient? client}) : _providedClient = client;

  final SupabaseClient? _providedClient;

  SupabaseClient get _client => _providedClient ?? SupabaseConfig.client;

  /// Ukuran satu halaman query daftar transaksi.
  static const int _pageSize = 500;

  /// Kolom transaksi yang benar-benar dibaca `Transaction.fromJson`.
  /// Menghindari `select('*')` yang ikut menarik kolom tak terpakai.
  static const String _transactionColumns =
      'id, invoice_number, total_amount, payment_method, cashier_id, '
      'created_at, subtotal, discount_amount, tax_amount, status, '
      'is_tax_exempt, tax_exempt_reason, voided_at, voided_by, void_reason, '
      'register_id, shift_id';

  /// Create a transaction with its items atomically via Supabase RPC.
  ///
  /// PENTING: seluruh angka uang dihitung ulang di server
  /// (`create_transaction_with_items_v2`), bukan dipercaya dari client:
  /// - `product_name` dan `product_price` diambil dari tabel `products`
  ///   (nilai yang dikirim client diabaikan → harga tidak bisa diakali)
  /// - Diskon bisa per item DAN per transaksi
  /// - Pajak dihitung server berdasarkan `stores.tax_rate`
  /// - Kasir bisa pilih tax exempt dengan alasan
  /// - `totalAmount` ikut dikirim tetapi hanya untuk kompatibilitas;
  ///   server menghitung `total_amount` sendiri dari item + diskon + pajak
  ///
  /// Parameter items harus berisi:
  /// - product_id: UUID produk (wajib, harus milik toko ini)
  /// - product_name: nama tampilan (server menimpa dengan nama di database)
  /// - product_price: harga saat ini (server menimpa dengan harga di database)
  /// - discount_amount: Diskon per item dalam rupiah (optional, default 0)
  /// - quantity: Jumlah item (wajib)
  ///
  /// cashier_id is enforced as auth.uid() on the database; the client value
  /// is sent only for compatibility and must match the session user.
  Future<Transaction> createTransaction({
    required String registerId,
    required String invoiceNumber,
    required int totalAmount,
    required String paymentMethod,
    required String cashierId,
    required List<Map<String, dynamic>> items,
    int discountAmount = 0,
    bool isTaxExempt = false,
    String? taxExemptReason,
    String? idempotencyKey,
  }) async {
    final result = await _client.rpc(
      'create_transaction_with_items_v2',
      params: {
        'p_register_id': registerId,
        'p_invoice_number': invoiceNumber,
        'p_total_amount': totalAmount,
        'p_payment_method': paymentMethod,
        'p_cashier_id': cashierId,
        'p_items': items,
        'p_discount_amount': discountAmount,
        'p_is_tax_exempt': isTaxExempt,
        'p_tax_exempt_reason': taxExemptReason,
        'p_idempotency_key': idempotencyKey,
      },
    );

    return Transaction.fromJson(result as Map<String, dynamic>);
  }

  /// Membayar saved order dan membuat sale dalam satu transaksi database.
  ///
  /// Row saved order dikunci server sebelum sale dibuat. Dengan demikian dua
  /// perangkat tidak dapat mengonversi order yang sama menjadi dua transaksi.
  Future<Transaction> checkoutSavedOrder({
    required String registerId,
    required String orderId,
    required String invoiceNumber,
    required int totalAmount,
    required String paymentMethod,
    required String cashierId,
    required List<Map<String, dynamic>> items,
    required String idempotencyKey,
    int discountAmount = 0,
    bool isTaxExempt = false,
    String? taxExemptReason,
  }) async {
    final result = await _client.rpc(
      'convert_held_order_to_sale_v2',
      params: {
        'p_register_id': registerId,
        'p_order_id': orderId,
        'p_invoice_number': invoiceNumber,
        'p_total_amount': totalAmount,
        'p_payment_method': paymentMethod,
        'p_cashier_id': cashierId,
        'p_items': items,
        'p_discount_amount': discountAmount,
        'p_is_tax_exempt': isTaxExempt,
        'p_tax_exempt_reason': taxExemptReason,
        'p_idempotency_key': idempotencyKey,
      },
    );

    return Transaction.fromJson(result as Map<String, dynamic>);
  }

  /// Batalkan transaksi (void) dengan alasan tertentu.
  /// Transaksi yang dibatalkan tidak bisa dikembalikan dan tidak akan
  /// dihitung dalam ringkasan harian.
  Future<void> voidTransaction(String transactionId, String reason) async {
    await _client.rpc(
      'void_transaction_v2',
      params: {'p_transaction_id': transactionId, 'p_reason': reason},
    );
  }

  /// Fetch transactions within a date range.
  ///
  /// Dibaca per halaman 500 baris (`.range()`) supaya satu request tidak
  /// pernah menarik seluruh riwayat sekaligus, sementara isi daftar tetap
  /// lengkap untuk rentang tanggal yang diminta — termasuk rentang "Custom"
  /// di laporan. Kolom diambil eksplisit, bukan `*`.
  Future<List<Transaction>> fetchTransactions({
    DateTime? startDate,
    DateTime? endDate,
    String? paymentMethod,
    bool includeVoided = false,
  }) async {
    try {
      final transactions = <Transaction>[];
      var offset = 0;

      while (true) {
        var query = _client
            .from(SupaTables.transactions)
            .select('$_transactionColumns, ${SupaTables.transactionItems}(*)');

        // Riwayat boleh memuat baris void; total laporan tidak berasal dari
        // daftar ini, jadi memasukkan void tidak menggeser angka apa pun.
        query = includeVoided
            ? query.inFilter('status', ['completed', 'voided'])
            : query.eq('status', 'completed');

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

        final page =
            await query
                    .order('created_at', ascending: false)
                    .order('id', ascending: true)
                    .range(offset, offset + _pageSize - 1)
                as List;

        transactions.addAll(
          page.map(
            (json) => Transaction.fromJson(json as Map<String, dynamic>),
          ),
        );

        if (page.length < _pageSize) break;
        offset += _pageSize;
      }

      return transactions;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching transactions',
        tag: 'TransactionService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Fetch today's transactions (full data with items for receipt/detail)
  Future<List<Transaction>> fetchTodayTransactions() async {
    final today = DateRange.startOfDay(DateRange.nowJakarta());
    return fetchTransactions(startDate: today, endDate: today);
  }

  /// Lightweight: get today's transaction count and total (no items join).
  ///
  /// Memakai RPC agregat `get_daily_summaries(1)`: server yang menjumlahkan,
  /// jadi tidak ada baris transaksi yang perlu diunduh dan di-`fold` di
  /// perangkat.
  ///
  /// Definisi angka mengikuti `docs/M2C_M3_FINANCIAL_LEDGER_PLAN.md`:
  /// `total` = penjualan bersih (subtotal − diskon, tanpa pajak), sedangkan
  /// `gross` = penerimaan bruto termasuk pajak. Pajak bukan pendapatan, jadi
  /// kartu "Penjualan Hari Ini" tidak boleh memakai `gross`.
  Future<Map<String, dynamic>> getTodayStats() async {
    try {
      final response = await _client.rpc(
        'get_daily_summaries',
        params: {'p_days': 1},
      );

      final rows = response as List?;
      if (rows == null || rows.isEmpty) {
        return {
          'count': 0,
          'total': 0,
          'gross': 0,
          'discount': 0,
          'tax': 0,
          'expenses': 0,
          'netProfit': 0,
          'voidedCount': 0,
          'voidedAmount': 0,
        };
      }

      final today = Map<String, dynamic>.from(rows.first as Map);
      return {
        'count': (today['transaction_count'] as num?)?.toInt() ?? 0,
        'total': (today['total_income'] as num?)?.toInt() ?? 0,
        'gross': (today['gross_total'] as num?)?.toInt() ?? 0,
        'discount': (today['total_discount'] as num?)?.toInt() ?? 0,
        'tax': (today['total_tax'] as num?)?.toInt() ?? 0,
        'expenses': (today['total_expenses'] as num?)?.toInt() ?? 0,
        'netProfit': (today['net_profit'] as num?)?.toInt() ?? 0,
        'voidedCount': (today['voided_count'] as num?)?.toInt() ?? 0,
        'voidedAmount': (today['voided_amount'] as num?)?.toInt() ?? 0,
      };
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error getting today stats',
        tag: 'TransactionService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Get daily sales summary for chart (last 7 days).
  ///
  /// `total` adalah penjualan bersih (subtotal − diskon, tanpa pajak) supaya
  /// grafik dashboard memakai definisi yang sama dengan laporan dan Excel.
  Future<List<Map<String, dynamic>>> getDailySalesSummary() async {
    try {
      final response = await _client.rpc(
        'get_daily_summaries',
        params: {'p_days': 7},
      );

      final rows = response as List?;
      if (rows == null) return [];

      final dailySales = rows.map((row) {
        final entry = Map<String, dynamic>.from(row as Map);
        return {
          'date': entry['date'].toString(),
          'total': (entry['total_income'] as num?)?.toInt() ?? 0,
          'gross': (entry['gross_total'] as num?)?.toInt() ?? 0,
          'expenses': (entry['total_expenses'] as num?)?.toInt() ?? 0,
          'count': (entry['transaction_count'] as num?)?.toInt() ?? 0,
          'voidedCount': (entry['voided_count'] as num?)?.toInt() ?? 0,
          'voidedAmount': (entry['voided_amount'] as num?)?.toInt() ?? 0,
        };
      }).toList();

      // RPC mengembalikan urutan turun (hari ini lebih dulu).
      dailySales.sort(
        (a, b) => (a['date'] as String).compareTo(b['date'] as String),
      );

      return dailySales;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error getting daily sales summary',
        tag: 'TransactionService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}
