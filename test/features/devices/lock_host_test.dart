import 'dart:convert';

import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/device_session_http_client.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/cash_shift/widgets/cash_register_actions.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/lock/providers/lock_provider.dart';
import 'package:etoong/features/lock/widgets/lock_host.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_login_screen.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/devices/services/device_storage.dart';
import 'package:etoong/features/pin/models/pin_models.dart';
import 'package:etoong/features/pin/providers/pin_providers.dart';
import 'package:etoong/features/pin/repositories/pin_repository.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_epoch_provider.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _nina = DeviceEmployee(
  employeeId: 'kasir-uji',
  name: 'Nina',
  locked: false,
);
const _sari = DeviceEmployee(
  employeeId: 'kasir-baru',
  name: 'Sari',
  locked: false,
);
const _register = Register(
  id: 'laci-a',
  storeId: 'cabang',
  code: 'REG-01',
  name: 'Laci Utama',
  isActive: true,
);
final _signedInUser = NotifierProvider<_SignedInUser, String?>(
  _SignedInUser.new,
);
final _knownDevice = NotifierProvider<_KnownDevice, bool>(_KnownDevice.new);

class _SignedInUser extends Notifier<String?> {
  @override
  String build() => _nina.employeeId;

  void change(String? id) => state = id;
}

class _KnownDevice extends Notifier<bool> {
  @override
  bool build() => true;

  void revoke() => state = false;
}

class _DeviceLogin implements DeviceService {
  _DeviceLogin(this.onLogin, this.error);

  final ValueChanged<String> onLogin;
  final DeviceApiException? error;
  final submissions = <(String, String, String)>[];

