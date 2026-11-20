import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/stock_movement.dart';
import '../services/inventory_service.dart';
import '../utils/app_error_message.dart';
import '../utils/app_logger.dart';
import 'auth_epoch_provider.dart';
import 'product_provider.dart';

final inventoryServiceProvider = Provider<InventoryService>(
  (ref) => InventoryService(),
);

/// Filter ledger: produk terpilih (null = semua) dan jenis mutasi.
class InventoryFilter {
  final String? productId;
  final String? movementType;

  const InventoryFilter({this.productId, this.movementType});

  InventoryFilter copyWith({
    String? productId,
    String? movementType,
    bool clearProduct = false,
    bool clearType = false,
  }) {
    return InventoryFilter(
      productId: clearProduct ? null : (productId ?? this.productId),
      movementType: clearType ? null : (movementType ?? this.movementType),
    );
  }
}

class InventoryFilterNotifier extends Notifier<InventoryFilter> {
  @override
  InventoryFilter build() {
    ref.watch(authEpochProvider);
    return const InventoryFilter();
  }

  void selectProduct(String? productId) {
    state = productId == null
        ? state.copyWith(clearProduct: true)
        : state.copyWith(productId: productId);
  }

  void selectType(String? type) {
    state = type == null
        ? state.copyWith(clearType: true)
        : state.copyWith(movementType: type);
  }
}

final inventoryFilterProvider =
    NotifierProvider<InventoryFilterNotifier, InventoryFilter>(
      InventoryFilterNotifier.new,
    );

final stockMovementsProvider = FutureProvider.autoDispose<List<StockMovement>>((
  ref,
) async {
  ref.watch(authEpochProvider);
  final filter = ref.watch(inventoryFilterProvider);
  final service = ref.watch(inventoryServiceProvider);
  try {
    return await service.fetchMovements(
      productId: filter.productId,
      movementType: filter.movementType,
    );
  } catch (e, stackTrace) {
    AppLogger.error(
      'Error in stockMovementsProvider',
      tag: 'InventoryProvider',
      error: e,
      stackTrace: stackTrace,
    );
    rethrow;
  }
});

/// Penyesuaian stok awal/opening lewat RPC (server-authoritative).
class StockAdjustmentNotifier extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<String?> setOpeningStock({
    required String productId,
    required int quantity,
    required String reason,
  }) async {
    state = const AsyncValue.loading();
    try {
      await ref
          .read(inventoryServiceProvider)
          .setOpeningStock(
            productId: productId,
            quantity: quantity,
            reason: reason,
          );
      state = const AsyncValue.data(null);
      ref.invalidate(stockMovementsProvider);
      ref.invalidate(productsProvider);
      return null;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error setting opening stock',
        tag: 'InventoryProvider',
        error: e,
        stackTrace: stackTrace,
      );
      state = AsyncValue.error(e, stackTrace);
      return userMessage(e);
    }
  }
}

final stockAdjustmentProvider =
    AsyncNotifierProvider<StockAdjustmentNotifier, void>(
      StockAdjustmentNotifier.new,
    );
