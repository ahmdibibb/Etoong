import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/cash_shift/repositories/cash_shift_repository.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/providers/register_provider.dart';

const _selectedRegister = Register(
  id: 'register-b',
  storeId: 'store-a',
  code: 'REG-02',
  name: 'Kasir Belakang',
  isActive: true,
);

class _SelectedRegister extends SelectedRegisterNotifier {
  @override
  Future<Register?> build() async => _selectedRegister;
}

class _RecordingCashShiftRepository extends CashShiftRepository {
  String? requestedRegisterId;

  @override
  Future<CashShift?> fetchActiveShift(String registerId) async {
    requestedRegisterId = registerId;
    return null;
  }
}

class _AlreadyClosedRepository extends _RecordingCashShiftRepository {
  int reads = 0;

  @override
  Future<CashShift?> fetchActiveShift(String registerId) async {
    reads++;
    return reads == 1
        ? CashShift(
            id: 'kasir-uji',
            storeId: 'store-a',
            registerId: registerId,
            shiftNumber: 'SH-01',
            status: 'open',
            openingCash: 0,
            openedAt: DateTime(2026, 11, 26),
          )
        : null;
  }

  @override
  Future<Map<String, dynamic>> closeShift({
    required String shiftId,
    required int closingCash,
    String? differenceReason,
    String? closingNotes,
    required String idempotencyKey,
    String? managerOverrideReason,
  }) async => throw const PostgrestException(
    message: 'Kasir sudah ditutup.',
    code: '0A000',
  );
}

/// Meniru `RAISE EXCEPTION` di `open_cash_shift_v2`: kode `P0001` dan teks
/// yang menyertakan UUID shift yang menghalangi.
class _RejectingOpenRepository extends CashShiftRepository {
  _RejectingOpenRepository(this.message);

  final String message;

  @override
  Future<CashShift?> fetchActiveShift(String registerId) async => null;

  @override
  Future<Map<String, dynamic>> openShift({
    required String registerId,
    required int openingCash,
    String? notes,
    required String idempotencyKey,
  }) async {
    throw PostgrestException(message: message, code: 'P0001');
  }
}

class _ExpiredPinRepository extends CashShiftRepository {
  @override
  Future<Map<String, dynamic>> closeShift({
    required String shiftId,
    required int closingCash,
    String? differenceReason,
    String? closingNotes,
    required String idempotencyKey,
    String? managerOverrideReason,
  }) async {
    expect(managerOverrideReason, isNull);
    throw const PostgrestException(
      message: 'Verifikasi PIN diperlukan',
      code: '42501',
    );
  }
}

Future<String?> _openWith(String serverMessage) async {
  final container = ProviderContainer(
    overrides: [
      selectedRegisterProvider.overrideWith(_SelectedRegister.new),
      cashShiftRepositoryProvider.overrideWithValue(
        _RejectingOpenRepository(serverMessage),
      ),
    ],
  );
  addTearDown(container.dispose);
  await container.read(selectedRegisterProvider.future);
  return container
      .read(cashShiftActionsProvider.notifier)
      .openShift(openingCash: 100000, idempotencyKey: 'shift-open:test');
}

void main() {
  test('konflik sudah ditutup membuang status aktif lama', () async {
    final repository = _AlreadyClosedRepository();
    final container = ProviderContainer(
      overrides: [
        cashShiftRepositoryProvider.overrideWithValue(repository),
        selectedRegisterProvider.overrideWith(_SelectedRegister.new),
      ],
    );
    addTearDown(container.dispose);
    expect(await container.read(activeShiftProvider.future), isNotNull);
    final result = await container
        .read(cashShiftActionsProvider.notifier)
        .closeShiftDetailed(
          shiftId: 'kasir-uji',
          closingCash: 0,
          idempotencyKey: 'uji',
        );
    expect(result.ok, isFalse);
    expect(await container.read(activeShiftProvider.future), isNull);
  });
  test('bukti PIN kedaluwarsa kembali ke langkah PIN', () async {
    final container = ProviderContainer(
      overrides: [
        cashShiftRepositoryProvider.overrideWithValue(_ExpiredPinRepository()),
      ],
    );
    addTearDown(container.dispose);
    final result = await container
        .read(cashShiftActionsProvider.notifier)
        .closeShiftDetailed(
          shiftId: 'kasir-uji',
          closingCash: 0,
          idempotencyKey: 'tutup-uji',
        );
    expect(result.failure, ShiftCloseFailureKind.pinRejected);
  });
  group('buka kasir ditolak server', () {
    test('konflik laci terbuka menampilkan pesan pendek', () async {
      final message = await _openWith(
        'Kasir sudah terbuka di laci ini. Muat ulang untuk melihatnya.',
      );
      expect(message, 'Kasir sudah terbuka di laci ini.');
    });

    test('pesan bisnis lain yang bersih tetap diteruskan apa adanya', () async {
      final message = await _openWith(
        'Register wajib dan kas awal tidak boleh negatif',
      );
      expect(message, 'Register wajib dan kas awal tidak boleh negatif');
    });
  });

  test('active shift dimuat untuk register yang dipilih', () async {
    final repository = _RecordingCashShiftRepository();
    final container = ProviderContainer(
      overrides: [
        selectedRegisterProvider.overrideWith(_SelectedRegister.new),
        cashShiftRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);

    expect(await container.read(activeShiftProvider.future), isNull);
    expect(repository.requestedRegisterId, _selectedRegister.id);
  });
}
