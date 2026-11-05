import '../../../config/supabase_config.dart';
import '../../../config/supabase_tables.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/idempotency.dart';
import '../models/cash_shift.dart';

/// Akses shift kasir. Semua aksi lewat RPC agar:
/// - hanya satu shift terbuka per toko (unique index parsial di server),
/// - tutup shift dihitung server dari transaksi sebenarnya,
/// - retry aman (idempotency key).
class CashShiftRepository {
  final _client = SupabaseConfig.client;

  static const String _columns =
      'id, store_id, shift_number, status, opening_cash, expected_cash, '
      'closing_cash, cash_difference, cash_sales, non_cash_sales, '
      'voided_cash_total, cash_in_total, cash_out_total, transaction_count, '
      'notes, closing_notes, difference_reason, opened_by, closed_by, '
      'opened_at, closed_at';

  /// Shift yang sedang terbuka untuk pengguna/toko ini (null bila tidak ada).
  Future<CashShift?> fetchActiveShift() async {
    try {
      final response = await _client.rpc('get_active_cash_shift');
      if (response == null) return null;
      final map = Map<String, dynamic>.from(response as Map);
      if (map.isEmpty || map['id'] == null) return null;
      return CashShift.fromJson(map);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching active shift',
        tag: 'CashShiftRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Buka shift baru.
  Future<Map<String, dynamic>> openShift({
    required int openingCash,
    String? notes,
    required String idempotencyKey,
  }) async {
    final response = await _client.rpc(
      'open_cash_shift',
      params: {
        'p_opening_cash': openingCash,
        'p_notes': notes,
        'p_idempotency_key': idempotencyKey,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }

  /// Ringkasan shift (hanya pemilik shift, `reports.view`, atau `shift.manage`).
  Future<CashShift> fetchSummary(String shiftId) async {
    final response = await _client.rpc(
      'get_cash_shift_summary',
      params: {'p_shift_id': shiftId},
    );
    return CashShift.fromJson(Map<String, dynamic>.from(response as Map));
  }

  /// Catat kas masuk/keluar (alasan wajib).
  Future<Map<String, dynamic>> recordMovement({
    required String shiftId,
    required String type,
    required int amount,
    required String reason,
  }) async {
    final response = await _client.rpc(
      'record_cash_movement',
      params: {
        'p_shift_id': shiftId,
        'p_type': type,
        'p_amount': amount,
        'p_reason': reason,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }

  /// Tutup shift: server menghitung expected dari transaksi, menyimpan selisih.
  Future<Map<String, dynamic>> closeShift({
    required String shiftId,
    required int closingCash,
    String? differenceReason,
    String? closingNotes,
    required String idempotencyKey,
  }) async {
    final response = await _client.rpc(
      'close_cash_shift',
      params: {
        'p_shift_id': shiftId,
        'p_closing_cash': closingCash,
        'p_difference_reason': differenceReason,
        'p_closing_notes': closingNotes,
        'p_idempotency_key': idempotencyKey,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }

  /// Riwayat shift (RLS membatasi ke toko aktif).
  Future<List<CashShift>> fetchHistory({int limit = 30}) async {
    try {
      final rows = await _client
          .from(SupaTables.cashShifts)
          .select(_columns)
          .order('opened_at', ascending: false)
          .limit(limit);

      return (rows as List)
          .map((json) => CashShift.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching shift history',
        tag: 'CashShiftRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Kunci idempotensi baru untuk buka/tutup shift.
  static String newOpenKey() => Idempotency.newKey('shift-open');
  static String newCloseKey() => Idempotency.newKey('shift-close');
}
