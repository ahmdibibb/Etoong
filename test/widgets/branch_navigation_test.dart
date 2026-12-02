import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/widgets/app_drawer.dart';

const _defaultNavigationBranches = [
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

class NavigationBranchesNotifier extends BranchesNotifier {
  NavigationBranchesNotifier([this.branches]);

  final List<Branch>? branches;

  @override
  Future<List<Branch>> build() async =>
      branches ?? _defaultNavigationBranches;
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
  NavigationAccessNotifier([this.role = 'owner']);

  final String role;

  @override
  Future<StoreAccess> build() async => StoreAccess(
    role: role,
    permissions: Perm.rolePermissions[role]!.toSet(),
  );
}

List<Override> navigationOverrides({
  String role = 'owner',
  List<Branch>? branches,
}) => [
  currentUserProvider.overrideWithValue(null),
  branchesProvider.overrideWith(() => NavigationBranchesNotifier(branches)),
  organizationBranchesProvider.overrideWith(
    (ref) async => branches ?? _defaultNavigationBranches,
  ),
  cartProvider.overrideWith(NavigationCartNotifier.new),
  settingsProvider.overrideWith(NavigationSettingsNotifier.new),
  storeAccessProvider.overrideWith(() => NavigationAccessNotifier(role)),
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
  String? deviceToken,
  FutureOr<String?> Function(Ref)? loadToken,
  String role = 'owner',
  List<Branch>? branches,
  OwnerWorkspace workspace = OwnerWorkspace.outlet,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      ...navigationOverrides(role: role, branches: branches),
      deviceTokenProvider.overrideWith(loadToken ?? (_) async => deviceToken),
    ],
  );
  addTearDown(container.dispose);
  if (workspace == OwnerWorkspace.outlet) {
    container.read(workspaceProvider.notifier).enterOutlet();
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('drawer menawarkan Keluar Kasir, bukan Keluar Akun', (
    tester,
  ) async {
    await pumpNavigationWidget(
      tester,
      const AppDrawer(),
      deviceToken: 'perangkat-uji',
    );
    await tester.scrollUntilVisible(
      find.text('Keluar Kasir'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(AppDrawer),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Keluar Kasir'), findsOneWidget);
    expect(find.text('Keluar Akun'), findsNothing);
  });

  testWidgets('drawer menampilkan cabang aktif dan akses kelola cabang', (
    tester,
  ) async {
    await pumpNavigationWidget(
      tester,
      const AppDrawer(currentRoute: '/branches'),
      workspace: OwnerWorkspace.pusat,
    );

    expect(find.text('Ringkasan Usaha'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Cabang'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Cabang'), findsOneWidget);
  });

  testWidgets('drawer tablet menandai tujuan cabang yang aktif', (
    tester,
  ) async {
    await pumpNavigationWidget(
      tester,
      const AppDrawer(currentRoute: '/branches'),
      size: const Size(1280, 800),
      workspace: OwnerWorkspace.pusat,
    );
    await tester.scrollUntilVisible(
      find.text('Cabang'),
      300,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('Cabang'), findsOneWidget);
    final semantics = tester.getSemantics(find.text('Cabang'));
    expect(semantics.flagsCollection.isSelected.name, 'isTrue');
  });

  testWidgets('label panjang di drawer tablet tampil utuh dalam satu baris', (
    tester,
  ) async {
    await pumpNavigationWidget(
      tester,
      const AppDrawer(currentRoute: '/dashboard'),
      size: const Size(1280, 800),
      role: StoreRole.manager,
    );
    await tester.scrollUntilVisible(
      find.text('Riwayat Transaksi'),
      300,
      scrollable: find.byType(Scrollable).first,
    );

    for (final label in ['Kategori Produk', 'Riwayat Transaksi']) {
      final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
      expect(
        paragraph.didExceedMaxLines,
        isFalse,
        reason: '"$label" terpotong',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('drawer ponsel dan tablet memakai katalog tujuan yang sama', (
    tester,
  ) async {
    Future<Set<String>> labels(Size size) async {
      // Bongkar pohon lebih dulu supaya posisi gulir putaran sebelumnya hilang.
      await tester.pumpWidget(const SizedBox());
      await pumpNavigationWidget(
        tester,
        const AppDrawer(currentRoute: '/dashboard'),
        size: size,
        deviceToken: 'perangkat-uji',
        role: StoreRole.manager,
      );
      final found = <String>{};
      final list = find.byType(Scrollable).first;
      for (var i = 0; i < 12; i++) {
        for (final label in [
          'Beranda',
          'Kasir',
          'Produk',
          'Akun Email',
          'Riwayat Transaksi',
          'Kategori Produk',
          'Cabang',
        ]) {
          if (find.text(label).evaluate().isNotEmpty) found.add(label);
        }
        await tester.drag(list, const Offset(0, -200));
        await tester.pumpAndSettle();
      }
      expect(find.text('Keluar Kasir'), findsOneWidget);
      return found;
    }

    final phone = await labels(const Size(393, 852));
    final tablet = await labels(const Size(1280, 800));
    expect(tablet, phone);
    expect(phone, containsAll(['Kasir', 'Produk', 'Akun Email']));
    expect(phone, isNot(contains('Cabang')));
  });

  testWidgets('drawer mode kasir menyembunyikan Cabang aktif untuk Manajer, tetapi tampil untuk Pemilik (K35)', (
    tester,
  ) async {
    await pumpNavigationWidget(
      tester,
      const AppDrawer(),
      deviceToken: 'perangkat-uji',
      role: StoreRole.manager,
    );
    expect(find.text('Cabang aktif'), findsNothing);
    expect(find.text('Cabang Utama'), findsNothing);
    expect(find.text('Beranda'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await pumpNavigationWidget(
      tester,
      const AppDrawer(),
      deviceToken: 'perangkat-uji',
      role: StoreRole.owner,
    );
    expect(find.text('Cabang aktif'), findsOneWidget);
    expect(find.text('Cabang Utama'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Cabang'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Cabang'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    final pending = Completer<String?>();
    await pumpNavigationWidget(
      tester,
      const AppDrawer(),
      loadToken: (_) => pending.future,
      role: StoreRole.owner,
      workspace: OwnerWorkspace.pusat,
    );
    expect(find.text('Ringkasan Usaha'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Cabang'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Cabang'), findsOneWidget);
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
        deviceTokenProvider.overrideWith((_) async => null),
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
    expect(find.text('Buat cabang'), findsOneWidget);
  });

  testWidgets('tablet membuka dan menutup drawer lewat tombol menu', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        ...navigationOverrides(role: StoreRole.manager),
        appAccessProvider.overrideWith((ref) async => AppAccessState.ready),
        deviceTokenProvider.overrideWith((_) async => null),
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

    // Menu samping permanen tampil sempit di tablet; tombol hamburger
    // melebarkannya menjadi ikon + nama dan menyempitkannya kembali (U1).
    final sideMenu = find.byKey(const ValueKey('tablet-side-menu'));
    expect(sideMenu, findsOneWidget);
    expect(find.byType(AppDrawer), findsNothing);
    await tester.tap(find.byTooltip('Buka menu'));
    await tester.pumpAndSettle();
    final menuList = find
        .descendant(of: sideMenu, matching: find.byType(Scrollable))
        .first;
    expect(
      find.descendant(of: sideMenu, matching: find.text('Kunci layar')),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Sempitkan menu'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: sideMenu, matching: find.text('Kunci layar')),
      findsNothing,
    );

    // Melebarkan kembali dan memilih tujuan menavigasi ke layar tersebut.
    await tester.tap(find.byTooltip('Buka menu'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.descendant(of: sideMenu, matching: find.text('Kasir')),
      -300,
      scrollable: menuList,
    );
    await tester.tap(
      find.descendant(of: sideMenu, matching: find.text('Kasir')),
    );
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/pos');
  });

  testWidgets('drawer menyembunyikan menu berizin saat izin gagal dibaca', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: navigationOverrides());
    addTearDown(container.dispose);
    container.read(workspaceProvider.notifier).enterOutlet();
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
    'drawer tablet menyembunyikan menu berizin saat izin gagal dibaca',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(overrides: navigationOverrides());
      addTearDown(container.dispose);
      container.read(workspaceProvider.notifier).enterOutlet();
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
