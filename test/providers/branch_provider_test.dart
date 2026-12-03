import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:etoong/models/branch.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/providers/auth_epoch_provider.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/services/branch_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Branch branch(String id, {bool isCurrent = false, bool canManage = false}) {
  return Branch(
    id: id,
    organizationId: 'organization-a',
    organizationName: 'Usaha Keluarga',
    name: id == 'store-a' ? 'Cabang Utama' : 'Cabang Barat',
    businessType: 'retail_store',
    inventoryEnabled: true,
    isActive: true,
    role: canManage ? 'owner' : 'cashier',
    isCurrent: isCurrent,
    canManage: canManage,
  );
}

class FakeBranchService extends BranchService {
  FakeBranchService({required this.activeStoreId});

  String activeStoreId;
  Object? switchError;
  Object? fetchError;
  Completer<void>? switchGate;
  Completer<void>? fetchGate;
  int fetchCount = 0;
  List<Branch> snapshot = [];

  @override
  Future<List<Branch>> fetchBranches() async {
    fetchCount += 1;
    if (fetchGate case final gate?) await gate.future;
    if (fetchError case final error?) throw error;
    return snapshot;
  }

  @override
  Future<Branch> switchActiveBranch(String branchId) async {
    if (switchError case final error?) throw error;
    if (switchGate case final gate?) await gate.future;
    activeStoreId = branchId;
    snapshot = [
      for (final item in snapshot)
        item.copyWith(isCurrent: item.id == branchId),
    ];
    return snapshot.singleWhere((item) => item.id == branchId);
  }

  @override
  Future<Branch> createBranch({
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
    String? province,
    String? city,
    bool? taxEnabled,
    double? taxRate,
  }) async {
    snapshot = [
      ...snapshot,
      Branch(
        id: 'store-new',
        organizationId: 'organization-a',
        organizationName: 'Usaha Keluarga',
        name: name,
        address: address,
        phone: phone,
        businessType: businessType,
        inventoryEnabled: inventoryEnabled,
        isActive: true,
        role: 'owner',
        isCurrent: false,
        canManage: true,
      ),
    ];
    return snapshot.last;
  }

  @override
  Future<void> updateBranch({
    required String branchId,
    required String name,
    String? address,
    String? phone,
    required String businessType,
    required bool inventoryEnabled,
    String? province,
    String? city,
    bool setRegion = false,
  }) async {
    lastUpdateSetRegion = setRegion;
    snapshot = [
      for (final item in snapshot)
        if (item.id == branchId)
          Branch(
            id: item.id,
            organizationId: item.organizationId,
            organizationName: item.organizationName,
            name: name,
            address: address,
            phone: phone,
            businessType: businessType,
            inventoryEnabled: inventoryEnabled,
            province: setRegion ? province : item.province,
            city: setRegion ? city : item.city,
            isActive: item.isActive,
            role: item.role,
            isCurrent: item.isCurrent,
            canManage: item.canManage,
          )
        else
          item,
    ];
  }

  bool? lastUpdateSetRegion;
}

class TestUserIdNotifier extends Notifier<String?> {
  @override
  String? build() => 'user-a';

  void setUser(String? userId) => state = userId;
}

final testUserIdProvider = NotifierProvider<TestUserIdNotifier, String?>(
  TestUserIdNotifier.new,
);

ProviderContainer createContainer({
  required FakeBranchService service,
  List<String>? events,
}) {
  return ProviderContainer(
    overrides: [
      currentUserIdProvider.overrideWith(
        (ref) => ref.watch(testUserIdProvider),
      ),
      profileProvider.overrideWith((ref) async {
        final userId = ref.read(currentUserIdProvider)!;
        events?.add('profile:${service.activeStoreId}');
        return Profile(
          id: userId,
          fullName: 'Kasir',
          email: '$userId@example.com',
          storeId: service.activeStoreId,
          createdAt: DateTime.utc(2026, 1, 1),
        );
      }),
      branchServiceProvider.overrideWithValue(service),
    ],
  );
}

