import '../config/supabase_config.dart';
import '../config/supabase_tables.dart';
import '../models/saved_order.dart';

abstract class SavedOrderRemoteDataSource {
  Future<List<SavedOrder>> fetchHeldOrders(String storeId);

  Future<SavedOrder> saveHeldOrder(SavedOrder order, {int? expectedVersion});

  Future<void> deleteHeldOrder(String serverId);
}

class SupabaseSavedOrderRemoteDataSource implements SavedOrderRemoteDataSource {
  @override
  Future<List<SavedOrder>> fetchHeldOrders(String storeId) async {
    final response = await SupabaseConfig.client
        .from(SupaTables.savedOrders)
        .select('*')
        .eq('store_id', storeId)
        .inFilter('status', ['held', 'resumed'])
        .order('created_at', ascending: false);
    return (response as List<dynamic>)
        .map((row) => SavedOrder.fromDbJson(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<SavedOrder> saveHeldOrder(
    SavedOrder order, {
    int? expectedVersion,
  }) async {
    final response = await SupabaseConfig.client.rpc(
      'save_held_order',
      params: {
        'p_table_name': order.tableName,
        'p_items': order.items.map((item) => item.toJson()).toList(),
        'p_total_amount': order.totalAmount,
        'p_order_id': order.serverId,
        'p_expected_version': expectedVersion,
        'p_device_id': order.deviceId,
      },
    );
    return SavedOrder.fromDbJson(response as Map<String, dynamic>);
  }

  @override
  Future<void> deleteHeldOrder(String serverId) async {
    await SupabaseConfig.client.rpc(
      'delete_held_order',
      params: {'p_order_id': serverId},
    );
  }
}
