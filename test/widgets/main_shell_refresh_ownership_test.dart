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
import 'package:etoong/screens/main_shell.dart';
import 'package:etoong/widgets/permission_refresh_host.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

class _CountingScheduler {
  int scheduleCount = 0;
  Duration? duration;

  CancelRefreshTimer schedule(Duration interval, VoidCallback onTick) {
    scheduleCount++;
    duration = interval;
    return () {};
  }
}

class _AccessNotifier extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async =>
      const StoreAccess(role: StoreRole.owner, permissions: {Perm.posSell});
}

class _BranchesNotifier extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [];
}

class _CartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class _SettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(isLoaded: true);
}

List<Override> _overrides(_CountingScheduler scheduler) => [
  currentUserProvider.overrideWithValue(null),
  currentUserIdProvider.overrideWithValue('user-a'),
  branchesProvider.overrideWith(_BranchesNotifier.new),
  cartProvider.overrideWith(_CartNotifier.new),
  settingsProvider.overrideWith(_SettingsNotifier.new),
  storeAccessProvider.overrideWith(_AccessNotifier.new),
  profileProvider.overrideWith(
    (ref) async => Profile(
      id: 'user-a',
      fullName: 'Pemilik Toko',
      email: 'owner@example.com',
      storeId: 'store-a',
      createdAt: DateTime.utc(2026, 1, 1),
    ),
  ),
  permissionRefreshSchedulerProvider.overrideWithValue(scheduler.schedule),
];

GoRouter _shellRouter() => GoRouter(
  initialLocation: '/dashboard',
  routes: [
    ShellRoute(
      builder: (context, state, child) => MainShell(child: child),
      routes: [
        GoRoute(
          path: '/dashboard',
          builder: (context, state) =>
              const Scaffold(body: Center(child: Text('dashboard'))),
        ),
      ],
    ),
  ],
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('MainShell tidak memiliki timer refresh izin sendiri', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final scheduler = _CountingScheduler();
    final router = _shellRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(scheduler),
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    // Rute di luar ShellRoute juga butuh refresh izin; satu-satunya pemilik
    // timer adalah PermissionRefreshHost di atas MaterialApp.router.
    expect(find.text('dashboard'), findsOneWidget);
    expect(scheduler.scheduleCount, 0);
  });

  testWidgets('host + shell hanya menjadwalkan satu polling', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final scheduler = _CountingScheduler();
    final router = _shellRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(scheduler),
        child: PermissionRefreshHost(
          child: MaterialApp.router(routerConfig: router),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('dashboard'), findsOneWidget);
    expect(scheduler.scheduleCount, 1);
    expect(scheduler.duration, const Duration(seconds: 60));
  });
}
