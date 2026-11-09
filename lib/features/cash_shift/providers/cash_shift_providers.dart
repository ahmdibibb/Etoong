import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/product_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../utils/app_logger.dart';
import '../models/cash_shift.dart';
import '../repositories/cash_shift_repository.dart';

final cashShiftRepositoryProvider = Provider<CashShiftRepository>(
  (ref) => CashShiftRepository(),
);

/// Shift yang sedang berjalan; `null` berarti belum ada shift terbuka.
class ActiveShiftNotifier extends AsyncNotifier<CashShift?> {
  @override
  Future<CashShift?> build() async {
    ref.watch(authEpochProvider);
    final register = await ref.watch(selectedRegisterProvider.future);
    if (register == null) return null;
    return ref.watch(cashShiftRepositoryProvider).fetchActiveShift(register.id);
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    final register = ref.read(selectedRegisterProvider).asData?.value;
    state = await AsyncValue.guard(
      () => register == null
          ? Future<CashShift?>.value()
          : ref.read(cashShiftRepositoryProvider).fetchActiveShift(register.id),
    );
  }
}

final activeShiftProvider =
    AsyncNotifierProvider<ActiveShiftNotifier, CashShift?>(
      ActiveShiftNotifier.new,
    );

/// Apakah transaksi kasir boleh dilanjutkan (toko mewajibkan shift terbuka).
/// Aturannya sendiri tetap ditegakkan di server (`resolve_active_shift`).
final shiftRequiredProvider = Provider<bool>((ref) => true);

class ShiftHistoryNotifier extends AsyncNotifier<List<CashShift>> {
  @override
  Future<List<CashShift>> build() async {
    ref.watch(authEpochProvider);
    return ref.watch(cashShiftRepositoryProvider).fetchHistory();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(cashShiftRepositoryProvider).fetchHistory(),
    );
  }
}

final shiftHistoryProvider =
    AsyncNotifierProvider<ShiftHistoryNotifier, List<CashShift>>(
      ShiftHistoryNotifier.new,
    );

/// Aksi buka/tutup/kas masuk-keluar. Pesan error dikembalikan (null = sukses)
/// supaya layar bisa menampilkannya tanpa melempar exception ke UI.
class CashShiftActionsNotifier extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<String?> openShift({
    required int openingCash,
    String? notes,
    required String idempotencyKey,
  }) async {
    try {
      final register = ref.read(selectedRegisterProvider).asData?.value;
      if (register == null) return 'Pilih register sebelum membuka shift.';
      await ref
          .read(cashShiftRepositoryProvider)
          .openShift(
            registerId: register.id,
            openingCash: openingCash,
            notes: notes,
            idempotencyKey: idempotencyKey,
          );
      _invalidateAll();
      return null;
    } catch (e) {
      AppLogger.error('Error opening shift: $e', tag: 'CashShiftProvider');
      return _friendly(e);
    }
  }

  Future<String?> recordMovement({
    required String shiftId,
    required String type,
    required int amount,
    required String reason,
    required String idempotencyKey,
  }) async {
    try {
      await ref
          .read(cashShiftRepositoryProvider)
          .recordMovement(
            shiftId: shiftId,
            type: type,
            amount: amount,
            reason: reason,
            idempotencyKey: idempotencyKey,
          );
      _invalidateAll();
      return null;
    } catch (e) {
      AppLogger.error(
        'Error recording cash movement: $e',
        tag: 'CashShiftProvider',
      );
      return _friendly(e);
    }
  }

  Future<String?> closeShift({
    required String shiftId,
    required int closingCash,
    String? differenceReason,
    String? closingNotes,
    required String idempotencyKey,
    String? managerOverrideReason,
  }) async {
    try {
      await ref
          .read(cashShiftRepositoryProvider)
          .closeShift(
            shiftId: shiftId,
            closingCash: closingCash,
            differenceReason: differenceReason,
            closingNotes: closingNotes,
            idempotencyKey: idempotencyKey,
            managerOverrideReason: managerOverrideReason,
          );
      _invalidateAll();
      return null;
    } catch (e) {
      AppLogger.error('Error closing shift: $e', tag: 'CashShiftProvider');
      return _friendly(e);
    }
  }

  void _invalidateAll() {
    ref.invalidateSelf();
    ref.invalidate(activeShiftProvider);
    ref.invalidate(shiftHistoryProvider);
    ref.invalidate(productsProvider);
    ref.invalidate(authorizedRegistersProvider);
  }

  String _friendly(Object error) {
    final text = error.toString();
    final match = RegExp(r'message: ([^,\n]+)').firstMatch(text);
    if (match != null) return match.group(1)!.trim();
    return text.replaceFirst('Exception: ', '');
  }
}

final cashShiftActionsProvider =
    AsyncNotifierProvider<CashShiftActionsNotifier, void>(
      CashShiftActionsNotifier.new,
    );

/// Ringkasan satu shift (untuk layar rekap tutup shift).
final shiftSummaryProvider = FutureProvider.autoDispose
    .family<CashShift, String>((ref, shiftId) async {
      ref.watch(authEpochProvider);
      return ref.read(cashShiftRepositoryProvider).fetchSummary(shiftId);
    });
