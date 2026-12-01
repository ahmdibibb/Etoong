import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/settings/settings_screen.dart';

class NavigationBranchesNotifier extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [
    Branch(
      id: 'store-a',
      organizationId: 'organization-a',
      organizationName: 'Usaha Keluarga',
      name: 'Cabang Utama',
      businessType: 'retail_store',
      inventoryEnabled: true,
      isActive: true,
      role: 'owner',
      isCurrent: true,
      canManage: true,
    ),
  ];
}

class EmptyCartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class NavigationSettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeId: 'store-a',
    storeName: 'Cabang Utama',
  );
}

class NavigationAccessNotifier extends StoreAccessNotifier {
  NavigationAccessNotifier(this.role);

  final String role;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: Perm.rolePermissions[role]!.toSet());
}

class PendingNavigationAccessNotifier extends StoreAccessNotifier {
  PendingNavigationAccessNotifier(this.completer);

  final Completer<StoreAccess> completer;

  @override
  Future<StoreAccess> build() => completer.future;
}

class NavigationRegisterManagementNotifier extends RegisterManagementNotifier {
  @override
  Future<List<Register>> build() async => const [];
}

class NavigationSelectedRegisterNotifier extends SelectedRegisterNotifier {
  @override
  Future<Register?> build() async => null;
}

List<Override> navigationOverrides(
  String role, {
  StoreAccessNotifier Function()? accessNotifier,
}) => [
  currentUserProvider.overrideWithValue(null),
  branchesProvider.overrideWith(NavigationBranchesNotifier.new),
  cartProvider.overrideWith(EmptyCartNotifier.new),
  settingsProvider.overrideWith(NavigationSettingsNotifier.new),
  storeAccessProvider.overrideWith(
    accessNotifier ?? () => NavigationAccessNotifier(role),
  ),
  registerManagementProvider.overrideWith(
    NavigationRegisterManagementNotifier.new,
  ),
  selectedRegisterProvider.overrideWith(NavigationSelectedRegisterNotifier.new),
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

Future<void> pumpSettings(
  WidgetTester tester, {
  required String role,
  OwnerWorkspace workspace = OwnerWorkspace.outlet,
}) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...navigationOverrides(role),
        workspaceProvider.overrideWith(() => WorkspaceNotifier(workspace)),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: const SettingsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<String> pumpRegisterRoute(
  WidgetTester tester, {
  required String role,
  bool buildWidget = true,
}) async {
  tester.view.physicalSize = const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      ...navigationOverrides(role),
      appAccessProvider.overrideWith((ref) async => AppAccessState.ready),
    ],
  );
  addTearDown(container.dispose);
  await container.read(appAccessProvider.future);
  await container.read(storeAccessProvider.future);
  final router = container.read(routerProvider);
  router.go('/settings/registers');

  if (!buildWidget) {
    return router.routeInformationProvider.value.uri.path;
  }

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router.routeInformationProvider.value.uri.path;
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  for (final role in [StoreRole.owner, StoreRole.manager]) {
    testWidgets('$role dengan shift.manage dapat membuka route register', (
      tester,
    ) async {
      await pumpRegisterRoute(tester, role: role);

      expect(find.text('Register kasir'), findsOneWidget);
    });
  }

  testWidgets('cashier dialihkan dari route register', (tester) async {
    final path = await pumpRegisterRoute(tester, role: StoreRole.cashier);

    expect(path, '/pos');
    expect(find.text('Register kasir'), findsNothing);
  });

  testWidgets('route menunggu RBAC lalu mengalihkan cashier ke POS', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final access = Completer<StoreAccess>();
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        ...navigationOverrides(
          StoreRole.cashier,
          accessNotifier: () => PendingNavigationAccessNotifier(access),
        ),
        appAccessProvider.overrideWith((ref) async => AppAccessState.ready),
      ],
    );
    addTearDown(container.dispose);
    await container.read(appAccessProvider.future);
    final router = container.read(routerProvider);

    router.go('/settings/registers');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Register kasir'), findsNothing);

    access.complete(
      StoreAccess(
        role: StoreRole.cashier,
        permissions: Perm.rolePermissions[StoreRole.cashier]!.toSet(),
      ),
    );
    await container.read(storeAccessProvider.future);
    await tester.pumpAndSettle();

    expect(router.routeInformationProvider.value.uri.path, '/pos');
    expect(find.text('Register kasir'), findsNothing);
  });

  testWidgets('settings owner menampilkan entry kelola register', (
    tester,
  ) async {
    await pumpSettings(tester, role: StoreRole.owner);

    await tester.scrollUntilVisible(
      find.text('Register kasir'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Register kasir'), findsOneWidget);
    expect(find.text('Kelola'), findsOneWidget);
    expect(find.textContaining('aktifkan'), findsOneWidget);
  });

  testWidgets('settings manager menjelaskan akses pantau', (tester) async {
    await pumpSettings(tester, role: StoreRole.manager);

    await tester.scrollUntilVisible(
      find.text('Register kasir'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Pantau'), findsOneWidget);
    expect(
      find.textContaining('Perubahan memerlukan izin pengaturan toko'),
      findsOneWidget,
    );
  });

  testWidgets('settings cashier tidak menawarkan entry register', (
    tester,
  ) async {
    await pumpSettings(tester, role: StoreRole.cashier);

    // Tanpa `shift.manage`, bagian register disembunyikan sepenuhnya alih-alih
    // menampilkan gembok yang tidak dapat dibuka.
    expect(find.text('Register kasir'), findsNothing);
    expect(find.textContaining('izin kelola shift'), findsNothing);
  });
}
