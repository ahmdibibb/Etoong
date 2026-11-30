import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/widgets/permission_gate_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

StoreAccess accessFor(String role) =>
    StoreAccess(role: role, permissions: Perm.rolePermissions[role]!.toSet());

/// Menghasilkan `AsyncValue` yang sama dengan state nyata saat `refresh()`
/// berjalan atau gagal: Riverpod 3 mempertahankan nilai terakhir. Dibuat lewat
/// notifier sungguhan supaya test tidak bergantung pada API internal.
final _seedAccessProvider = Provider<StoreAccess>(
  (ref) => throw UnimplementedError('seed belum di-override'),
);

class _ProbeAccessNotifier extends AsyncNotifier<StoreAccess> {
  @override
  Future<StoreAccess> build() async => ref.watch(_seedAccessProvider);

  void startRefresh() => state = const AsyncValue.loading();

  void failRefresh() => state = AsyncValue.error(
    Exception('permission unavailable'),
    StackTrace.empty,
  );
}

final _probeAccessProvider =
    AsyncNotifierProvider<_ProbeAccessNotifier, StoreAccess>(
      _ProbeAccessNotifier.new,
    );

final _seedBranchesProvider = Provider<List<Branch>>(
  (ref) => throw UnimplementedError('seed belum di-override'),
);

class _ProbeBranchesNotifier extends AsyncNotifier<List<Branch>> {
  @override
  Future<List<Branch>> build() async => ref.watch(_seedBranchesProvider);

  void startRefresh() => state = const AsyncValue.loading();
}

final _probeBranchesProvider =
    AsyncNotifierProvider<_ProbeBranchesNotifier, List<Branch>>(
      _ProbeBranchesNotifier.new,
    );

Future<AsyncValue<List<Branch>>> _branchesRefreshState(
  List<Branch> seed,
) async {
  final container = ProviderContainer(
    overrides: [_seedBranchesProvider.overrideWithValue(seed)],
  );
  addTearDown(container.dispose);
  await container.read(_probeBranchesProvider.future);
  container.read(_probeBranchesProvider.notifier).startRefresh();
  return container.read(_probeBranchesProvider);
}

Future<AsyncValue<StoreAccess>> _refreshState(
  StoreAccess seed, {
  required bool fails,
}) async {
  final container = ProviderContainer(
    overrides: [_seedAccessProvider.overrideWithValue(seed)],
  );
  addTearDown(container.dispose);
  await container.read(_probeAccessProvider.future);
  final notifier = container.read(_probeAccessProvider.notifier);
  if (fails) {
    notifier.failRefresh();
  } else {
    notifier.startRefresh();
  }
  return container.read(_probeAccessProvider);
}

const singleManagedBranch = Branch(
  id: 'store-a',
  organizationId: 'organization-a',
  organizationName: 'Usaha A',
  name: 'Cabang A',
  inventoryEnabled: true,
  isActive: true,
  role: StoreRole.owner,
  isCurrent: true,
  canManage: true,
);

