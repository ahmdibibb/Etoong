import '../config/supabase_config.dart';
import '../utils/idempotency.dart';
import '../utils/app_error_message.dart';
import '../utils/app_logger.dart';
import '../models/stock_opname_session.dart';
import '../models/stock_opname_item.dart';

/// Akses stok opname Phase 2.
///
/// Seluruh transisi status lewat RPC (SECURITY DEFINER) yang memeriksa izin
/// `opname.count/review/approve/post/exception`. Tabelnya sendiri read-only
/// dari client, jadi hitungan tidak bisa diubah tanpa jejak versi.
class StockOpnameService {
  final _client = SupabaseConfig.client;

  static const String _sessionSelect =
      'id, store_id, session_date, status, notes, reference_number, '
      'scope_category, created_by, started_at, completed_at, cancelled_at, '
      'approved_at, posted_at, rejection_reason, cancel_reason, '
      'requires_recount, recount_reason, variance_surplus, variance_deficit, '
      'variance_value, created_at, updated_at';

  static const String _itemSelect =
      'id, session_id, product_id, product_name, system_stock, '
      'physical_count, discrepancy, notes, counted_at, counted_by, created_at, '
      'expected_at_count, expected_sequence, variance, variance_reason, '
      'count_version, first_physical_count, recount_physical_count, '
      'variance_value';

