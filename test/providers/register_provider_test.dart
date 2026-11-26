import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:etoong/models/profile.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/services/register_service.dart';

class FakeRegisterService extends RegisterService {
  List<Register> snapshot = [];
  int fetchCount = 0;
  final List<bool> includeInactiveCalls = [];
  final List<String> deactivatedIds = [];
  int createCount = 0;
  bool failNextInactiveFetch = false;

  @override
  Future<List<Register>> fetchRegisters({bool includeInactive = false}) async {
    fetchCount += 1;
    includeInactiveCalls.add(includeInactive);
    if (includeInactive && failNextInactiveFetch) {
      failNextInactiveFetch = false;
      throw Exception('refresh register gagal');
    }
    return snapshot
        .where((item) => includeInactive || item.isActive)
        .toList(growable: false);
  }

  @override
  Future<Register> createRegister({
    required String code,
    required String name,
  }) async {
    createCount += 1;
    final created = Register(
      id: 'register-new',
      storeId: 'store-a',
      code: code,
      name: name,
      isActive: true,
    );
    snapshot = [...snapshot, created];
    return created;
  }

  @override
  Future<void> setRegisterActive({
    required String registerId,
    required bool isActive,
    String? reason,
  }) async {
    if (!isActive) deactivatedIds.add(registerId);
    snapshot = [
      for (final item in snapshot)
        if (item.id == registerId)
          Register(
            id: item.id,
            storeId: item.storeId,
            code: item.code,
            name: item.name,
            isActive: isActive,
            activeShiftId: item.activeShiftId,
            activeShiftOwnerId: item.activeShiftOwnerId,
          )
        else
          item,
    ];
  }
}

class TestStoreAccessNotifier extends StoreAccessNotifier {
  TestStoreAccessNotifier(this.role);

  final String role;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: Perm.rolePermissions[role]!.toSet());
}

Register register(
  String id, {
  String storeId = 'store-a',
  bool active = true,
  String? activeShiftId,
}) {
  return Register(
    id: id,
    storeId: storeId,
    code: id == 'register-a' ? 'REG-01' : 'REG-02',
    name: id == 'register-a' ? 'Kasir Utama' : 'Kasir Belakang',
    isActive: active,
    activeShiftId: activeShiftId,
  );
}