void main() {
  group('resolveRoutePermission', () {
    test('denies an operational route without its permission', () {
      final result = resolveRoutePermission(
        uri: Uri.parse('/reports'),
        access: AsyncData(accessFor(StoreRole.cashier)),
        branches: const AsyncData([singleManagedBranch]),
      );

      expect(result, RoutePermissionResolution.denied);
    });

    test('allows an operational route with its permission', () {
      final result = resolveRoutePermission(
        uri: Uri.parse('/reports'),
        access: AsyncData(accessFor(StoreRole.manager)),
        branches: const AsyncData([singleManagedBranch]),
      );

      expect(result, RoutePermissionResolution.allowed);
    });

    test('fails closed while access is loading', () {
      final result = resolveRoutePermission(
        uri: Uri.parse('/reports'),
        access: const AsyncLoading(),
        branches: const AsyncData([singleManagedBranch]),
      );

      expect(result, RoutePermissionResolution.loading);
    });

    test(
      'refresh in flight keeps resolving from the last known access',
      () async {
        final refreshing = await _refreshState(
          accessFor(StoreRole.manager),
          fails: false,
        );

        expect(refreshing.isLoading, isTrue);
        expect(refreshing.hasValue, isTrue);
        expect(
          resolveRoutePermission(
            uri: Uri.parse('/reports'),
            access: refreshing,
            branches: const AsyncData([singleManagedBranch]),
          ),
          RoutePermissionResolution.allowed,
        );
      },
    );

    test('refresh in flight never unmounts a route it would deny', () async {
      final refreshing = await _refreshState(
        accessFor(StoreRole.cashier),
        fails: false,
      );

      expect(
        resolveRoutePermission(
          uri: Uri.parse('/reports'),
          access: refreshing,
          branches: const AsyncData([singleManagedBranch]),
        ),
        RoutePermissionResolution.denied,
      );
    });

    test('failed refresh denies even when an old value is retained', () async {
      final failed = await _refreshState(
        accessFor(StoreRole.manager),
        fails: true,
      );

      expect(failed.hasValue, isTrue);
      expect(
        resolveRoutePermission(
          uri: Uri.parse('/reports'),
          access: failed,
          branches: const AsyncData([singleManagedBranch]),
        ),
        RoutePermissionResolution.error,
      );
    });

    test('branch refresh in flight keeps the route alive', () async {
      final refreshing = await _branchesRefreshState([singleManagedBranch]);

      expect(refreshing.isLoading, isTrue);
      expect(refreshing.hasValue, isTrue);
      expect(
        resolveRoutePermission(
          uri: Uri.parse('/branches'),
          access: AsyncData(accessFor(StoreRole.owner)),
          branches: refreshing,
        ),
        RoutePermissionResolution.allowed,
      );
    });

    test('fails closed when access loading fails', () {
      final result = resolveRoutePermission(
        uri: Uri.parse('/reports'),
        access: AsyncError(
          Exception('permission unavailable'),
          StackTrace.empty,
        ),
        branches: const AsyncData([singleManagedBranch]),
      );

      expect(result, RoutePermissionResolution.error);
    });

    test('branch route waits for branch context and then denies', () {
      final access = AsyncData(accessFor(StoreRole.warehouse));

      expect(
        resolveRoutePermission(
          uri: Uri.parse('/branches'),
          access: access,
          branches: const AsyncLoading(),
        ),
        RoutePermissionResolution.loading,
      );
      expect(
        resolveRoutePermission(
          uri: Uri.parse('/branches'),
          access: access,
          branches: const AsyncData([]),
        ),
        RoutePermissionResolution.denied,
      );
    });

    test('multi-branch member is allowed without canManage', () {
      const branches = [
        Branch(
          id: 'store-a',
          organizationId: 'organization-a',
          organizationName: 'Usaha A',
          name: 'Cabang A',
          inventoryEnabled: true,
          isActive: true,
          role: StoreRole.warehouse,
          isCurrent: true,
          canManage: false,
        ),
        Branch(
          id: 'store-b',
          organizationId: 'organization-a',
          organizationName: 'Usaha A',
          name: 'Cabang B',
          inventoryEnabled: true,
          isActive: true,
          role: StoreRole.warehouse,
          canManage: false,
          isCurrent: false,
        ),
      ];

      final result = resolveRoutePermission(
        uri: Uri.parse('/branches'),
        access: AsyncData(accessFor(StoreRole.warehouse)),
        branches: AsyncData(branches),
      );

      expect(result, RoutePermissionResolution.allowed);
    });

    test('unmanaged auth route does not require store access', () {
      final result = resolveRoutePermission(
        uri: Uri.parse('/login'),
        access: const AsyncLoading(),
        branches: const AsyncLoading(),
      );

      expect(result, RoutePermissionResolution.notManaged);
    });

    test('entry waits for permissions even without a protected operation', () {
      expect(
        resolveRoutePermission(
          uri: Uri.parse('/home'),
          access: const AsyncLoading(),
          branches: const AsyncLoading(),
        ),
        RoutePermissionResolution.loading,
      );
    });

    test(
      'entry ignores retained permission data while the role changes',
      () async {
        final access = await _refreshState(
          accessFor(StoreRole.owner),
          fails: false,
        );
        expect(
          resolveRoutePermission(
            uri: Uri.parse('/home'),
            access: access,
            branches: const AsyncData([]),
          ),
          RoutePermissionResolution.loading,
        );
      },
    );

    test('entry without a role is recoverable through the permission gate', () {
      expect(
        resolveRoutePermission(
          uri: Uri.parse('/home'),
          access: const AsyncData(StoreAccess.empty),
          branches: const AsyncData([]),
        ),
        RoutePermissionResolution.error,
      );
    });

    test('branch route denies paired device for non-owner roles', () {
      expect(
        resolveRoutePermission(
          uri: Uri.parse('/branches'),
          access: AsyncData(accessFor(StoreRole.manager)),
          branches: const AsyncLoading(),
          isCashierMode: true,
        ),
        RoutePermissionResolution.denied,
      );
      expect(
        resolveRoutePermission(
          uri: Uri.parse('/branches'),
          access: AsyncData(accessFor(StoreRole.manager)),
          branches: const AsyncData([singleManagedBranch]),
          isCashierMode: null,
        ),
        RoutePermissionResolution.notManaged,
      );
    });

    test('owner accesses branch route in cashier and unknown mode (K35)', () {
      expect(
        resolveRoutePermission(
          uri: Uri.parse('/branches'),
          access: AsyncData(accessFor(StoreRole.owner)),
          branches: const AsyncData([singleManagedBranch]),
          isCashierMode: true,
        ),
        RoutePermissionResolution.allowed,
      );
      expect(
        resolveRoutePermission(
          uri: Uri.parse('/branches'),
          access: AsyncData(accessFor(StoreRole.owner)),
          branches: const AsyncData([singleManagedBranch]),
          isCashierMode: null,
        ),
        RoutePermissionResolution.allowed,
      );
    });
  });

  testWidgets('permission error screen retries access loading', (tester) async {
    var retryCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: PermissionGateScreen.error(onRetry: () => retryCount++),
      ),
    );

    expect(
      find.textContaining('Izin akses belum dapat dimuat'),
      findsOneWidget,
    );
    await tester.tap(find.text('Coba lagi'));
    expect(retryCount, 1);
  });
}