  Future<List<StockOpnameSession>> getSessions({
    int limit = 50,
    String? status,
  }) async {
    var query = _client.from('stock_opname_sessions').select(_sessionSelect);

    if (status != null && status.isNotEmpty && status != 'all') {
      query = query.eq('status', status);
    }

    final response = await query
        .order('session_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(limit);

    return (response as List)
        .map(
          (json) => StockOpnameSession.fromJson(json as Map<String, dynamic>),
        )
        .toList();
  }

  Future<StockOpnameSession> getSession(String sessionId) async {
    final response = await _client
        .from('stock_opname_sessions')
        .select(_sessionSelect)
        .eq('id', sessionId)
        .single();

    return StockOpnameSession.fromJson(response);
  }

  /// Buat sesi baru (status `draft`). Server menolak bila ada sesi lain yang
  /// masih berjalan untuk toko yang sama.
  Future<Map<String, dynamic>> createSession({
    String? notes,
    String? referenceNumber,
    String? scopeCategory,
  }) async {
    final response = await _client.rpc(
      'create_stock_opname_session',
      params: {
        'p_notes': notes,
        'p_reference_number': referenceNumber,
        'p_scope_category': scopeCategory,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }

  /// Mulai sesi: snapshot produk terlacak ke item (status `counting`).
  Future<Map<String, dynamic>> startSession(String sessionId) async {
    final response = await _client.rpc(
      'start_stock_opname_session',
      params: {'p_session_id': sessionId},
    );
    return Map<String, dynamic>.from(response as Map);
  }

  Future<List<StockOpnameItem>> getSessionItems(String sessionId) async {
    final response = await _client
        .from('stock_opname_items')
        .select(_itemSelect)
        .eq('session_id', sessionId)
        .order('product_name');

    return (response as List)
        .map((json) => StockOpnameItem.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  /// Catat hitungan fisik satu item.
  ///
  /// `expectedVersion` adalah `countVersion` yang dilihat petugas. Bila item
  /// sudah diubah orang lain, server menolak (kode 40001) sehingga hitungan
  /// tidak saling menimpa. `varianceReason` wajib bila ada selisih.
  Future<Map<String, dynamic>> recordCount({
    required String sessionId,
    required String itemId,
    required int physicalCount,
    int? expectedVersion,
    String? notes,
    String? varianceReason,
  }) async {
    final response = await _client.rpc(
      'record_opname_count',
      params: {
        'p_session_id': sessionId,
        'p_item_id': itemId,
        'p_physical_count': physicalCount,
        'p_expected_version': expectedVersion,
        'p_notes': notes,
        'p_variance_reason': varianceReason,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }

  /// Ajukan hasil hitung untuk persetujuan.
  Future<Map<String, dynamic>> submitForApproval({
    required String sessionId,
    bool allowUncounted = false,
    String? reason,
  }) async {
    final response = await _client.rpc(
      'submit_opname_for_approval',
      params: {
        'p_session_id': sessionId,
        'p_allow_uncounted': allowUncounted,
        'p_reason': reason,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }

  Future<Map<String, dynamic>> requestRecount({
    required String sessionId,
    required String reason,
  }) async {
    final response = await _client.rpc(
      'request_opname_recount',
      params: {'p_session_id': sessionId, 'p_reason': reason},
    );
    return Map<String, dynamic>.from(response as Map);
  }

  Future<Map<String, dynamic>> approve(String sessionId) async {
    final response = await _client.rpc(
      'approve_opname',
      params: {'p_session_id': sessionId},
    );
    return Map<String, dynamic>.from(response as Map);
  }

  Future<Map<String, dynamic>> reject({
    required String sessionId,
    required String reason,
  }) async {
    final response = await _client.rpc(
      'reject_opname',
      params: {'p_session_id': sessionId, 'p_reason': reason},
    );
    return Map<String, dynamic>.from(response as Map);
  }

  /// Posting: menulis penyesuaian stok (delta) ke ledger secara atomik.
  /// Idempoten — kirim kunci yang sama saat retry.
  Future<Map<String, dynamic>> post({
    required String sessionId,
    required String idempotencyKey,
  }) async {
    final response = await _client.rpc(
      'post_stock_opname',
      params: {'p_session_id': sessionId, 'p_idempotency_key': idempotencyKey},
    );
    return Map<String, dynamic>.from(response as Map);
  }

  Future<void> cancel({
    required String sessionId,
    required String reason,
  }) async {
    await _client.rpc(
      'cancel_stock_opname_session',
      params: {'p_session_id': sessionId, 'p_reason': reason},
    );
  }

  /// Ringkasan lokal (dipakai UI). Angka pembanding memakai `expectedAtCount`.
  Future<Map<String, dynamic>> getSessionSummary(String sessionId) async {
    final items = await getSessionItems(sessionId);

    final totalItems = items.length;
    final countedItems = items.where((i) => i.isCounted).length;
    final itemsWithDiscrepancy = items.where((i) => i.hasDiscrepancy).length;

    var totalSurplus = 0;
    var totalDeficit = 0;
    var varianceValue = 0;

    for (final item in items) {
      if (!item.isCounted) continue;
      final variance = item.signedVariance;
      if (variance > 0) totalSurplus += variance;
      if (variance < 0) totalDeficit += variance.abs();
      final price = item.product?.price ?? 0;
      varianceValue += variance * price;
    }

    return {
      'total_items': totalItems,
      'counted_items': countedItems,
      'uncounted_items': totalItems - countedItems,
      'items_with_discrepancy': itemsWithDiscrepancy,
      'total_surplus': totalSurplus,
      'total_deficit': totalDeficit,
      'variance_value': varianceValue,
      'progress_percentage': totalItems > 0
          ? ((countedItems / totalItems) * 100).round()
          : 0,
    };
  }

  /// Pesan error yang bisa ditampilkan ke pengguna.
  static String errorText(Object error) => userMessage(error);

  /// Apakah error berasal dari konflik versi hitungan (kode 40001).
  ///
  /// Pemanggil menerima pesan yang sudah dipetakan, jadi penanda teks ikut
  /// diperiksa. Tanpa itu konflik versi akan tampil sebagai galat biasa.
  static bool isVersionConflict(Object error) {
    if (errorCode(error) == '40001') return true;
    return error is String && error.contains('sudah diubah');
  }

  static String newPostKey() => Idempotency.newKey('opname-post');

  void logError(String message, Object error, StackTrace stackTrace) {
    AppLogger.error(
      message,
      tag: 'StockOpnameService',
      error: error,
      stackTrace: stackTrace,
    );
  }
}
