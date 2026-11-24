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
  group('buka shift ditolak server', () {
    const blockingShift = '7f1c2a9e-4b3d-4e8f-9a21-0c5d6e7f8a9b';

    test(
      'kasir yang masih punya shift terbuka diberi tahu alasannya',
      () async {
        final message = await _openWith(
          'Kasir sudah memiliki shift aktif ($blockingShift)',
        );
        expect(message, isNot('Terjadi kesalahan. Coba lagi.'));
        expect(message, contains('shift terbuka'));
        expect(message, isNot(contains(blockingShift)));
      },
    );

    test(
      'register yang sudah punya shift terbuka diberi tahu alasannya',
      () async {
        final message = await _openWith(
          'Register sudah memiliki shift aktif ($blockingShift)',
        );
        expect(message, isNot('Terjadi kesalahan. Coba lagi.'));
        expect(message, contains('Register ini'));
        expect(message, isNot(contains(blockingShift)));
      },
    );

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