  @override
  Future<void> login({
    required String token,
    required String employeeId,
    required String pin,
  }) async {
    submissions.add((token, employeeId, pin));
    if (error case final failure?) throw failure;
    onLogin(employeeId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _VerifyPin implements PinRepository {
  _VerifyPin(this.result);

  final Future<PinCheckResult> Function() result;
  final submissions = <String>[];

  @override
  Future<PinCheckResult> verify(String pin, {String? purpose}) {
    submissions.add(pin);
    return result();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DeviceStorage extends DeviceStorage {
  _DeviceStorage(this.onClear);

  final VoidCallback onClear;

  @override
  Future<void> clearToken() async => onClear();
}

class _SignOut extends AuthNotifier {
  @override
  Future<void> signOut() async {
    ref.read(_signedInUser.notifier).change(null);
    ref.read(authEpochProvider.notifier).bump();
  }
}

class _Access extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async =>
      const StoreAccess(role: 'cashier', permissions: {Perm.posSell});
}

class _Selected extends SelectedRegisterNotifier {
  @override
  Future<Register?> build() async => _register;
}

class _Shift extends ActiveShiftNotifier {
  @override
  Future<CashShift?> build() async => CashShift(
    id: 'shift-a',
    storeId: 'cabang',
    registerId: _register.id,
    shiftNumber: 'SH-001',
    status: 'open',
    openedBy: _nina.employeeId,
    openingCash: 0,
    openedAt: DateTime(2026, 11, 26),
  );
}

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
  bool autoLockEnabled = true,
  Future<PinCheckResult> Function()? verify,
  bool showRegister = false,
  bool showBackStack = false,
  bool showCashierExit = false,
  bool rosterUnavailable = false,
  bool useStoredToken = false,
  bool failTokenClear = false,
  DeviceApiException? loginError,
  DeviceApiException? rosterErrorAfterLogin,
  Object? startupError,
}) async {
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      isOfflineProvider.overrideWithValue(offline),
      profileProvider.overrideWith(
        (_) async => rosterUnavailable
            ? null
            : Profile(
                id: _nina.employeeId,
                fullName: _nina.name,
                email: 'nina@example.test',
                createdAt: DateTime(2026),
              ),
      ),
      currentUserIdProvider.overrideWith((ref) => ref.watch(_signedInUser)),
      settingsProvider.overrideWith(() => _LockSettings(minutes)),
      authStateProvider.overrideWith(
        (_) => startupError != null
            ? Stream.error(startupError)
            : Stream.value(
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
      if (!useStoredToken)
        deviceTokenProvider.overrideWith(
          (ref) async => ref.watch(_knownDevice) ? deviceToken : null,
        ),
      deviceRosterProvider.overrideWith((ref) async {
        if (rosterErrorAfterLogin != null &&
            (ref.read(deviceServiceProvider) as _DeviceLogin)
                .submissions
                .isNotEmpty) {
          throw rosterErrorAfterLogin;
        }
        if (rosterUnavailable) throw const DeviceApiException(503);
        return (storeId: 'cabang', employees: [_nina, _sari]);
      }),
      deviceServiceProvider.overrideWith(
        (ref) =>
            _DeviceLogin(ref.read(_signedInUser.notifier).change, loginError),
      ),
      if (!useStoredToken || failTokenClear)
        deviceStorageProvider.overrideWith(
          (ref) => _DeviceStorage(() {
            if (failTokenClear) throw StateError('Penyimpanan tidak tersedia');
            ref.read(_knownDevice.notifier).revoke();
          }),
        ),
      pinRepositoryProvider.overrideWithValue(
        _VerifyPin(verify ?? () async => const PinCheckResult(ok: true)),
      ),
      authNotifierProvider.overrideWith(_SignOut.new),
      storeAccessProvider.overrideWith(_Access.new),
      authorizedRegistersProvider.overrideWith((_) async => [_register]),
      selectedRegisterProvider.overrideWith(_Selected.new),
      if (showCashierExit)
        cashRegisterStatusProvider.overrideWithValue(
          const CashRegisterStatus(CashRegisterMode.closed),
        )
      else
        activeShiftProvider.overrideWith(_Shift.new),
    ],
  );
  addTearDown(container.dispose);
  final content = Consumer(
    builder: (context, ref, _) {
      if (ref.watch(currentUserIdProvider) == null) {
        return const Scaffold(body: Text('Masuk dengan email'));
      }
      if (showCashierExit) {
        final hasToken = ref.watch(deviceTokenProvider).value != null;
        return Scaffold(
          body: TextButton(
            onPressed: hasToken ? () => leaveCashier(context, ref) : null,
            child: const Text('Keluar Kasir'),
          ),
        );
      }
      final mode = showRegister
          ? ref.watch(cashRegisterStatusProvider).mode.name
          : 'Keranjang';
      return Scaffold(body: Center(child: Text(mode)));
    },
  );
  Widget host(Widget child, {BackButtonDispatcher? dispatcher}) => LockHost(
    enabled: autoLockEnabled,
    allowManualLock: !autoLockEnabled,
    guardRestoredSession: firstEvent != null || startupError != null,
    backButtonDispatcher: dispatcher,
    child: child,
  );
  final Widget app;
  if (showBackStack || showCashierExit) {
    final refresh = ValueNotifier(container.read(currentUserIdProvider));
    final subscription = container.listen(
      currentUserIdProvider,
      (_, next) => refresh.value = next,
    );
    final router = GoRouter(
      refreshListenable: refresh,
      redirect: (_, state) => redirectForAccess(
        access: refresh.value == null
            ? AppAccessState.needsDeviceLogin
            : AppAccessState.ready,
        location: state.uri.path,
      ),
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => showCashierExit
              ? content
              : Scaffold(
                  body: TextButton(
                    onPressed: () => context.push('/keranjang'),
                    child: const Text('Buka keranjang'),
                  ),
                ),
        ),
        GoRoute(path: '/keranjang', builder: (_, _) => content),
        GoRoute(
          path: '/device-login',
          builder: (_, _) => const DeviceLoginScreen(),
        ),
      ],
    );
    addTearDown(() {
      router.dispose();
      subscription.close();
      refresh.dispose();
    });
    app = MaterialApp.router(
      routerConfig: router,
      builder: (_, child) =>
          host(child!, dispatcher: router.backButtonDispatcher),
    );
  } else {
    app = MaterialApp(home: host(content));
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: app),
  );
  if (showBackStack) {
    await tester.tap(find.text('Buka keranjang'));
    await tester.pumpAndSettle();
  }
  return container;
}

