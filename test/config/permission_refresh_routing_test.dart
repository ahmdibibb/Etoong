import 'dart:async';

import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/screens/access/permission_gate_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Izin yang bisa ditahan di tengah `refresh()`, meniru polling 60 detik.
class _RefreshableAccessNotifier extends StoreAccessNotifier {
  _RefreshableAccessNotifier({this.gate});

  final Completer<void>? gate;
  int refreshCalls = 0;

  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: StoreRole.manager,
    permissions: {Perm.productsManage, Perm.posSell},
  );

  @override
  Future<void> refresh() async {
    refreshCalls++;
    state = const AsyncValue.loading();
    await gate?.future;
    state = const AsyncData(
      StoreAccess(
        role: StoreRole.manager,
        permissions: {Perm.productsManage, Perm.posSell},
      ),
    );
  }
}

/// Izin yang belum pernah termuat (cold start).
class _PendingAccessNotifier extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() => Completer<StoreAccess>().future;
}

class _BranchesNotifier extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [
    Branch(
      id: 'store-a',
      organizationId: 'org-a',
      organizationName: 'Usaha Keluarga',
      name: 'Cabang Utama',
      inventoryEnabled: true,
      isActive: true,
      role: StoreRole.manager,
      isCurrent: true,
      canManage: true,
    ),
  ];
}

class _CartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class _SettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeId: 'store-a',
    storeName: 'Cabang Utama',
    isLoaded: true,
  );
}

List<Override> _overrides({required StoreAccessNotifier Function() access}) => [
  currentUserProvider.overrideWithValue(null),
  currentUserIdProvider.overrideWithValue('user-a'),
  branchesProvider.overrideWith(_BranchesNotifier.new),
  cartProvider.overrideWith(_CartNotifier.new),
  settingsProvider.overrideWith(_SettingsNotifier.new),
  storeAccessProvider.overrideWith(access),
  profileProvider.overrideWith(
    (ref) async => Profile(
      id: 'user-a',
      fullName: 'Manajer',
      email: 'manager@example.com',
      storeId: 'store-a',
      createdAt: DateTime.utc(2026, 1, 1),
    ),
  ),
];

ProviderContainer _container({
  required StoreAccessNotifier Function() access,
  bool ready = true,
}) {
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      ..._overrides(access: access),
      if (ready)
        appAccessProvider.overrideWith((ref) async => AppAccessState.ready),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('refresh izin periodik tidak membuang isian formulir produk', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final gate = Completer<void>();
    final access = _RefreshableAccessNotifier(gate: gate);
    final container = _container(access: () => access);
    await container.read(appAccessProvider.future);
    await container.read(storeAccessProvider.future);

    final router = container.read(routerProvider);
    addTearDown(router.dispose);
    router.go('/products/create');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tambah Produk'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'Kopi Susu Aren');
    await tester.pump();
    expect(find.text('Kopi Susu Aren'), findsOneWidget);

    // Timer 60 detik di aplikasi memanggil refresh ini.
    unawaited(container.read(storeAccessProvider.notifier).refresh());
    await tester.pump();

    // Refresh berjalan: layar tidak boleh di-unmount ke gate loading.
    expect(access.refreshCalls, 1);
    expect(find.byType(PermissionGateScreen), findsNothing);
    expect(find.text('Tambah Produk'), findsOneWidget);
    expect(find.text('Kopi Susu Aren'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();

    expect(find.text('Tambah Produk'), findsOneWidget);
    expect(find.text('Kopi Susu Aren'), findsOneWidget);
  });

  testWidgets('cold start tanpa izin ditahan di gate loading', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = _container(access: _PendingAccessNotifier.new);
    await container.read(appAccessProvider.future);

    final router = container.read(routerProvider);
    addTearDown(router.dispose);
    router.go('/products/create');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();

    expect(
      router.routeInformationProvider.value.uri.path,
      '/permission-loading',
    );
    expect(find.byType(PermissionGateScreen), findsOneWidget);
    expect(find.textContaining('Memuat izin akses'), findsOneWidget);
  });
}
