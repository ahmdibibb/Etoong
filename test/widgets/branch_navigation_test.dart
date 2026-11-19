import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/widgets/app_drawer.dart';
import 'package:etoong/widgets/app_nav_rail.dart';

class NavigationBranchesNotifier extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [
    Branch(
      id: 'store-a',
      organizationId: 'organization-a',
      organizationName: 'Usaha Keluarga',
      name: 'Cabang Utama',
      address: 'Jl. Merdeka 1',
      phone: '021-555',
      businessType: 'retail_store',
      inventoryEnabled: true,
      isActive: true,
      role: 'owner',
      isCurrent: true,
      canManage: true,
    ),
  ];
}

class NavigationCartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class NavigationSettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeId: 'store-a',
    storeName: 'Nama lama settings',
  );
}

class NavigationAccessNotifier extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => StoreAccess(
    role: 'owner',
    permissions: Perm.rolePermissions['owner']!.toSet(),
  );
}

List<Override> navigationOverrides() => [
  currentUserProvider.overrideWithValue(null),
  branchesProvider.overrideWith(NavigationBranchesNotifier.new),
  cartProvider.overrideWith(NavigationCartNotifier.new),
  settingsProvider.overrideWith(NavigationSettingsNotifier.new),
  storeAccessProvider.overrideWith(NavigationAccessNotifier.new),
  hasEmailMembersProvider.overrideWithValue(true),
  profileProvider.overrideWith(
    (ref) async => Profile(
      id: 'user-a',
      fullName: 'Pemilik Toko',
      email: 'owner@example.com',
      storeId: 'store-a',
      createdAt: DateTime.utc(2026, 1, 1),
    ),
  ),
];

Future<void> pumpNavigationWidget(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(393, 852),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: navigationOverrides(),
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('drawer menampilkan cabang aktif dan akses kelola cabang', (
    tester,
  ) async {
    await pumpNavigationWidget(
      tester,
      const AppDrawer(currentRoute: '/branches'),
    );

    expect(find.text('Cabang aktif'), findsOneWidget);
    expect(find.text('Cabang Utama'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Cabang'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Cabang'), findsOneWidget);
  });

  testWidgets('rail tablet menyediakan destinasi cabang yang aktif', (
    tester,
  ) async {
    await pumpNavigationWidget(
      tester,
      const AppNavRail(currentRoute: '/branches'),
      size: const Size(800, 1280),
    );

    expect(find.text('Cabang'), findsOneWidget);
    final semantics = tester.getSemantics(find.text('Cabang'));
    expect(semantics.flagsCollection.isSelected.name, 'isTrue');
  });

  testWidgets('drawer dan rail memakai katalog tujuan yang sama', (
    tester,
  ) async {
    await pumpNavigationWidget(
      tester,
      const AppDrawer(currentRoute: '/dashboard'),
    );
    expect(find.text('Kasir'), findsOneWidget);
    expect(find.text('Produk'), findsOneWidget);

    await pumpNavigationWidget(
      tester,
      const AppNavRail(currentRoute: '/dashboard'),
      size: const Size(800, 1280),
    );
    expect(find.text('Akun Email'), findsOneWidget);
    expect(find.text('Riwayat Transaksi'), findsOneWidget);
    expect(find.text('Keluar Akun'), findsOneWidget);
  });

  testWidgets('route /branches membuka layar pengelolaan branch', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        ...navigationOverrides(),
        appAccessProvider.overrideWith((ref) async => AppAccessState.ready),
      ],
    );
    addTearDown(container.dispose);
    await container.read(appAccessProvider.future);
    final router = container.read(routerProvider);
    router.go('/branches');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cabang'), findsOneWidget);
    expect(find.text('Cabang aktif'), findsOneWidget);
  });

  testWidgets('drawer menyembunyikan menu berizin saat izin gagal dibaca', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: navigationOverrides());
    addTearDown(container.dispose);
    await container.read(storeAccessProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: AppDrawer(currentRoute: '/dashboard')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Kasir'), findsOneWidget);

    // Fail-closed: nilai izin lama tidak boleh dipakai saat refresh gagal.
    container.read(storeAccessProvider.notifier).state = AsyncValue.error(
      Exception('permission unavailable'),
      StackTrace.empty,
    );
    await tester.pumpAndSettle();

    expect(container.read(storeAccessProvider).hasValue, isTrue);
    expect(find.text('Kasir'), findsNothing);
    expect(find.text('Produk'), findsNothing);
  });

  testWidgets(
    'rail tablet menyembunyikan menu berizin saat izin gagal dibaca',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1280);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(overrides: navigationOverrides());
      addTearDown(container.dispose);
      await container.read(storeAccessProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: AppNavRail(currentRoute: '/dashboard')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kasir'), findsOneWidget);

      container.read(storeAccessProvider.notifier).state = AsyncValue.error(
        Exception('permission unavailable'),
        StackTrace.empty,
      );
      await tester.pumpAndSettle();

      expect(container.read(storeAccessProvider).hasValue, isTrue);
      expect(find.text('Kasir'), findsNothing);
    },
  );
}
