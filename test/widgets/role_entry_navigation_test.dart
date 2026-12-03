import 'dart:async';

import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_router.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/lock/providers/lock_provider.dart';
import 'package:etoong/features/lock/widgets/lock_host.dart';
import 'package:etoong/features/pin/models/pin_models.dart';
import 'package:etoong/features/pin/providers/pin_providers.dart';
import 'package:etoong/features/pin/repositories/pin_repository.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/providers/purchasing_providers.dart';
import 'package:etoong/models/stock_movement.dart';
import 'package:etoong/models/stock_opname_session.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/inventory_provider.dart';
import 'package:etoong/providers/stock_opname_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/main_navigation_fixtures.dart';

const _employeeId = 'user-uji';
final _signedInEmployee = NotifierProvider<_SignInState, String?>(
  _SignInState.new,
);

class _SignInState extends Notifier<String?> {
  @override
  String? build() => null;

  void signIn(String id) => state = id;
}

class _DeviceLogin implements DeviceService {
  _DeviceLogin(this.signIn);
  final ValueChanged<String> signIn;

  @override
  Future<void> login({
    required String token,
    required String employeeId,
    required String pin,
  }) async {
    expect((token, employeeId, pin), ('perangkat-uji', _employeeId, '246810'));
    signIn(employeeId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PinRepository implements PinRepository {
  @override
  Future<PinCheckResult> verify(String pin, {String? purpose}) async =>
      PinCheckResult(ok: pin == '246810');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyPurchases extends PurchaseInvoicesNotifier {
  @override
  Future<List<PurchaseInvoice>> build() async => const [];
}

class _EmptyOpnames extends StockOpnameSessionsNotifier {
  @override
  Future<List<StockOpnameSession>> build() async => const [];
}

Future<void> _enterPin(WidgetTester tester) async {
  for (final digit in '246810'.split('')) {
    final button = find.descendant(
      of: find.byType(PinPad),
      matching: find.text(digit),
    );
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
  }
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (role, expectedHome) in const [
    (StoreRole.owner, '/dashboard'),
    (StoreRole.manager, '/dashboard'),
    (StoreRole.cashier, '/pos'),
    (StoreRole.warehouse, '/dashboard'),
    (StoreRole.staff, '/dashboard'),
  ]) {
    testWidgets('$role masuk dengan PIN, lalu buka kunci di rute yang sama', (
      tester,
    ) async {
      final access = Completer<StoreAccess>();
      final container = ProviderContainer.test(
        overrides: [
          ...mainNavigationOverrides(
            role: role,
            loadAccess: () => access.future,
            loadToken: (_) => 'perangkat-uji',
          ),
          currentUserIdProvider.overrideWith(
            (ref) => ref.watch(_signedInEmployee),
          ),
          deviceServiceProvider.overrideWith(
            (ref) => _DeviceLogin(ref.read(_signedInEmployee.notifier).signIn),
          ),
          deviceRosterProvider.overrideWith(
            (_) => (
              storeId: 'outlet',
              employees: [
                const DeviceEmployee(
                  employeeId: _employeeId,
                  name: employeeName,
                  locked: false,
                ),
              ],
            ),
          ),
          pinRepositoryProvider.overrideWithValue(_PinRepository()),
          purchaseInvoicesProvider.overrideWith(_EmptyPurchases.new),
          stockOpnameSessionsProvider.overrideWith(_EmptyOpnames.new),
          stockMovementsProvider.overrideWith((_) async => const <StockMovement>[]),
          appAccessProvider.overrideWith(
            (ref) => ref.watch(_signedInEmployee) == null
                ? AppAccessState.needsDeviceLogin
                : AppAccessState.ready,
          ),
        ],
      );
      final router = container.read(routerProvider);
      addTearDown(router.dispose);
      String path() => router.routeInformationProvider.value.uri.path;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (_, ref, _) {
              final access = ref.watch(appAccessProvider);
              return MaterialApp.router(
                theme: AppTheme.lightTheme,
                routerConfig: ref.watch(routerProvider),
                builder: (_, child) => LockHost(
                  enabled: false,
                  allowManualLock: access.value == AppAccessState.ready,
                  child: child!,
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(path(), '/device-login');
      await tester.tap(find.widgetWithText(OutlinedButton, 'Pilih Karyawan'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, employeeName));
      await tester.pumpAndSettle();
      await _enterPin(tester);
      expect(container.read(currentUserIdProvider), _employeeId);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(path(), '/permission-loading');
      expect(
        router.routeInformationProvider.value.uri.queryParameters['continue'],
        '/home',
      );

      access.complete(navigationAccess(role));
      await tester.pumpAndSettle();
      expect(path(), expectedHome);
      final sideMenu = find.byKey(const ValueKey('tablet-side-menu'));
      expect(
        find.descendant(of: sideMenu, matching: find.byTooltip('Kunci layar')),
        findsOneWidget,
      );

      if (role == StoreRole.cashier) {
        await tester.tap(find.byTooltip('Buka menu').first);
        await tester.pumpAndSettle();
        final homeMenu = find.descendant(
          of: sideMenu,
          matching: find.text('Beranda'),
        );
        await tester.tap(homeMenu);
        await tester.pumpAndSettle();
        expect(path(), '/dashboard');
        await tester.tap(find.byTooltip('Sempitkan menu'));
        await tester.pumpAndSettle();
      } else {
        router.go('/settings');
        await tester.pumpAndSettle();
      }
      final beforeLock = path();
      await tester.tap(
        find.descendant(of: sideMenu, matching: find.byTooltip('Kunci layar')),
      );
      await tester.pumpAndSettle();
      expect(container.read(lockProvider), isTrue);
      await _enterPin(tester);
      await tester.pumpAndSettle();
      expect(container.read(lockProvider), isFalse);
      expect(path(), beforeLock);
    });
  }
}
