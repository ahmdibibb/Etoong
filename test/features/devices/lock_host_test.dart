import 'package:etoong/features/lock/providers/lock_provider.dart';
import 'package:etoong/features/lock/widgets/lock_host.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/open_shift_gate_provider.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/providers/auth_epoch_provider.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/screens/pos/widgets/open_shift_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _DeviceLogin implements DeviceService {
  ({String employeeId, String pin})? loginRequest;

  @override
  Future<void> login({
    required String token,
    required String employeeId,
    required String pin,
  }) async {
    loginRequest = (employeeId: employeeId, pin: pin);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _openShift = CashShift(
  id: 'shift-uji',
  storeId: 'cabang-uji',
  registerId: 'register-uji',
  shiftNumber: '1',
  status: 'open',
  openingCash: 0,
  expectedCash: 0,
  cashSales: 0,
  nonCashSales: 0,
  priorShiftVoidCash: 0,
  cashInTotal: 0,
  cashOutTotal: 0,
  transactionCount: 0,
  openedAt: DateTime.utc(2026, 11, 25),
  openedBy: 'kasir-uji',
);

class _LockSettings extends SettingsNotifier {
  _LockSettings(this.minutes);

  final int minutes;

  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(autoLockMinutes: minutes);
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  int minutes, {
  bool offline = false,
  AuthChangeEvent? firstEvent,
  String? deviceToken,
  CashShift? ownShift,
  _DeviceLogin? service,
}) async {
  final container = ProviderContainer(
    overrides: [
      isOfflineProvider.overrideWithValue(offline),
      profileProvider.overrideWith((_) async => null as Profile?),
      currentUserIdProvider.overrideWithValue('kasir-uji'),
      settingsProvider.overrideWith(() => _LockSettings(minutes)),
      openShiftGateProvider.overrideWithValue(
        OpenShiftGateState(
          mode: ownShift == null
              ? OpenShiftGateMode.needsOpen
              : OpenShiftGateMode.hidden,
          ownShift: ownShift,
        ),
      ),
      if (service != null) deviceServiceProvider.overrideWithValue(service),
      deviceEmployeesProvider.overrideWith(
        (_) async => const [
          DeviceEmployee(
            employeeId: 'kasir-lain',
            name: 'Kasir Lain',
            locked: false,
          ),
          DeviceEmployee(
            employeeId: 'manajer',
            name: 'Manajer',
            locked: false,
            canSupervise: true,
          ),
        ],
      ),
      authStateProvider.overrideWith(
        (_) => Stream.value(
          AuthState(
            firstEvent ?? AuthChangeEvent.initialSession,
            firstEvent == null
                ? null
                : Session(
                    accessToken: 'akses-uji',
                    tokenType: 'bearer',
                    user: const User(
                      id: 'kasir-uji',
                      appMetadata: {},
                      userMetadata: {},
                      aud: 'authenticated',
                      createdAt: '',
                    ),
                  ),
          ),
        ),
      ),
      deviceTokenProvider.overrideWith((_) async => deviceToken),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: LockHost(
          guardRestoredSession: firstEvent != null,
          child: const Scaffold(body: Center(child: Text('Keranjang'))),
        ),
      ),
    ),
  );
  return container;
}