ProviderContainer containerFor({
  required FakeRegisterService service,
  required String userId,
  required String storeId,
  String role = StoreRole.owner,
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
      storeAccessProvider.overrideWith(() => TestStoreAccessNotifier(role)),
    ],
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'orang kedua memakai laci yang dipilih di perangkat dan cabang yang sama',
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
        userId: 'user-b',
        storeId: 'store-a',
      );
      addTearDown(restarted.dispose);

      expect(
        (await restarted.read(selectedRegisterProvider.future))?.id,
        'register-b',
      );
    },
  );

  test('binding terisolasi per cabang, bukan per akun', () async {
    final binding = RegisterBindingStore();
    await binding.saveBinding(storeId: 'store-a', registerId: 'register-a');
    await binding.saveBinding(storeId: 'store-b', registerId: 'register-b');

    expect(await binding.readBinding(storeId: 'store-a'), 'register-a');
    expect(await binding.readBinding(storeId: 'store-b'), 'register-b');
    expect(await binding.readBinding(storeId: 'store-c'), isNull);
  });

  test('binding stale dibersihkan tanpa menghapus saved-order scope', () async {
    SharedPreferences.setMockInitialValues({
      'u_user-a_s_store-a_saved_orders': '[{"id":"pending-1"}]',
    });
    final service = FakeRegisterService()
      ..snapshot = [register('register-a'), register('register-b')];
    final binding = RegisterBindingStore();
    await binding.saveBinding(storeId: 'store-a', registerId: 'register-gone');
    final container = containerFor(
      service: service,
      userId: 'user-a',
      storeId: 'store-a',
    );
    addTearDown(container.dispose);

    expect(await container.read(selectedRegisterProvider.future), isNull);
    expect(await binding.readBinding(storeId: 'store-a'), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('u_user-a_s_store-a_saved_orders'),
      '[{"id":"pending-1"}]',
    );
  });

  test('satu laci aktif langsung dipakai tanpa pilihan manual', () async {
    final service = FakeRegisterService()
      ..snapshot = [
        register('register-a'),
        register('register-b', active: false),
      ];
    final container = containerFor(
      service: service,
      userId: 'user-a',
      storeId: 'store-a',
    );
    addTearDown(container.dispose);

    expect(
      (await container.read(selectedRegisterProvider.future))?.id,
      'register-a',
    );
  });

  test('management memuat register aktif dan nonaktif', () async {
    final service = FakeRegisterService()
      ..snapshot = [
        register('register-a'),
        register('register-b', active: false),
      ];
    final container = containerFor(
      service: service,
      userId: 'user-a',
      storeId: 'store-a',
    );
    addTearDown(container.dispose);

    final registers = await container.read(registerManagementProvider.future);

    expect(registers.map((item) => item.id), ['register-a', 'register-b']);
    expect(service.includeInactiveCalls, [true]);
  });

  test('management tidak mengambil data tanpa shift.manage', () async {
    final service = FakeRegisterService()..snapshot = [register('register-a')];
    final container = containerFor(
      service: service,
      userId: 'user-a',
      storeId: 'store-a',
      role: StoreRole.cashier,
    );
    addTearDown(container.dispose);

    expect(await container.read(registerManagementProvider.future), isEmpty);
    expect(service.fetchCount, 0);
  });

  test('management menolak deaktivasi register dengan shift terbuka', () async {
    final openRegister = register('register-a', activeShiftId: 'shift-open');
    final service = FakeRegisterService()..snapshot = [openRegister];
    final container = containerFor(
      service: service,
      userId: 'user-a',
      storeId: 'store-a',
    );
    addTearDown(container.dispose);
    await container.read(registerManagementProvider.future);

    final error = await container
        .read(registerManagementProvider.notifier)
        .setActive(
          register: openRegister,
          isActive: false,
          reason: 'Perawatan',
        );

    expect(error, contains('kasir masih terbuka'));
    expect(service.deactivatedIds, isEmpty);
  });

  test('mutasi menyegarkan daftar aktif dan binding perangkat', () async {
    final selected = register('register-a');
    final service = FakeRegisterService()..snapshot = [selected];
    final container = containerFor(
      service: service,
      userId: 'user-a',
      storeId: 'store-a',
    );
    addTearDown(container.dispose);

    await container.read(registerManagementProvider.future);
    await container.read(selectedRegisterProvider.future);
    await container.read(selectedRegisterProvider.notifier).select(selected);

    final error = await container
        .read(registerManagementProvider.notifier)
        .setActive(
          register: selected,
          isActive: false,
          reason: 'Perawatan perangkat',
        );

    expect(error, isNull);
    expect(service.deactivatedIds, ['register-a']);
    expect(await container.read(authorizedRegistersProvider.future), isEmpty);
    expect(await container.read(selectedRegisterProvider.future), isNull);
  });

  test(
    'mutasi sukses tetap menyegarkan binding saat refresh management gagal',
    () async {
      final selected = register('register-a');
      final service = FakeRegisterService()..snapshot = [selected];
      final container = containerFor(
        service: service,
        userId: 'user-a',
        storeId: 'store-a',
      );
      addTearDown(container.dispose);

      await container.read(registerManagementProvider.future);
      await container.read(selectedRegisterProvider.future);
      await container.read(selectedRegisterProvider.notifier).select(selected);
      service.failNextInactiveFetch = true;

      final error = await container
          .read(registerManagementProvider.notifier)
          .setActive(
            register: selected,
            isActive: false,
            reason: 'Perawatan perangkat',
          );

      expect(error, isNull);
      expect(service.deactivatedIds, ['register-a']);
      expect(container.read(registerManagementProvider).hasError, isTrue);
      expect(await container.read(authorizedRegistersProvider.future), isEmpty);
      expect(await container.read(selectedRegisterProvider.future), isNull);
    },
  );

  test('create memuat ulang snapshot management', () async {
    final service = FakeRegisterService()..snapshot = [register('register-a')];
    final container = containerFor(
      service: service,
      userId: 'user-a',
      storeId: 'store-a',
    );
    addTearDown(container.dispose);
    await container.read(registerManagementProvider.future);

    final error = await container
        .read(registerManagementProvider.notifier)
        .create(code: 'reg-03', name: 'Kasir Teras');

    expect(error, isNull);
    expect(service.createCount, 1);
    expect(
      container.read(registerManagementProvider).requireValue.last.label,
      'REG-03 · Kasir Teras',
    );
  });

  test('manager tanpa store.settings tidak dapat membuat register', () async {
    final service = FakeRegisterService()..snapshot = [register('register-a')];
    final container = containerFor(
      service: service,
      userId: 'user-a',
      storeId: 'store-a',
      role: StoreRole.manager,
    );
    addTearDown(container.dispose);
    await container.read(registerManagementProvider.future);

    final error = await container
        .read(registerManagementProvider.notifier)
        .create(code: 'reg-03', name: 'Kasir Teras');

    expect(error, 'Perubahan register memerlukan izin pengaturan toko.');
    expect(service.createCount, 0);
  });

  test(
    'manager tanpa store.settings tidak dapat menonaktifkan register',
    () async {
      final selected = register('register-a');
      final service = FakeRegisterService()..snapshot = [selected];
      final container = containerFor(
        service: service,
        userId: 'user-a',
        storeId: 'store-a',
        role: StoreRole.manager,
      );
      addTearDown(container.dispose);
      await container.read(registerManagementProvider.future);

      final error = await container
          .read(registerManagementProvider.notifier)
          .setActive(
            register: selected,
            isActive: false,
            reason: 'Perawatan perangkat',
          );

      expect(error, 'Perubahan register memerlukan izin pengaturan toko.');
      expect(service.deactivatedIds, isEmpty);
    },
  );

  test('izin gagal dibaca memblokir mutasi register', () async {
    final service = FakeRegisterService()..snapshot = [register('register-a')];
    final container = containerFor(
      service: service,
      userId: 'user-a',
      storeId: 'store-a',
    );
    addTearDown(container.dispose);
    await container.read(registerManagementProvider.future);
    await container.read(storeAccessProvider.future);

    // Fail-closed: nilai izin lama tidak dipakai saat refresh gagal.
    container.read(storeAccessProvider.notifier).state = AsyncValue.error(
      Exception('permission unavailable'),
      StackTrace.empty,
    );
    await Future<void>.delayed(Duration.zero);

    final error = await container
        .read(registerManagementProvider.notifier)
        .create(code: 'reg-03', name: 'Kasir Teras');

    expect(container.read(storeAccessProvider).hasValue, isTrue);
    expect(error, 'Perubahan register memerlukan izin pengaturan toko.');
    expect(service.createCount, 0);
  });
}
