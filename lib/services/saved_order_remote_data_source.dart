import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../config/supabase_tables.dart';
import '../models/saved_order.dart';
import '../models/saved_order_sync.dart';
import '../utils/app_error_message.dart';
import '../utils/app_logger.dart';

abstract class SavedOrderRemoteDataSource {
  Future<List<SavedOrder>> fetchHeldOrders(String storeId);

  Future<SavedOrder> saveHeldOrder(SavedOrder order, {int? expectedVersion});

  Future<void> deleteHeldOrder(String serverId);
}

abstract class SavedOrderSyncRemoteDataSource {
  Future<SavedOrderSyncReceipt> syncOperation(SavedOrderSyncRequest request);
}

class SupabaseSavedOrderRemoteDataSource
    implements SavedOrderRemoteDataSource, SavedOrderSyncRemoteDataSource {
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

  @override
  Future<SavedOrderSyncReceipt> syncOperation(
    SavedOrderSyncRequest request,
  ) async {
    try {
      final response = await SupabaseConfig.client.rpc(
        'sync_saved_order_operation',
        params: {
          'p_operation_id': request.operationId,
          'p_operation_type': request.operationType,
          'p_payload': request.payload,
          'p_payload_hash': request.payloadHash,
          'p_occurred_at': request.occurredAt.toUtc().toIso8601String(),
          'p_client_schema_version': request.clientSchemaVersion,
          'p_device_id': request.deviceId,
          'p_dependency_ids': request.dependencyIds,
        },
      );
      return SavedOrderSyncReceipt.fromJson(response as Map<String, dynamic>);
    } on TimeoutException catch (error) {
      AppLogger.error('Sync timeout: $error', tag: 'SavedOrderSync');
      throw SavedOrderSyncRemoteException(
        SavedOrderSyncFailureKind.timeout,
        userMessage(error),
      );
    } on SocketException catch (error) {
      AppLogger.error('Sync network error: $error', tag: 'SavedOrderSync');
      throw SavedOrderSyncRemoteException(
        SavedOrderSyncFailureKind.network,
        userMessage(error),
      );
    } on PostgrestException catch (error) {
      final message = error.message.toLowerCase();
      final kind = switch (error.code) {
        '42501' => SavedOrderSyncFailureKind.authorization,
        '22023' when message.contains('client_schema_incompatible') =>
          SavedOrderSyncFailureKind.schema,
        '22000' when message.contains('payload_mismatch') =>
          SavedOrderSyncFailureKind.payloadMismatch,
        String code when code.startsWith('08') =>
          SavedOrderSyncFailureKind.transientServer,
        _ => SavedOrderSyncFailureKind.unknown,
      };
      throw SavedOrderSyncRemoteException(kind, userMessage(error));
    } on FormatException catch (error) {
      throw SavedOrderSyncRemoteException(
        SavedOrderSyncFailureKind.invalidResponse,
        userMessage(error),
      );
    }
  }
}
