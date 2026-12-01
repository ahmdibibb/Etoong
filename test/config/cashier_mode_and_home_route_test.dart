import 'dart:async';

import 'package:etoong/config/app_navigation.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/services/device_storage.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _UnavailableStorage extends FlutterSecureStorage {
  const _UnavailableStorage();

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => throw StateError('Penyimpanan tidak tersedia');
}

void main() {
  for (final (token, expected) in [('token-uji', true), (null, false)]) {
    test('mode perangkat dengan token $token adalah $expected', () async {
      final pending = Completer<String?>();
      final container = ProviderContainer.test(
        overrides: [deviceTokenProvider.overrideWith((_) => pending.future)],
      );
      expect(container.read(cashierModeProvider), isNull);
      pending.complete(token);
      await container.read(deviceTokenProvider.future);
      expect(container.read(cashierModeProvider), expected);
    });
  }

  test(
    'galat baca token tetap tidak diketahui meski startup berlanjut',
    () async {
      SharedPreferences.setMockInitialValues({
        'device_storage_installed': true,
      });
      final container = ProviderContainer.test(
        overrides: [
          deviceStorageProvider.overrideWithValue(
            DeviceStorage(storage: const _UnavailableStorage()),
          ),
        ],
      );
      expect(await container.read(deviceTokenOrNullProvider), isNull);
      expect(container.read(deviceTokenProvider).hasError, isTrue);
      expect(container.read(cashierModeProvider), isNull);
    },
  );

  for (final (role, route) in const [
    (StoreRole.owner, '/business'),
    (StoreRole.manager, '/dashboard'),
    (StoreRole.cashier, '/pos'),
    (StoreRole.warehouse, '/dashboard'),
    (StoreRole.staff, '/dashboard'),
  ]) {
    test('$role masuk ke $route', () {
      expect(
        homeRouteFor(
          StoreAccess(
            role: role,
            permissions: Perm.rolePermissions[role]!.toSet(),
          ),
        ),
        route,
      );
    });
  }

  test('owner di ruang kerja outlet masuk ke /dashboard', () {
    expect(
      homeRouteFor(
        StoreAccess(
          role: StoreRole.owner,
          permissions: Perm.rolePermissions[StoreRole.owner]!.toSet(),
        ),
        workspace: OwnerWorkspace.outlet,
      ),
      '/dashboard',
    );
  });

  test('tujuan POS mengikuti izin efektif, kecuali Pemilik dan Manajer', () {
    expect(
      homeRouteFor(const StoreAccess(role: StoreRole.cashier, permissions: {})),
      '/products',
    );
    expect(
      homeRouteFor(
        const StoreAccess(role: StoreRole.staff, permissions: {Perm.posSell}),
      ),
      '/pos',
    );
    expect(
      homeRouteFor(
        const StoreAccess(role: StoreRole.owner, permissions: {}),
        workspace: OwnerWorkspace.outlet,
      ),
      '/dashboard',
    );
    expect(
      homeRouteFor(const StoreAccess(role: StoreRole.manager, permissions: {})),
      '/dashboard',
    );
  });

  test('pemilik mengikuti ruang kerja pusat/outlet; manajer Cabang disembunyikan di mode kasir', () {
    List<String> routes(
      String role,
      bool? mode, {
      OwnerWorkspace workspace = OwnerWorkspace.outlet,
    }) => [
      for (final item in visibleDestinations(
        NavigationContext(
          access: StoreAccess(
            role: role,
            permissions: Perm.rolePermissions[role]!.toSet(),
          ),
          branches: [
            Branch(
              id: 'outlet',
              organizationId: 'usaha',
              organizationName: 'Usaha',
              name: 'Pusat',
              isActive: true,
              inventoryEnabled: true,
              role: role,
              isCurrent: true,
              canManage: true,
            ),
          ],
          isCashierMode: mode,
          workspace: workspace,
        ),
      ))
        ?item.destination.route,
    ];
    expect(
      routes(StoreRole.owner, false, workspace: OwnerWorkspace.pusat),
      containsAll(['/business', '/branches', '/reports', '/settings']),
    );
    expect(
      routes(StoreRole.owner, false, workspace: OwnerWorkspace.outlet),
      containsAll(['/dashboard', '/pos', '/settings']),
    );
    expect(
      routes(StoreRole.owner, true, workspace: OwnerWorkspace.outlet),
      containsAll(['/branches', '/dashboard', '/pos', '/settings']),
    );
    final managerOwnerMode = routes(StoreRole.manager, false);
    expect(managerOwnerMode, contains('/branches'));
    final withoutBranches = managerOwnerMode.where((r) => r != '/branches');
    expect(routes(StoreRole.manager, true), withoutBranches);
    expect(routes(StoreRole.manager, null), withoutBranches);
  });
}
