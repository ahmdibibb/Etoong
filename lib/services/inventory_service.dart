import '../config/supabase_config.dart';
import '../config/supabase_tables.dart';
import '../models/stock_movement.dart';
import '../utils/app_logger.dart';

/// Baca ledger stok & setel stok awal produk.
///
/// TIDAK ADA jalur tulis langsung ke `products.current_stock` di client:
/// semua perubahan lewat RPC `apply_stock_movement` (dipanggil dari RPC lain)
/// dan `set_product_opening_stock`. Trigger DB menolak UPDATE kolom itu.
class InventoryService {
  final _client = SupabaseConfig.client;

  static const String _movementColumns =
      'id, sequence, store_id, product_id, movement_type, quantity_delta, '
      'balance_after, source_type, source_id, actor_id, notes, occurred_at, '
      'products(name)';

  /// Mutasi stok terbaru, opsional difilter per produk / jenis mutasi.
  Future<List<StockMovement>> fetchMovements({
    String? productId,
    String? movementType,
    int limit = 100,
  }) async {
    try {
      var query = _client
          .from(SupaTables.stockMovements)
          .select(_movementColumns);
      if (productId != null && productId.isNotEmpty) {
        query = query.eq('product_id', productId);
      }
      if (movementType != null && movementType.isNotEmpty) {
        query = query.eq('movement_type', movementType);
      }

      final response = await query
          .order('occurred_at', ascending: false)
          .order('sequence', ascending: false)
          .limit(limit);

      return (response as List)
          .map((json) => StockMovement.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching stock movements',
        tag: 'InventoryService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Tetapkan stok awal / koreksi stok dengan alasan wajib.
  /// Mengembalikan saldo baru dari server.
  Future<Map<String, dynamic>> setOpeningStock({
    required String productId,
    required int quantity,
    required String reason,
  }) async {
    final response = await _client.rpc(
      'set_product_opening_stock',
      params: {
        'p_product_id': productId,
        'p_quantity': quantity,
        'p_reason': reason,
      },
    );
    return Map<String, dynamic>.from(response as Map);
  }
}
