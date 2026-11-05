import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/stock_opname_session.dart';
import '../models/stock_opname_item.dart';
import '../services/stock_opname_service.dart';
import '../utils/app_logger.dart';
import 'auth_epoch_provider.dart';
import 'product_provider.dart';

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

  Future<String?> createSession({
    String? notes,
    String? referenceNumber,
    String? scopeCategory,
  }) async {
    try {
      final service = ref.read(stockOpnameServiceProvider);
      await service.createSession(
        notes: notes,
        referenceNumber: referenceNumber,
        scopeCategory: scopeCategory,
      );
      ref.invalidateSelf();
      return null;
    } catch (e) {
      AppLogger.error('Error creating session: $e', tag: 'StockOpnameProvider');
      return StockOpnameService.errorText(e);
    }
  }

  Future<String?> startSession(String sessionId) async {
    try {
      final service = ref.read(stockOpnameServiceProvider);
      await service.startSession(sessionId);
      _invalidateSession(sessionId);
      return null;
    } catch (e) {
      AppLogger.error('Error starting session: $e', tag: 'StockOpnameProvider');
      return StockOpnameService.errorText(e);
    }
  }

  Future<String?> submitForApproval(
    String sessionId, {
    bool allowUncounted = false,
    String? reason,
  }) async {
    try {
      final service = ref.read(stockOpnameServiceProvider);
      await service.submitForApproval(
        sessionId: sessionId,
        allowUncounted: allowUncounted,
        reason: reason,
      );
      _invalidateSession(sessionId);
      return null;
    } catch (e) {
      AppLogger.error(
        'Error submitting session: $e',
        tag: 'StockOpnameProvider',
      );
      return StockOpnameService.errorText(e);
    }
  }

  Future<String?> requestRecount(String sessionId, String reason) async {
    try {
      final service = ref.read(stockOpnameServiceProvider);
      await service.requestRecount(sessionId: sessionId, reason: reason);
      _invalidateSession(sessionId);
      return null;
    } catch (e) {
      AppLogger.error(
        'Error requesting recount: $e',
        tag: 'StockOpnameProvider',
      );
      return StockOpnameService.errorText(e);
    }
  }

  Future<String?> approve(String sessionId) async {
    try {
      final service = ref.read(stockOpnameServiceProvider);
      await service.approve(sessionId);
      _invalidateSession(sessionId);
      return null;
    } catch (e) {
      AppLogger.error(
        'Error approving session: $e',
        tag: 'StockOpnameProvider',
      );
      return StockOpnameService.errorText(e);
    }
  }

  Future<String?> reject(String sessionId, String reason) async {
    try {
      final service = ref.read(stockOpnameServiceProvider);
      await service.reject(sessionId: sessionId, reason: reason);
      _invalidateSession(sessionId);
      return null;
    } catch (e) {
      AppLogger.error(
        'Error rejecting session: $e',
        tag: 'StockOpnameProvider',
      );
      return StockOpnameService.errorText(e);
    }
  }

  /// Posting penyesuaian stok. Kunci idempotensi dibentuk pemanggil agar
  /// retry tidak menggandakan mutasi.
  Future<String?> post(
    String sessionId, {
    required String idempotencyKey,
  }) async {
    try {
      final service = ref.read(stockOpnameServiceProvider);
      await service.post(sessionId: sessionId, idempotencyKey: idempotencyKey);
      _invalidateSession(sessionId);
      // Stok berubah → katalog/POS harus ikut segar.
      ref.invalidate(productsProvider);
      return null;
    } catch (e) {
      AppLogger.error('Error posting session: $e', tag: 'StockOpnameProvider');
      return StockOpnameService.errorText(e);
    }
  }

  Future<String?> cancelSession(
    String sessionId, {
    required String reason,
  }) async {
    try {
      final service = ref.read(stockOpnameServiceProvider);
      await service.cancel(sessionId: sessionId, reason: reason);
      _invalidateSession(sessionId);
      return null;
    } catch (e) {
      AppLogger.error(
        'Error canceling session: $e',
        tag: 'StockOpnameProvider',
      );
      return StockOpnameService.errorText(e);
    }
  }

  void _invalidateSession(String sessionId) {
    ref.invalidateSelf();
    ref.invalidate(stockOpnameSessionDetailProvider(sessionId));
    ref.invalidate(stockOpnameItemsProvider(sessionId));
    ref.invalidate(stockOpnameSessionSummaryProvider(sessionId));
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

class StockOpnameItemsNotifier extends AsyncNotifier<List<StockOpnameItem>> {
  StockOpnameItemsNotifier(this.sessionId);
  final String sessionId;

  @override
  Future<List<StockOpnameItem>> build() async {
    ref.watch(authEpochProvider);
    final service = ref.watch(stockOpnameServiceProvider);
    return service.getSessionItems(sessionId);
  }

  /// Simpan hitungan fisik satu item lewat RPC (versi + alasan selisih).
  Future<String?> recordCount({
    required String itemId,
    required int physicalCount,
    int? expectedVersion,
    String? notes,
    String? varianceReason,
  }) async {
    try {
      final service = ref.read(stockOpnameServiceProvider);
      await service.recordCount(
        sessionId: sessionId,
        itemId: itemId,
        physicalCount: physicalCount,
        expectedVersion: expectedVersion,
        notes: notes,
        varianceReason: varianceReason,
      );
      ref.invalidateSelf();
      ref.invalidate(stockOpnameSessionSummaryProvider(sessionId));
      return null;
    } catch (e) {
      AppLogger.error('Error recording count: $e', tag: 'StockOpnameProvider');
      return StockOpnameService.errorText(e);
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
            break;
        }

        if (searchQuery.isNotEmpty) {
          filtered = filtered
              .where((i) => i.productName.toLowerCase().contains(searchQuery))
              .toList();
        }

        return filtered;
      });
    });