Future<void> _enterPin(WidgetTester tester, [String pin = '123456']) async {
  for (final digit in pin.split('')) {
    final key = find.descendant(
      of: find.byType(PinPad),
      matching: find.text(digit),
    );
    await tester.ensureVisible(key);
    await tester.tap(key);
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Finder get _picker => find.widgetWithText(OutlinedButton, 'Nina');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'LockHost tidak mengubah orientasi HP saat terkunci maupun dibuka kembali',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.reset);
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <Object?>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          calls.add(call.arguments);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final container = await _pump(tester, 0, deviceToken: 'token');
      container.read(lockProvider.notifier).lock();
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      await _enterPin(tester);
      expect(calls, isEmpty);
    },
  );

  testWidgets('kunci manual bekerja saat timer otomatis dinonaktifkan', (
    tester,
  ) async {
    final container = await _pump(
      tester,
      1,
      deviceToken: 'token',
      autoLockEnabled: false,
    );
    await tester.pump(const Duration(minutes: 2));
    expect(container.read(lockProvider), isFalse);
    container.read(lockProvider.notifier).lock();
    await tester.pumpAndSettle();
    expect(find.text('Keranjang'), findsNothing);
  });
  testWidgets(
    'sesi email menampilkan dropdown satu nama dan menerima PIN sendiri',
    (tester) async {
      final container = await _pump(tester, 0);
      container.read(lockProvider.notifier).lock();
      await tester.pumpAndSettle();
      await tester.tap(_picker);
      await tester.pumpAndSettle();
      expect(find.byType(MenuItemButton), findsOneWidget);
      await tester.tap(find.widgetWithText(MenuItemButton, 'Nina'));
      await tester.pumpAndSettle();
      await _enterPin(tester);
      expect(find.text('Keranjang'), findsOneWidget);
      expect(
        (container.read(pinRepositoryProvider) as _VerifyPin).submissions,
        ['123456'],
      );
    },
  );

  testWidgets('Back Android, tanpa AppBar dan Ganti pengguna, tetap terkunci', (
    tester,
  ) async {
    final container = await _pump(
      tester,
      0,
      deviceToken: 'token',
      showBackStack: true,
    );
    container.read(lockProvider.notifier).lock();
    await tester.pumpAndSettle();
    expect(find.text('Ganti pengguna'), findsNothing);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_picker, findsOneWidget);
    expect(find.text('Keranjang'), findsNothing);
    expect(find.text('Buka keranjang'), findsNothing);
    expect(container.read(lockProvider), isTrue);
    await _enterPin(tester);
    expect(find.text('Keranjang'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Buka keranjang'), findsOneWidget);
  });

  testWidgets(
    'layar kunci offline tetap menampilkan dropdown dan PIN pad nonaktif',
    (tester) async {
      final container = await _pump(
        tester,
        0,
        offline: true,
        deviceToken: 'token',
      );
      container.read(lockProvider.notifier).lock();
      await tester.pumpAndSettle();
      expect(_picker, findsOneWidget);
      expect(tester.widget<PinPad>(find.byType(PinPad)).enabled, isFalse);
      expect(
        find.text('Sambungkan ke internet untuk membuka layar.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'PIN orang yang sama membuka kunci dan mempertahankan keranjang',
    (tester) async {
      final container = await _pump(tester, 0, deviceToken: 'token');
      final product = Product(
        id: 'kopi',
        name: 'Kopi',
        price: 12000,
        category: 'Minuman',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      container.read(cartProvider.notifier).addItem(product);
      final epoch = container.read(authEpochProvider);
      container.read(lockProvider.notifier).lock();
      await tester.pumpAndSettle();
      expect(_picker, findsOneWidget);
      await _enterPin(tester);
      expect(find.text('Keranjang'), findsOneWidget);
      expect(container.read(cartProvider).single.product.id, 'kopi');
      expect(container.read(authEpochProvider), epoch);
      expect(
        (container.read(deviceServiceProvider) as _DeviceLogin).submissions,
        isEmpty,
      );
      expect(
        (container.read(pinRepositoryProvider) as _VerifyPin).submissions,
        ['123456'],
      );
    },
  );

  testWidgets(
    'pilih karyawan lain lalu masuk, laci tetap dibuka orang sebelumnya',
    (tester) async {
      final container = await _pump(
        tester,
        0,
        deviceToken: 'token',
        showRegister: true,
      );
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
      container.read(lockProvider.notifier).lock();
      await tester.pumpAndSettle();
      await tester.tap(_picker);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'Sari'));
      await tester.pumpAndSettle();
      expect(container.read(currentUserIdProvider), _nina.employeeId);
      await _enterPin(tester, '135790');
      expect(
        (container.read(deviceServiceProvider) as _DeviceLogin).submissions,
        [('token', 'kasir-baru', '135790')],
      );
      expect(
        (container.read(pinRepositoryProvider) as _VerifyPin).submissions,
        isEmpty,
      );
      expect(container.read(currentUserIdProvider), 'kasir-baru');
      expect(find.text('openByOther'), findsOneWidget);
      final status = container.read(cashRegisterStatusProvider);
      expect(status.shift?.openedBy, 'kasir-uji');
      expect(status.paymentBlockReason(canManageRegisters: false), isNotNull);
      expect(
        await container.read(deviceStorageProvider).readLastEmployee(),
        'kasir-baru',
      );
      expect(
        await container.read(deviceStorageProvider).readLastEmployeeLabel(),
        (id: 'kasir-baru', name: 'Sari'),
      );
    },
  );

  testWidgets(
    'PIN salah menampilkan sisa percobaan dari server di bawah dropdown',
    (tester) async {
      final container = await _pump(
        tester,
        0,
        verify: () async =>
            const PinCheckResult(ok: false, remainingAttempts: 2),
      );
      container.read(lockProvider.notifier).lock();
      await tester.pumpAndSettle();
      await _enterPin(tester);
      expect(_picker, findsOneWidget);
      expect(find.text('PIN salah. Sisa 2 percobaan.'), findsOneWidget);
      expect(container.read(lockProvider), isTrue);
    },
  );

  testWidgets(
    'PIN terkunci dari server menyisakan PIN pad nonaktif dan hitung mundur',
    (tester) async {
      final container = await _pump(
        tester,
        0,
        verify: () async => PinCheckResult(
          ok: false,
          reason: 'locked',
          lockedUntil: DateTime.now().add(const Duration(minutes: 2)),
        ),
      );
      container.read(lockProvider.notifier).lock();
      await tester.pumpAndSettle();
      await _enterPin(tester);
      expect(_picker, findsOneWidget);
      expect(find.text('Terkunci. Coba lagi dalam 02:00.'), findsOneWidget);
      expect(tester.widget<PinPad>(find.byType(PinPad)).enabled, isFalse);
    },
  );

  testWidgets(
    'sesi dicabut saat verifikasi, PIN yang sama membuat sesi baru tanpa melepas perangkat',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'device_storage_installed': true,
      });
      FlutterSecureStorage.setMockInitialValues({'device_token': 'token'});
      final container = await _pump(
        tester,
        0,
        useStoredToken: true,
        verify: () async => throw const PostgrestException(
          code: '42501',
          message: 'Sesi perangkat sudah dicabut',
        ),
      );
      container.read(lockProvider.notifier).lock();
      await tester.pumpAndSettle();
      expect(_picker, findsOneWidget);
      await _enterPin(tester);
      final login = container.read(deviceServiceProvider) as _DeviceLogin;
      expect(login.submissions, [('token', 'kasir-uji', '123456')]);
      expect(container.read(authEpochProvider), 1);
      expect(container.read(deviceTokenProvider).requireValue, 'token');
      expect(await DeviceStorage().readToken(), 'token');
      expect(find.text('Keranjang'), findsOneWidget);
      expect(find.byType(PinPad), findsNothing);
    },
  );

  testWidgets('K15 tetap menutup sesi bila pemeriksaan gagal', (tester) async {
    await _pump(tester, 0, startupError: StateError('tidak terhubung'));
    await tester.pumpAndSettle();
    expect(find.text('Sesi belum dapat diperiksa.'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
    expect(find.text('Keranjang'), findsNothing);
    expect(find.byType(PinPad), findsNothing);
  });

  testWidgets('K15 memperlakukan token yang rusak sebagai token tidak ada', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'device_storage_installed': true});
    FlutterSecureStorage.setMockInitialValues({'device_token': '{rusak'});
    await _pump(
      tester,
      0,
      firstEvent: AuthChangeEvent.initialSession,
      useStoredToken: true,
    );
    await tester.pumpAndSettle();
    expect(find.text('Coba lagi'), findsNothing);
    expect(_picker, findsNothing);
    expect(find.text('Keranjang'), findsOneWidget);
  });

  testWidgets('K15 membuka layar masuk ketika sesi yang dipulihkan berakhir', (
    tester,
  ) async {
    final container = await _pump(
      tester,
      0,
      deviceToken: 'token',
      firstEvent: AuthChangeEvent.initialSession,
    );
    await tester.pumpAndSettle();
    expect(_picker, findsOneWidget);
    container.read(_signedInUser.notifier).change(null);
    await tester.pump();
    expect(find.text('Masuk dengan email'), findsOneWidget);
    expect(find.byType(PinPad), findsNothing);
    container.read(_signedInUser.notifier).change('kasir-uji');
    await tester.pumpAndSettle();
    expect(find.text('Keranjang'), findsOneWidget);
  });

  testWidgets(
    'perangkat dicabut tetap keluar jika penyimpanan gagal menghapus token',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'device_storage_installed': true,
      });
      FlutterSecureStorage.setMockInitialValues({
        'device_token': 'token-dicabut',
      });
      final container = await _pump(
        tester,
        0,
        useStoredToken: true,
        failTokenClear: true,
        loginError: const DeviceApiException(401),
        rosterErrorAfterLogin: const DeviceApiException(401),
        verify: () async => throw const PostgrestException(
          code: '42501',
          message: 'Sesi perangkat sudah dicabut',
        ),
      );
      container.read(lockProvider.notifier).lock();
      await tester.pumpAndSettle();
      await _enterPin(tester);
      expect(
        (container.read(deviceServiceProvider) as _DeviceLogin).submissions,
        [('token-dicabut', 'kasir-uji', '123456')],
      );
      expect(container.read(currentUserIdProvider), isNull);
      expect(container.read(deviceTokenProvider).requireValue, isNull);
      expect(find.text('Masuk dengan email'), findsOneWidget);
    },
  );

  for (final deviceRevoked in [true, false]) {
    testWidgets('401 saat pemulihan sesi, perangkat dicabut: $deviceRevoked', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'device_storage_installed': true,
      });
      FlutterSecureStorage.setMockInitialValues({'device_token': 'token'});
      final container = await _pump(
        tester,
        0,
        useStoredToken: true,
        loginError: const DeviceApiException(401),
        rosterErrorAfterLogin: deviceRevoked
            ? const DeviceApiException(401)
            : null,
        verify: () async => throw const PostgrestException(
          code: '42501',
          message: 'Sesi perangkat tidak aktif',
        ),
      );
      container.read(lockProvider.notifier).lock();
      await tester.pumpAndSettle();
      await _enterPin(tester);
      expect(await DeviceStorage().readToken(), deviceRevoked ? null : 'token');
      expect(
        find.text(
          deviceRevoked
              ? 'Masuk dengan email'
              : 'PIN atau akun tidak dapat diverifikasi.',
        ),
        findsOneWidget,
      );
      if (!deviceRevoked) expect(container.read(lockProvider), isTrue);
    });
  }

  for (final (token, message, sameSession, shouldLock) in [
    ('token', 'Sesi perangkat sudah dicabut', true, true),
    ('token', 'Sesi perangkat tidak aktif', true, true),
    ('token', 'Sesi perangkat tidak aktif', false, false),
    ('token', 'Detail internal izin', true, false),
    (null, 'Sesi perangkat sudah dicabut', true, false),
  ]) {
    testWidgets('UPDATE stores: $token, $message, sesi aktif=$sameSession', (
      tester,
    ) async {
      final container = await _pump(tester, 0, deviceToken: token);
      expect(await container.read(deviceTokenProvider.future), token);
      final body = jsonEncode({'code': '42501', 'message': message});
      String jwt(String id, int exp) =>
          'a.${base64Url.encode(utf8.encode(jsonEncode({'session_id': id, 'exp': exp})))}.z';
      final client = PostgrestClient(
        'https://example.test/rest/v1',
        headers: {'Authorization': 'Bearer ${jwt('old', 1)}'},
        httpClient: DeviceSessionHttpClient(
          MockClient((request) async {
            expect(request.method, 'PATCH');
            expect(request.url.path, '/rest/v1/stores');
            return http.Response(
              body,
              403,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
          onRevokedSession: (accessToken) => lockRevokedDeviceSession(
            container,
            accessToken: accessToken,
            readCurrentAccessToken: () => jwt(sameSession ? 'old' : 'new', 2),
          ),
        ),
      );
      await expectLater(
        client
            .from('stores')
            .update({'auto_lock_minutes': 10})
            .eq('id', 'cabang'),
        throwsA(
          isA<PostgrestException>().having(
            (e) => e.message,
            'message',
            message,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(lockProvider), shouldLock);
      expect(container.read(deviceTokenProvider).requireValue, token);
      expect(
        find.textContaining('Sesi Anda berakhir karena akun ini masuk'),
        shouldLock ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Keranjang'),
        shouldLock ? findsNothing : findsOneWidget,
      );
    });
  }

  testWidgets(
    'K15 offline memakai nama terakhir saat daftar dan profil tidak tersedia',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'device_last_employee': 'kasir-uji',
        'device_last_employee_label': ['kasir-uji', 'Nina'],
      });
      await _pump(
        tester,
        0,
        firstEvent: AuthChangeEvent.initialSession,
        deviceToken: 'token',
        offline: true,
        rosterUnavailable: true,
      );
      await tester.pumpAndSettle();
      expect(_picker, findsOneWidget);
      expect(tester.widget<PinPad>(find.byType(PinPad)).enabled, isFalse);
      expect(find.text('Keranjang'), findsNothing);
    },
  );

  testWidgets(
    'Keluar Kasir kembali ke dropdown dan PIN pad dengan nama terakhir',
    (tester) async {
      await DeviceStorage().saveLastEmployee('kasir-uji');
      final container = await _pump(
        tester,
        0,
        deviceToken: 'token',
        showCashierExit: true,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keluar Kasir'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
      await tester.pumpAndSettle();
      expect(container.read(currentUserIdProvider), isNull);
      expect(container.read(deviceTokenProvider).requireValue, 'token');
      expect(find.widgetWithText(AppBar, 'Masuk'), findsOneWidget);
      expect(_picker, findsOneWidget);
      expect(find.byType(PinPad), findsOneWidget);
    },
  );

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
      expect(_picker, locked ? findsOneWidget : findsNothing);
      expect(find.byType(PinPad), locked ? findsOneWidget : findsNothing);
      container.read(authEpochProvider.notifier).bump();
      await tester.pumpAndSettle();
      expect(find.text('Keranjang'), locked ? findsNothing : findsOneWidget);
    });
  }
  for (final minutes in [1, 5, 15]) {
    testWidgets('locks after $minutes minutes and preserves the screen', (
      tester,
    ) async {
      final container = await _pump(tester, minutes, deviceToken: 'token');
      final idle = Duration(minutes: minutes);
      await tester.pump(idle - const Duration(seconds: 1));
      expect(container.read(lockProvider), isFalse);
      await tester.pump(const Duration(seconds: 1));
      expect(container.read(lockProvider), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Keranjang'), findsNothing);
      expect(_picker, findsOneWidget);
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