void main() {
  test('Branch memetakan kontrak list_authorized_branches secara defensif', () {
    final parsed = Branch.fromJson({
      'id': 'store-a',
      'organization_id': 'organization-a',
      'organization_name': 'Usaha Keluarga',
      'name': 'Cabang Utama',
      'address': 'Jl. Merdeka 1',
      'phone': '021-555',
      'business_type': 'retail_store',
      'inventory_enabled': true,
      'is_active': true,
      'role': 'owner',
      'is_current': true,
      'can_manage': true,
    });

    expect(parsed.id, 'store-a');
    expect(parsed.organizationName, 'Usaha Keluarga');
    expect(parsed.name, 'Cabang Utama');
    expect(parsed.isCurrent, isTrue);
    expect(parsed.canManage, isTrue);
  });

  test('Branch menerima legacy branch yang belum memiliki organization', () {
    final parsed = Branch.fromJson({
      'id': 'store-legacy',
      'organization_id': null,
      'organization_name': null,
      'name': 'Toko Lama',
      'inventory_enabled': false,
      'is_active': true,
      'role': 'staff',
      'is_current': true,
      'can_manage': false,
    });

    expect(parsed.organizationId, isNull);
    expect(parsed.organizationName, '');
    expect(parsed.name, 'Toko Lama');
  });

  test('daftar branch berasal dari service untuk user aktif', () async {
    final service = FakeBranchService(activeStoreId: 'store-a')
      ..snapshot = [
        branch('store-a', isCurrent: true, canManage: true),
        branch('store-b', canManage: true),
      ];
    final container = createContainer(service: service);
    addTearDown(container.dispose);

    final branches = await container.read(branchesProvider.future);

    expect(branches.map((item) => item.id), ['store-a', 'store-b']);
    expect(branches.singleWhere((item) => item.isCurrent).id, 'store-a');
  });

  test(
    'switch sukses memuat profile baru sebelum epoch dan memuat ulang daftar',
    () async {
      final events = <String>[];
      final service = FakeBranchService(activeStoreId: 'store-a')
        ..snapshot = [
          branch('store-a', isCurrent: true, canManage: true),
          branch('store-b', canManage: true),
        ];
      final container = createContainer(service: service, events: events);
      addTearDown(container.dispose);
      await container.read(profileProvider.future);
      await container.read(branchesProvider.future);
      container.listen<int>(authEpochProvider, (previous, next) {
        events.add('epoch:$next');
      });
      events.clear();

      final error = await container
          .read(branchesProvider.notifier)
          .switchBranch('store-b');

      expect(error, isNull);
      expect(container.read(authEpochProvider), 1);
      expect(
        (await container.read(profileProvider.future))?.storeId,
        'store-b',
      );
      expect(
        container
            .read(branchesProvider)
            .requireValue
            .singleWhere((item) => item.isCurrent)
            .id,
        'store-b',
      );
      expect(events, ['profile:store-b', 'epoch:1']);
    },
  );

  test('switch gagal mempertahankan profile, epoch, dan daftar lama', () async {
    final events = <String>[];
    final service = FakeBranchService(activeStoreId: 'store-a')
      ..snapshot = [
        branch('store-a', isCurrent: true, canManage: true),
        branch('store-b', canManage: true),
      ]
      ..switchError = const PostgrestException(
        message: 'Akses branch ditolak',
        code: '42501',
      );
    final container = createContainer(service: service, events: events);
    addTearDown(container.dispose);
    await container.read(profileProvider.future);
    await container.read(branchesProvider.future);
    events.clear();

    final error = await container
        .read(branchesProvider.notifier)
        .switchBranch('store-b');

    expect(error, 'Anda tidak berhak melakukan tindakan ini.');
    expect(error, isNot(contains('Akses branch ditolak')));
    expect(container.read(authEpochProvider), 0);
    expect((await container.read(profileProvider.future))?.storeId, 'store-a');
    expect(
      container
          .read(branchesProvider)
          .requireValue
          .singleWhere((item) => item.isCurrent)
          .id,
      'store-a',
    );
    expect(events, isEmpty);
  });

  test('switch paralel kedua ditolak tanpa mengubah scope', () async {
    final service = FakeBranchService(activeStoreId: 'store-a')
      ..snapshot = [
        branch('store-a', isCurrent: true, canManage: true),
        branch('store-b', canManage: true),
      ]
      ..switchGate = Completer<void>();
    final container = createContainer(service: service);
    addTearDown(container.dispose);
    await container.read(branchesProvider.future);

    final first = container
        .read(branchesProvider.notifier)
        .switchBranch('store-b');
    final second = await container
        .read(branchesProvider.notifier)
        .switchBranch('store-a');

    expect(second, 'Perpindahan branch sedang diproses.');
    expect(container.read(authEpochProvider), 0);
    service.switchGate!.complete();
    expect(await first, isNull);
    expect(container.read(authEpochProvider), 1);
  });

  test('completion dari sesi lama tidak mengubah scope sesi baru', () async {
    final events = <String>[];
    final service = FakeBranchService(activeStoreId: 'store-a')
      ..snapshot = [
        branch('store-a', isCurrent: true, canManage: true),
        branch('store-b', canManage: true),
      ]
      ..switchGate = Completer<void>();
    final container = createContainer(service: service, events: events);
    addTearDown(container.dispose);
    await container.read(profileProvider.future);
    await container.read(branchesProvider.future);
    events.clear();

    final pending = container
        .read(branchesProvider.notifier)
        .switchBranch('store-b');
    container.read(testUserIdProvider.notifier).setUser('user-b');
    await container.read(branchesProvider.future);
    service.switchGate!.complete();

    expect(await pending, 'Sesi berubah sebelum perpindahan branch selesai.');
    expect(container.read(authEpochProvider), 0);
    expect(events, isEmpty);
  });

  test('refresh paralel tidak menumpuk permintaan daftar branch', () async {
    final service = FakeBranchService(activeStoreId: 'store-a')
      ..snapshot = [branch('store-a', isCurrent: true, canManage: true)];
    final container = createContainer(service: service);
    addTearDown(container.dispose);
    await container.read(branchesProvider.future);

    service.fetchGate = Completer<void>();
    final first = container.read(branchesProvider.notifier).refresh();
    final second = container.read(branchesProvider.notifier).refresh();
    service.fetchGate!.complete();
    await Future.wait([first, second]);

    expect(container.read(branchesProvider).requireValue, hasLength(1));
    expect(service.fetchCount, 2, reason: 'satu build awal + satu refresh');
  });

  test('create branch memuat ulang daftar server', () async {
    final service = FakeBranchService(activeStoreId: 'store-a')
      ..snapshot = [branch('store-a', isCurrent: true, canManage: true)];
    final container = createContainer(service: service);
    addTearDown(container.dispose);
    await container.read(branchesProvider.future);

    final id = await container
        .read(branchesProvider.notifier)
        .createBranch(
          name: 'Cabang Selatan',
          address: 'Jl. Selatan 2',
          phone: '021-777',
          businessType: 'services',
          inventoryEnabled: false,
        );

    expect(id, 'store-new');
    final created = container
        .read(branchesProvider)
        .requireValue
        .singleWhere((item) => item.id == 'store-new');
    expect(created.name, 'Cabang Selatan');
    expect(created.businessType, 'services');
  });

  test('id outlet tetap dikembalikan saat daftar gagal dimuat ulang', () async {
    final service = FakeBranchService(activeStoreId: 'store-a')
      ..snapshot = [branch('store-a', isCurrent: true, canManage: true)];
    final container = createContainer(service: service, events: []);
    addTearDown(container.dispose);
    await container.read(branchesProvider.future);
    service.fetchError = TimeoutException('daftar belum tersedia');

    final notifier = container.read(branchesProvider.notifier);
    final id = await notifier.createBranch(
      name: 'Outlet Baru',
      businessType: 'services',
      inventoryEnabled: false,
    );
    expect(id, 'store-new');
    expect(container.read(branchesProvider).requireValue.single.id, 'store-a');
    service.fetchError = null;
    await notifier.reloadForBranchWizard();
    expect(container.read(branchesProvider).requireValue.last.id, id);
  });

  test('update branch memuat nilai canonical dari server', () async {
    final service = FakeBranchService(activeStoreId: 'store-a')
      ..snapshot = [branch('store-a', isCurrent: true, canManage: true)];
    final container = createContainer(service: service);
    addTearDown(container.dispose);
    await container.read(branchesProvider.future);

    final error = await container
        .read(branchesProvider.notifier)
        .updateBranch(
          branchId: 'store-a',
          name: 'Cabang Pusat',
          address: 'Jl. Pusat 3',
          phone: '021-888',
          businessType: 'minimarket',
          inventoryEnabled: true,
          province: 'Jawa Barat',
          city: 'Kota Bandung',
          setRegion: true,
        );

    expect(error, isNull);
    expect(service.lastUpdateSetRegion, isTrue);
    final updated = container.read(branchesProvider).requireValue.single;
    expect(updated.name, 'Cabang Pusat');
    expect(updated.address, 'Jl. Pusat 3');
    expect(updated.businessType, 'minimarket');
    expect(updated.province, 'Jawa Barat');
    expect(updated.city, 'Kota Bandung');
  });
}