void main() {
  testWidgets('K5 memakai PIN pengawas tanpa menutup shift sebelumnya', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final service = _DeviceLogin();
    final container = await _pump(
      tester,
      0,
      deviceToken: 'token',
      ownShift: _openShift,
      service: service,
    );
    container.read(lockProvider.notifier).lock();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bukan Pengguna?'));
    await tester.pumpAndSettle();
    expect(find.text('Kasir Lain'), findsNothing);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Manajer'));
    await tester.pumpAndSettle();
    final pinPad = tester.widget<PinPad>(find.byType(PinPad).last);
    pinPad.onPinSubmitted('123456');
    await tester.pumpAndSettle();
    expect(service.loginRequest, (employeeId: 'manajer', pin: '123456'));
    expect(find.text('Keranjang'), findsOneWidget);
    expect(container.read(openShiftGateProvider).ownShift?.isOpen, true);
  });

  testWidgets('K5 offline menampilkan alasan dan menolak perpindahan', (
    tester,
  ) async {
    final container = await _pump(
      tester,
      0,
      offline: true,
      deviceToken: 'token',
      ownShift: _openShift,
    );
    container.read(lockProvider.notifier).lock();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextButton>(
            find.widgetWithText(TextButton, 'Bukan Pengguna?'),
          )
          .onPressed,
      isNull,
    );
    expect(find.text('Ganti pengguna butuh koneksi.'), findsOneWidget);
  });

  for (final (event, token, locked) in [
    (AuthChangeEvent.initialSession, 'perangkat', true),
    (AuthChangeEvent.tokenRefreshed, 'perangkat', true),
    (AuthChangeEvent.signedIn, 'perangkat', false),
    (AuthChangeEvent.initialSession, null, false),
  ]) {
    testWidgets('startup $event token=${token != null} terkunci=$locked', (
      tester,
    ) async {
      final container = await _pump(
        tester,
        0,
        offline: true,
        firstEvent: event,
        deviceToken: token,
      );
      await tester.pumpAndSettle();
      expect(find.text('Keranjang'), locked ? findsNothing : findsOneWidget);
      container.read(authEpochProvider.notifier).bump();
      await tester.pumpAndSettle();
      expect(find.text('Keranjang'), locked ? findsNothing : findsOneWidget);
    });
  }
  for (final minutes in [1, 5, 15]) {
    testWidgets('locks after $minutes minutes and preserves the screen', (
      tester,
    ) async {
      final container = await _pump(tester, minutes);
      final idle = Duration(minutes: minutes);
      await tester.pump(idle - const Duration(seconds: 1));
      expect(container.read(lockProvider), isFalse);
      await tester.pump(const Duration(seconds: 1));
      expect(container.read(lockProvider), isTrue);
      expect(find.text('Keranjang'), findsNothing);
      expect(find.text('Ganti pengguna'), findsOneWidget);
      expect(find.text('Keranjang', skipOffstage: false), findsOneWidget);
      container.read(lockProvider.notifier).unlock();
      await tester.pump();
      expect(find.text('Keranjang'), findsOneWidget);
    });
  }

  testWidgets('pointer input restarts the idle countdown', (tester) async {
    final container = await _pump(tester, 1);
    await tester.pump(const Duration(seconds: 45));
    await tester.tap(find.text('Keranjang'));
    await tester.pump(const Duration(seconds: 30));
    expect(container.read(lockProvider), isFalse);
    await tester.pump(const Duration(seconds: 30));
    expect(container.read(lockProvider), isTrue);
  });

  testWidgets('disabled timeout still permits manual lock', (tester) async {
    final container = await _pump(tester, 0);
    await tester.pump(const Duration(hours: 1));
    expect(container.read(lockProvider), isFalse);
    container.read(lockProvider.notifier).lock();
    await tester.pump();
    expect(find.text('Keranjang'), findsNothing);
  });

  testWidgets(
    'a new account does not inherit the previous account screen lock',
    (tester) async {
      final container = await _pump(tester, 0);
      container.read(lockProvider.notifier).lock();
      await tester.pump();
      expect(find.text('Keranjang'), findsNothing);
      container.read(authEpochProvider.notifier).bump();
      await tester.pump();
      expect(find.text('Keranjang'), findsOneWidget);
    },
  );

  testWidgets('offline does not start an idle lock', (tester) async {
    final container = await _pump(tester, 1, offline: true);
    await tester.pump(const Duration(minutes: 2));
    expect(container.read(lockProvider), isFalse);
  });

  testWidgets('returning from background starts a fresh countdown', (
    tester,
  ) async {
    final container = await _pump(tester, 1);
    await tester.pump(const Duration(seconds: 45));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(minutes: 2));
    expect(container.read(lockProvider), isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 59));
    expect(container.read(lockProvider), isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(lockProvider), isTrue);
  });
}
