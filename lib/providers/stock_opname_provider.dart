import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/stock_opname_session.dart';
import '../models/stock_opname_item.dart';
import '../services/stock_opname_service.dart';
import '../utils/app_logger.dart';
import 'auth_epoch_provider.dart';

// ══════════════════════════════════════════
// SERVICE PROVIDER
// ══════════════════════════════════════════

final stockOpnameServiceProvider = Provider<StockOpnameService>(
  (ref) => StockOpnameService(),
);

// ══════════════════════════════════════════
// SESSIONS LIST PROVIDER
// ══════════════════════════════════════════

class StockOpnameSessionsNotifier
    extends AsyncNotifier<List<StockOpnameSession>> {
  @override
  Future<List<StockOpnameSession>> build() async {
    ref.watch(authEpochProvider);
    final service = ref.watch(stockOpnameServiceProvider);
    return service.getSessions(limit: 50);
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final service = ref.read(stockOpnameServiceProvider);
      return service.getSessions(limit: 50);
    });
  }

  Future<String?> createSession({String? notes}) async {
    try {
      final service = ref.read(stockOpnameServiceProvider);
      await service.createSession(notes: notes);
      ref.invalidateSelf();
      return null;
    } catch (e) {
      AppLogger.error('Error creating session: $e', tag: 'StockOpnameProvider');
      return e.toString();
    }
  }

  Future<String?> startSession(String sessionId) async {
    try {
      final service = ref.read(stockOpnameServiceProvider);
      await service.startSession(sessionId);
      ref.invalidateSelf();
      ref.invalidate(stockOpnameSessionDetailProvider(sessionId));
      return null;
    } catch (e) {
      AppLogger.error('Error starting session: $e', tag: 'StockOpnameProvider');
      return e.toString();
    }
  }

  Future<String?> finalizeSession(String sessionId) async {
    try {
      final service = ref.read(stockOpnameServiceProvider);
      await service.finalizeSession(sessionId);
      ref.invalidateSelf();
      ref.invalidate(stockOpnameSessionDetailProvider(sessionId));
      return null;
    } catch (e) {
      AppLogger.error(
        'Error finalizing session: $e',
        tag: 'StockOpnameProvider',
      );
      return e.toString();
    }
  }

  Future<String?> cancelSession(String sessionId, {String? reason}) async {
    try {
      final service = ref.read(stockOpnameServiceProvider);
      await service.cancelSession(sessionId, reason: reason);
      ref.invalidateSelf();
      ref.invalidate(stockOpnameSessionDetailProvider(sessionId));
      return null;
    } catch (e) {
      AppLogger.error(
        'Error canceling session: $e',
        tag: 'StockOpnameProvider',
      );
      return e.toString();
    }
  }
}

final stockOpnameSessionsProvider =
    AsyncNotifierProvider<
      StockOpnameSessionsNotifier,
      List<StockOpnameSession>
    >(StockOpnameSessionsNotifier.new);

// ══════════════════════════════════════════
// SESSION DETAIL PROVIDER
// ══════════════════════════════════════════

final stockOpnameSessionDetailProvider = FutureProvider.autoDispose
    .family<StockOpnameSession, String>((ref, sessionId) async {
      ref.watch(authEpochProvider);
      final service = ref.watch(stockOpnameServiceProvider);
      return service.getSession(sessionId);
    });

// ══════════════════════════════════════════
// SESSION ITEMS PROVIDER
// ══════════════════════════════════════════

class StockOpnameItemsNotifier
    extends AsyncNotifier<List<StockOpnameItem>> {
  StockOpnameItemsNotifier(this.sessionId);
  final String sessionId;
  @override
  Future<List<StockOpnameItem>> build() async {
    ref.watch(authEpochProvider);
    final service = ref.watch(stockOpnameServiceProvider);
    return service.getSessionItems(sessionId);
  }

  Future<String?> updatePhysicalCount(
    String itemId,
    int physicalCount, {
    String? notes,
  }) async {
    try {
      final service = ref.read(stockOpnameServiceProvider);
      await service.updatePhysicalCount(itemId, physicalCount, notes: notes);
      ref.invalidateSelf();
      ref.invalidate(stockOpnameSessionSummaryProvider(sessionId));
      return null;
    } catch (e) {
      AppLogger.error(
        'Error updating physical count: $e',
        tag: 'StockOpnameProvider',
      );
      return e.toString();
    }
  }
}

final stockOpnameItemsProvider = AsyncNotifierProvider.autoDispose
    .family<StockOpnameItemsNotifier, List<StockOpnameItem>, String>(
      StockOpnameItemsNotifier.new,
    );

// ══════════════════════════════════════════
// SESSION SUMMARY PROVIDER
// ══════════════════════════════════════════

final stockOpnameSessionSummaryProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, sessionId) async {
      ref.watch(authEpochProvider);
      final service = ref.watch(stockOpnameServiceProvider);
      return service.getSessionSummary(sessionId);
    });

// ══════════════════════════════════════════
// FILTER STATE PROVIDERS
// ══════════════════════════════════════════

class StockOpnameFilterNotifier extends Notifier<String> {
  @override
  String build() {
    ref.watch(authEpochProvider);
    return 'all';
  }

  void setFilter(String filter) => state = filter;
}

final stockOpnameFilterProvider =
    NotifierProvider<StockOpnameFilterNotifier, String>(
      StockOpnameFilterNotifier.new,
    );

class StockOpnameSearchQueryNotifier extends Notifier<String> {
  @override
  String build() {
    ref.watch(authEpochProvider);
    return '';
  }

  void setQuery(String query) => state = query;
}

final stockOpnameSearchQueryProvider =
    NotifierProvider<StockOpnameSearchQueryNotifier, String>(
      StockOpnameSearchQueryNotifier.new,
    );

// ══════════════════════════════════════════
// FILTERED ITEMS PROVIDER
// ══════════════════════════════════════════

final filteredStockOpnameItemsProvider = Provider.autoDispose
    .family<AsyncValue<List<StockOpnameItem>>, String>((ref, sessionId) {
      final itemsAsync = ref.watch(stockOpnameItemsProvider(sessionId));
      final filter = ref.watch(stockOpnameFilterProvider);
      final searchQuery = ref
          .watch(stockOpnameSearchQueryProvider)
          .toLowerCase();

      return itemsAsync.whenData((items) {
        var filtered = items;

        // Filter berdasarkan status
        switch (filter) {
          case 'uncounted':
            filtered = filtered.where((i) => !i.isCounted).toList();
            break;
          case 'counted':
            filtered = filtered.where((i) => i.isCounted).toList();
            break;
          case 'discrepancy':
            filtered = filtered.where((i) => i.hasDiscrepancy).toList();
            break;
          case 'all':
          default:
            // Tidak ada filter
            break;
        }

        // Filter berdasarkan search query
        if (searchQuery.isNotEmpty) {
          filtered = filtered
              .where((i) => i.productName.toLowerCase().contains(searchQuery))
              .toList();
        }

        return filtered;
      });
    });
