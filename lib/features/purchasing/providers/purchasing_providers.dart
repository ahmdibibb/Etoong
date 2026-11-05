import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/product_provider.dart';
import '../../../utils/app_logger.dart';
import '../models/goods_receipt.dart';
import '../models/purchase_invoice.dart';
import '../models/supplier.dart';
import '../repositories/purchasing_repository.dart';

final purchasingRepositoryProvider = Provider<PurchasingRepository>(
  (ref) => PurchasingRepository(),
);

// ══════════════════════════════════════════
// PEMASOK
// ══════════════════════════════════════════

class SuppliersNotifier extends AsyncNotifier<List<Supplier>> {
  @override
  Future<List<Supplier>> build() async {
    ref.watch(authEpochProvider);
    return ref.watch(purchasingRepositoryProvider).fetchSuppliers();
  }

  Future<String?> save({
    String? id,
    required String name,
    String? phone,
    String? email,
    String? address,
    String? notes,
  }) async {
    try {
      await ref
          .read(purchasingRepositoryProvider)
          .upsertSupplier(
            id: id,
            name: name,
            phone: phone,
            email: email,
            address: address,
            notes: notes,
          );
      ref.invalidateSelf();
      return null;
    } catch (e) {
      AppLogger.error('Error saving supplier: $e', tag: 'PurchasingProvider');
      return errorText(e);
    }
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(purchasingRepositoryProvider).fetchSuppliers(),
    );
  }
}

final suppliersProvider =
    AsyncNotifierProvider<SuppliersNotifier, List<Supplier>>(
      SuppliersNotifier.new,
    );

// ══════════════════════════════════════════
// FAKTUR PEMBELIAN
// ══════════════════════════════════════════

class PurchaseStatusFilterNotifier extends Notifier<String> {
  @override
  String build() {
    ref.watch(authEpochProvider);
    return 'all';
  }

  void select(String status) => state = status;
}

final purchaseStatusFilterProvider =
    NotifierProvider<PurchaseStatusFilterNotifier, String>(
      PurchaseStatusFilterNotifier.new,
    );

class PurchaseInvoicesNotifier extends AsyncNotifier<List<PurchaseInvoice>> {
  @override
  Future<List<PurchaseInvoice>> build() async {
    ref.watch(authEpochProvider);
    final status = ref.watch(purchaseStatusFilterProvider);
    return ref
        .watch(purchasingRepositoryProvider)
        .fetchInvoices(status: status);
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final status = ref.read(purchaseStatusFilterProvider);
      return ref
          .read(purchasingRepositoryProvider)
          .fetchInvoices(status: status);
    });
  }
}

final purchaseInvoicesProvider =
    AsyncNotifierProvider<PurchaseInvoicesNotifier, List<PurchaseInvoice>>(
      PurchaseInvoicesNotifier.new,
    );

final purchaseInvoiceDetailProvider = FutureProvider.autoDispose
    .family<PurchaseInvoice, String>((ref, invoiceId) async {
      ref.watch(authEpochProvider);
      return ref.read(purchasingRepositoryProvider).fetchInvoice(invoiceId);
    });

final goodsReceiptsProvider = FutureProvider.autoDispose
    .family<List<GoodsReceipt>, String>((ref, invoiceId) async {
      ref.watch(authEpochProvider);
      return ref
          .read(purchasingRepositoryProvider)
          .fetchReceiptsForInvoice(invoiceId);
    });

// ══════════════════════════════════════════
// AKSI (simpan, batal, terima, reversal)
// ══════════════════════════════════════════

class PurchasingActionsNotifier extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<String?> saveInvoice({
    String? id,
    required String supplierId,
    required String invoiceNumber,
    required DateTime invoiceDate,
    DateTime? dueDate,
    String? notes,
    required List<Map<String, dynamic>> items,
  }) async {
    try {
      final result = await ref
          .read(purchasingRepositoryProvider)
          .saveInvoice(
            id: id,
            supplierId: supplierId,
            invoiceNumber: invoiceNumber,
            invoiceDate: invoiceDate,
            dueDate: dueDate,
            notes: notes,
            items: items,
          );
      _invalidateAfterMutation(id ?? result['id'] as String?);
      return null;
    } catch (e) {
      AppLogger.error('Error saving invoice: $e', tag: 'PurchasingProvider');
      return errorText(e);
    }
  }

  Future<String?> cancelInvoice(String invoiceId, String reason) async {
    try {
      await ref
          .read(purchasingRepositoryProvider)
          .cancelInvoice(invoiceId, reason);
      _invalidateAfterMutation(invoiceId);
      return null;
    } catch (e) {
      AppLogger.error(
        'Error cancelling invoice: $e',
        tag: 'PurchasingProvider',
      );
      return errorText(e);
    }
  }

  Future<String?> postReceipt({
    required String invoiceId,
    required List<ReceiveLine> lines,
    required String idempotencyKey,
    String? notes,
  }) async {
    try {
      await ref
          .read(purchasingRepositoryProvider)
          .postReceipt(
            invoiceId: invoiceId,
            lines: lines,
            idempotencyKey: idempotencyKey,
            notes: notes,
          );
      _invalidateAfterMutation(invoiceId);
      // Stok berubah → katalog & produk di POS harus ikut disegarkan.
      ref.invalidate(productsProvider);
      return null;
    } catch (e) {
      AppLogger.error('Error posting receipt: $e', tag: 'PurchasingProvider');
      return errorText(e);
    }
  }

  Future<String?> reverseReceipt({
    required String receiptId,
    required String invoiceId,
    required String reason,
  }) async {
    try {
      await ref
          .read(purchasingRepositoryProvider)
          .reverseReceipt(receiptId, reason);
      _invalidateAfterMutation(invoiceId);
      ref.invalidate(productsProvider);
      return null;
    } catch (e) {
      AppLogger.error('Error reversing receipt: $e', tag: 'PurchasingProvider');
      return errorText(e);
    }
  }

  void _invalidateAfterMutation(String? invoiceId) {
    ref.invalidateSelf();
    ref.invalidate(purchaseInvoicesProvider);
    if (invoiceId != null) {
      ref.invalidate(purchaseInvoiceDetailProvider(invoiceId));
      ref.invalidate(goodsReceiptsProvider(invoiceId));
    }
  }
}

final purchasingActionsProvider =
    AsyncNotifierProvider<PurchasingActionsNotifier, void>(
      PurchasingActionsNotifier.new,
    );

/// Ambil pesan error PostgREST yang ramah untuk pengguna.
String errorText(Object error) {
  final text = error.toString();
  final match = RegExp(r'message: ([^,\n]+)').firstMatch(text);
  if (match != null) return match.group(1)!.trim();
  return text.replaceFirst('Exception: ', '');
}
