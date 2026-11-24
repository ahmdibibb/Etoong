import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/product_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/app_logger.dart';
import '../models/cash_shift.dart';
import '../models/shift_close_report.dart';
import '../repositories/cash_shift_repository.dart';

final cashShiftRepositoryProvider = Provider<CashShiftRepository>(
  (ref) => CashShiftRepository(),
);

/// Sebab kegagalan tutup shift yang perlu perlakuan berbeda di UI.
///
/// Ini bukan daftar kode SQL mentah untuk ditampilkan; ini pemetaan supaya
/// layar tahu langkah mana yang harus dibuka lagi (mis. kembali ke PIN tanpa
/// menghapus angka yang sudah diketik).
enum ShiftCloseFailureKind {
  /// Server menolak bukti PIN (`42501`): bukti habis, kedaluwarsa, atau belum
  /// ada. UI kembali ke langkah PIN tanpa menghapus isian.
  pinRejected,

  /// Selisih ternyata wajib beralasan padahal pratinjau bilang tidak
  /// (`23514`): angka berubah antara pratinjau dan final. UI kembali ke
  /// langkah hitung uang.
  differenceReasonRequired,

  /// Shift sudah ditutup orang lain / build memakai jalur lama (`0A000`).
  conflict,

  /// Izin ditolak (`42501` selain PIN).
  permissionDenied,

  /// Tidak ada koneksi: shift tidak berubah.
  offline,

  unknown,
}

/// Hasil satu panggilan `close_cash_shift_v3`.
///
/// `report` diambil dari **respons final server**, bukan dari pratinjau: itulah
/// angka yang dicetak dan disimpan.
class ShiftCloseOutcome {
  const ShiftCloseOutcome({
    this.payload,
    this.report,
    this.failure,
    this.message,
    this.idempotentReplay = false,
  });

  final Map<String, dynamic>? payload;
  final ShiftCloseReport? report;
  final ShiftCloseFailureKind? failure;
  final String? message;
  final bool idempotentReplay;

  bool get ok => failure == null;
}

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

/// Pesan untuk dua penolakan `open_cash_shift_v2` yang teksnya memuat UUID
/// shift penghalang. `userMessage` sengaja menolak teks ber-UUID, sehingga
/// tanpa pemetaan ini pengguna hanya melihat pesan umum.
///
/// Pengecekan kasir di server tidak dibatasi cabang: shift yang masih terbuka
/// di cabang lain juga menghalangi, padahal tidak tampil di riwayat cabang ini.
String? _openShiftConflictMessage(Object error) {
  if (error is! PostgrestException) return null;
  final text = error.message;
  if (text.startsWith('Kasir sudah memiliki shift aktif')) {
    return 'Anda masih punya shift terbuka di register atau cabang lain. '
        'Tutup shift itu dulu, lalu buka shift baru di sini.';
  }
  if (text.startsWith('Register sudah memiliki shift aktif')) {
    return 'Register ini sudah punya shift terbuka. '
        'Muat ulang halaman untuk melihatnya.';
  }
  return null;
}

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
      final conflict = _openShiftConflictMessage(e);
      if (conflict != null) {
        // Shift penghalang mungkin belum tampil di layar; muat ulang data shift.
        _invalidateAll();
        return conflict;
      }
      return userMessage(e);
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
      return userMessage(e);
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
    final outcome = await closeShiftDetailed(
      shiftId: shiftId,
      closingCash: closingCash,
      differenceReason: differenceReason,
      closingNotes: closingNotes,
      idempotencyKey: idempotencyKey,
      managerOverrideReason: managerOverrideReason,
    );
    return outcome.ok ? null : outcome.message;
  }

  /// Tutup shift dengan hasil terstruktur (laporan final + jenis kegagalan).
  ///
  /// Kegagalan tidak dilempar ke UI: layar perlu tahu apakah harus kembali ke
  /// langkah PIN, kembali ke hitung uang, atau berhenti sama sekali.
  Future<ShiftCloseOutcome> closeShiftDetailed({
    required String shiftId,
    required int closingCash,
    String? differenceReason,
    String? closingNotes,
    required String idempotencyKey,
    String? managerOverrideReason,
  }) async {
    try {
      final payload = await ref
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
      return ShiftCloseOutcome(
        payload: payload,
        report: ShiftCloseReport.tryParse(payload['close_report']),
        idempotentReplay: payload['idempotent_replay'] == true,
      );
    } catch (e) {
      AppLogger.error('Error closing shift: $e', tag: 'CashShiftProvider');
      return _failure(e);
    }
  }

  /// Pratinjau laporan (read-only). `null` + pesan bila server menolak.
  Future<({ShiftClosePreview? preview, String? error})> previewClose({
    required String shiftId,
    required int closingCash,
  }) async {
    try {
      final preview = await ref
          .read(cashShiftRepositoryProvider)
          .previewClose(shiftId: shiftId, closingCash: closingCash);
      return (preview: preview, error: null);
    } catch (e) {
      AppLogger.error(
        'Error previewing shift close: $e',
        tag: 'CashShiftProvider',
      );
      return (preview: null, error: userMessage(e));
    }
  }

  void _invalidateAll() {
    ref.invalidateSelf();
    ref.invalidate(activeShiftProvider);
    ref.invalidate(shiftHistoryProvider);
    ref.invalidate(productsProvider);
    ref.invalidate(authorizedRegistersProvider);
  }

  /// Pesan + jenis kegagalan dari exception Supabase.
  ///
  /// Jenis kegagalan diputuskan dari kode galat, bukan dari pencarian angka di
  /// dalam teks. Pesan yang ditampilkan selalu bahasa Indonesia.
  ShiftCloseOutcome _failure(Object error) {
    if (isNetworkError(error)) {
      return const ShiftCloseOutcome(
        failure: ShiftCloseFailureKind.offline,
        message:
            'Tutup kasir membutuhkan koneksi internet. Sambungkan perangkat '
            'lalu coba lagi.',
      );
    }

    final code = errorCode(error);
    final message = userMessage(error);

    if (code == '42501') {
      return ShiftCloseOutcome(
        failure: message.toLowerCase().contains('pin')
            ? ShiftCloseFailureKind.pinRejected
            : ShiftCloseFailureKind.permissionDenied,
        message: message,
      );
    }

    if (code == '23514') {
      return ShiftCloseOutcome(
        failure: ShiftCloseFailureKind.differenceReasonRequired,
        message: message,
      );
    }

    if (code == '0A000') {
      return ShiftCloseOutcome(
        failure: ShiftCloseFailureKind.conflict,
        message: message,
      );
    }

    return ShiftCloseOutcome(
      failure: ShiftCloseFailureKind.unknown,
      message: message,
    );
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

/// Laporan tutup shift beku untuk cetak ulang (`get_shift_close_report`).
final shiftCloseReportProvider = FutureProvider.autoDispose
    .family<ShiftCloseReportEnvelope, String>((ref, shiftId) async {
      ref.watch(authEpochProvider);
      return ref.read(cashShiftRepositoryProvider).fetchCloseReport(shiftId);
    });
