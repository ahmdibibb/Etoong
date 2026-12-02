import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/supabase_config.dart';
import '../../../config/supabase_tables.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/date_range.dart';
import '../../../utils/idempotency.dart';
import '../models/cash_shift.dart';
import '../models/cash_shift_report.dart';
import '../models/open_shift_overview.dart';
import '../models/shift_close_report.dart';

/// Akses shift kasir. Semua aksi lewat RPC agar:
/// - hanya satu sesi kasir terbuka per laci,
/// - tutup shift dihitung server dari transaksi sebenarnya,
/// - retry aman (idempotency key).
class CashShiftRepository {
  CashShiftRepository({SupabaseClient? client}) : _providedClient = client;

  final SupabaseClient? _providedClient;

  SupabaseClient get _client => _providedClient ?? SupabaseConfig.client;

  static const String _columns =
      'id, store_id, register_id, shift_number, status, opening_cash, expected_cash, '
      'closing_cash, cash_difference, cash_sales, non_cash_sales, '
      'voided_cash_total, prior_shift_void_cash, cash_in_total, cash_out_total, transaction_count, '
      'notes, closing_notes, difference_reason, opened_by, closed_by, '
      'opened_at, closed_at';

  Future<List<OpenShiftOverview>> fetchOpenShifts(
    List<String>? storeIds,
  ) async {
    final rows = await _client.rpc(
      'list_open_shifts',
      params: {'p_store_ids': storeIds},
    );
    return (rows as List)
        .map((row) => OpenShiftOverview.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<List<CashShiftReport>> fetchShiftReports({
    required List<String>? storeIds,
    required DateTime start,
    required DateTime end,
    CashShiftReport? before,
    required int limit,
  }) async {
    final rows = await _client.rpc(
      'list_cash_shift_reports',
      params: {
        'p_store_ids': storeIds,
        'p_start': DateRange.toDateString(start),
        'p_end': DateRange.toDateString(end),
        'p_before_opened_at': before?.openedAt.toUtc().toIso8601String(),
        'p_before_id': before?.id,
        'p_limit': limit,
      },
    );
    return (rows as List)
        .map((row) => CashShiftReport.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  /// Shift yang sedang terbuka untuk pengguna/toko ini (null bila tidak ada).
  Future<CashShift?> fetchActiveShift(String registerId) async {
    try {
      final response = await _client.rpc(
        'get_active_cash_shift_v2',
        params: {'p_register_id': registerId},
      );
      if (response == null) return null;
      final map = Map<String, dynamic>.from(response as Map);
      if (map.isEmpty || map['id'] == null) return null;
      return CashShift.fromJson(map);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Gagal membaca status kasir',
        tag: 'CashShiftRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Buka shift baru.
  Future<Map<String, dynamic>> openShift({
    required String registerId,
    required int openingCash,
    String? notes,
    required String idempotencyKey,
  }) async {
    final response = await _client.rpc(
      'open_cash_shift_v2',
      params: {
        'p_register_id': registerId,
        'p_opening_cash': openingCash,
        'p_notes': notes,
        'p_idempotency_key': idempotencyKey,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }

  /// Ringkasan kasir dibatasi izin di cabang aktif.
  Future<CashShift> fetchSummary(String shiftId) async {
    final response = await _client.rpc(
      'get_cash_shift_summary_v2',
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
    required String idempotencyKey,
  }) async {
    final response = await _client.rpc(
      'record_cash_movement_v2',
      params: {
        'p_shift_id': shiftId,
        'p_type': type,
        'p_amount': amount,
        'p_reason': reason,
        'p_idempotency_key': idempotencyKey,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }

  /// Tutup shift (kontrak v3): server menghitung expected dari transaksi,
  /// menyimpan laporan beku, dan mengembalikan `close_report` yang dipakai UI
  /// untuk pratinjau akhir + cetak. PIN wajib sudah diverifikasi lebih dulu
  /// (`verify_my_pin` dengan tujuan `close_shift`).
  Future<Map<String, dynamic>> closeShift({
    required String shiftId,
    required int closingCash,
    String? differenceReason,
    String? closingNotes,
    required String idempotencyKey,
    String? managerOverrideReason,
  }) async {
    final response = await _client.rpc(
      'close_cash_shift_v3',
      params: {
        'p_shift_id': shiftId,
        'p_closing_cash': closingCash,
        'p_difference_reason': differenceReason,
        'p_closing_notes': closingNotes,
        'p_idempotency_key': idempotencyKey,
        'p_manager_override_reason': managerOverrideReason,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }

  /// Pratinjau laporan tutup shift: read-only, tanpa PIN, tanpa menulis apa pun.
  Future<ShiftClosePreview> previewClose({
    required String shiftId,
    required int closingCash,
  }) async {
    final response = await _client.rpc(
      'preview_shift_close',
      params: {'p_shift_id': shiftId, 'p_closing_cash': closingCash},
    );
    return ShiftClosePreview.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }

  /// Cetak ulang: baca laporan beku yang tersimpan saat shift ditutup.
  Future<ShiftCloseReportEnvelope> fetchCloseReport(String shiftId) async {
    final response = await _client.rpc(
      'get_shift_close_report',
      params: {'p_shift_id': shiftId},
    );
    return ShiftCloseReportEnvelope.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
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
        'Gagal membaca riwayat kasir',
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
