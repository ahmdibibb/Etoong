import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:etoong/models/profile.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/services/register_service.dart';

class FakeRegisterService extends RegisterService {
  List<Register> snapshot = [];
  int fetchCount = 0;

  @override
  Future<List<Register>> fetchRegisters({bool includeInactive = false}) async {
    fetchCount += 1;
    return snapshot;
  }
}

Register register(String id, {String storeId = 'store-a', bool active = true}) {
  return Register(
    id: id,
    storeId: storeId,
    code: id == 'register-a' ? 'REG-01' : 'REG-02',
    name: id == 'register-a' ? 'Kasir Utama' : 'Kasir Belakang',
    isActive: active,
  );
}

ProviderContainer containerFor({
  required FakeRegisterService service,
  required String userId,
  required String storeId,
}) {
  return ProviderContainer(
    overrides: [
      currentUserIdProvider.overrideWithValue(userId),
      profileProvider.overrideWith(
        (ref) async => Profile(
          id: userId,
          fullName: 'Kasir',
          email: '$userId@example.com',
          storeId: storeId,
          createdAt: DateTime.utc(2026, 1, 1),
        ),
      ),
      registerServiceProvider.overrideWithValue(service),
    ],
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'binding bertahan setelah provider dibuat ulang pada scope yang sama',
    () async {
      final service = FakeRegisterService()
        ..snapshot = [register('register-a'), register('register-b')];
      final first = containerFor(
        service: service,
        userId: 'user-a',
        storeId: 'store-a',
      );
      addTearDown(first.dispose);

      await first.read(selectedRegisterProvider.future);
      await first
          .read(selectedRegisterProvider.notifier)
          .select(register('register-b'));
      expect(
        first.read(selectedRegisterProvider).requireValue?.id,
        'register-b',
      );

      first.dispose();
      final restarted = containerFor(
        service: service,
        userId: 'user-a',
        storeId: 'store-a',
      );
      addTearDown(restarted.dispose);

      expect(
        (await restarted.read(selectedRegisterProvider.future))?.id,
        'register-b',
      );
    },
  );

  test(
    'binding terisolasi per akun dan cabang pada instalasi yang sama',
    () async {
      final binding = RegisterBindingStore();
      await binding.saveBinding(
        userId: 'user-a',
        storeId: 'store-a',
        registerId: 'register-a',
      );
      await binding.saveBinding(
        userId: 'user-a',
        storeId: 'store-b',
        registerId: 'register-b',
      );

      expect(
        await binding.readBinding(userId: 'user-a', storeId: 'store-a'),
        'register-a',
      );
      expect(
        await binding.readBinding(userId: 'user-a', storeId: 'store-b'),
        'register-b',
      );
      expect(
        await binding.readBinding(userId: 'user-b', storeId: 'store-a'),
        isNull,
      );
    },
  );

  test('binding stale dibersihkan tanpa menghapus saved-order scope', () async {
    SharedPreferences.setMockInitialValues({
      'u_user-a_s_store-a_saved_orders': '[{"id":"pending-1"}]',
    });
    final service = FakeRegisterService()..snapshot = [register('register-a')];
    final binding = RegisterBindingStore();
    await binding.saveBinding(
      userId: 'user-a',
      storeId: 'store-a',
      registerId: 'register-gone',
    );
    final container = containerFor(
      service: service,
      userId: 'user-a',
      storeId: 'store-a',
    );
    addTearDown(container.dispose);

    expect(await container.read(selectedRegisterProvider.future), isNull);
    expect(
      await binding.readBinding(userId: 'user-a', storeId: 'store-a'),
      isNull,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('u_user-a_s_store-a_saved_orders'),
      '[{"id":"pending-1"}]',
    );
  });
}
