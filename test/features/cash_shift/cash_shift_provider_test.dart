import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

void main() {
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
