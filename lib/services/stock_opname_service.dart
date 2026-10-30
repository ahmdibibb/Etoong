import '../config/supabase_config.dart';
import '../models/stock_opname_session.dart';
import '../models/stock_opname_item.dart';

class StockOpnameService {
  final _client = SupabaseConfig.client;

  static const String _sessionSelect = '''
    id, store_id, session_date, status, notes, created_by,
    started_at, completed_at, cancelled_at, created_at, updated_at
  ''';

  static const String _itemSelect = '''
    id, session_id, product_id, product_name, system_stock,
    physical_count, discrepancy, notes, counted_at, counted_by, created_at
  ''';

  /// Ambil daftar sesi stok opname
  Future<List<StockOpnameSession>> getSessions({
    int limit = 20,
    String? status,
  }) async {
    var query = _client.from('stock_opname_sessions').select(_sessionSelect);

    if (status != null && status.isNotEmpty) {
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

  /// Ambil detail sesi
  Future<StockOpnameSession> getSession(String sessionId) async {
    final response = await _client
        .from('stock_opname_sessions')
        .select(_sessionSelect)
        .eq('id', sessionId)
        .single();

    return StockOpnameSession.fromJson(response);
  }

  /// Buat sesi baru
  Future<StockOpnameSession> createSession({String? notes}) async {
    final response = await _client
        .from('stock_opname_sessions')
        .insert({'notes': notes})
        .select(_sessionSelect)
        .single();

    return StockOpnameSession.fromJson(response);
  }

  /// Mulai sesi: snapshot produk ke items
  Future<Map<String, dynamic>> startSession(String sessionId) async {
    final response = await _client.rpc(
      'start_stock_opname_session',
      params: {'p_session_id': sessionId},
    );

    return response as Map<String, dynamic>;
  }

  /// Ambil items dalam sesi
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

  /// Update hitungan fisik per item
  Future<StockOpnameItem> updatePhysicalCount(
    String itemId,
    int physicalCount, {
    String? notes,
  }) async {
    final userId = _client.auth.currentUser?.id;

    final response = await _client
        .from('stock_opname_items')
        .update({
          'physical_count': physicalCount,
          'notes': notes,
          'counted_at': DateTime.now().toIso8601String(),
          'counted_by': userId,
        })
        .eq('id', itemId)
        .select(_itemSelect)
        .single();

    return StockOpnameItem.fromJson(response);
  }

  /// Finalisasi sesi: update stok produk
  Future<Map<String, dynamic>> finalizeSession(String sessionId) async {
    final response = await _client.rpc(
      'finalize_stock_opname',
      params: {'p_session_id': sessionId},
    );

    return response as Map<String, dynamic>;
  }

  /// Batalkan sesi
  Future<StockOpnameSession> cancelSession(
    String sessionId, {
    String? reason,
  }) async {
    final response = await _client
        .from('stock_opname_sessions')
        .update({
          'status': 'cancelled',
          'cancelled_at': DateTime.now().toIso8601String(),
          'notes': reason,
        })
        .eq('id', sessionId)
        .select(_sessionSelect)
        .single();

    return StockOpnameSession.fromJson(response);
  }

  /// Ringkasan sesi: jumlah item, progress, selisih
  Future<Map<String, dynamic>> getSessionSummary(String sessionId) async {
    final items = await getSessionItems(sessionId);

    final totalItems = items.length;
    final countedItems = items.where((i) => i.isCounted).length;
    final itemsWithDiscrepancy = items.where((i) => i.hasDiscrepancy).length;

    // Hitung total selisih positif & negatif
    int totalSurplus = 0;
    int totalDeficit = 0;

    for (final item in items) {
      if (item.discrepancy != null) {
        if (item.discrepancy! > 0) {
          totalSurplus += item.discrepancy!;
        } else if (item.discrepancy! < 0) {
          totalDeficit += item.discrepancy!.abs();
        }
      }
    }

    return {
      'total_items': totalItems,
      'counted_items': countedItems,
      'uncounted_items': totalItems - countedItems,
      'items_with_discrepancy': itemsWithDiscrepancy,
      'total_surplus': totalSurplus,
      'total_deficit': totalDeficit,
      'progress_percentage': totalItems > 0
          ? ((countedItems / totalItems) * 100).round()
          : 0,
    };
  }

  /// Update catatan sesi
  Future<StockOpnameSession> updateSessionNotes(
    String sessionId,
    String notes,
  ) async {
    final response = await _client
        .from('stock_opname_sessions')
        .update({'notes': notes})
        .eq('id', sessionId)
        .select(_sessionSelect)
        .single();

    return StockOpnameSession.fromJson(response);
  }
}
