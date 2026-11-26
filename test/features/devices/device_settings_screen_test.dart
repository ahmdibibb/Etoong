import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_settings_screen.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/devices/services/device_storage.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/screens/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Auth extends AuthNotifier {
  int exits = 0;

  @override
  Future<void> signOut() async => exits++;
}

class _Storage implements DeviceStorage {
  _Storage(this.id);
  String? id;
  String? token = 'token-uji';

  @override
  Future<String?> readDeviceId() async => id;

  @override
  Future<void> clearToken() async {
    token = null;
    id = null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(storeId: 'store');

  @override
  Future<bool> updateAutoLockMinutes(int minutes) async {
    state = state.copyWith(autoLockMinutes: minutes);
    return true;
  }
}

class _Devices implements DeviceService {
  _Devices({this.sessionsDeleted = true});

  final bool sessionsDeleted;
  String? lastName;
  String? lastPassword;
  String? revokedId;
  bool verifiedPassword = false;

  final devices = [
    RegisteredDevice(
      id: 'existing',
      name: 'Kasir Depan',
      lastUsedAt: DateTime(2026, 11, 20, 10, 35),
    ),
  ];

  @override
  Future<List<RegisteredDevice>> listDevices() async => [...devices];

  @override
  Future<RegisteredDevice> registerDevice({
    String? name,
    String? password,
  }) async {
    lastName = name;
    lastPassword = password;
    final device = RegisteredDevice(
      id: 'new',
      name: name ?? 'Perangkat 1 · Usaha Uji',
    );
    devices.add(device);
    return device;
  }

  @override
  Future<bool> revokeDevice(String id, {required String password}) async {
    await verifyCurrentPassword(password);
    revokedId = id;
    devices.removeWhere((device) => device.id == id);
    return sessionsDeleted;
  }

  @override
  Future<void> verifyCurrentPassword(String password) async {
    if (password == 'salah') throw const AuthException('Sandi salah');
    verifiedPassword = true;
  }

  @override
  Future<void> unlockDevice(String id, {required String password}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Branches extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [
    Branch(
      id: 'store',
      organizationId: 'org',
      organizationName: 'Usaha Uji',
      name: 'Cabang Utama',
      inventoryEnabled: true,
      isActive: true,
      role: 'owner',
      isCurrent: true,
      canManage: true,
    ),
  ];
}

Future<_Devices> _pump(
  WidgetTester tester, {
  String role = 'owner',
  bool offline = false,
  bool sessionsDeleted = true,
  bool canChangeSettings = true,
  _Devices? service,
  _Storage? storage,
  _Auth? auth,
  bool business = false,
}) async {
  final devices = service ?? _Devices(sessionsDeleted: sessionsDeleted);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentRoleProvider.overrideWithValue(role),
        canProvider(Perm.storeSettings).overrideWithValue(canChangeSettings),
        settingsProvider.overrideWith(_Settings.new),
        isOfflineProvider.overrideWithValue(offline),
        branchesProvider.overrideWith(_Branches.new),
        deviceServiceProvider.overrideWithValue(devices),
        if (storage != null) deviceStorageProvider.overrideWithValue(storage),
        deviceTokenProvider.overrideWith((_) async => storage?.token),
        currentUserIdProvider.overrideWithValue('pemilik-uji'),
        currentUserProvider.overrideWithValue(null),
        profileProvider.overrideWith((_) async => null),
        hasEmailMembersProvider.overrideWithValue(false),
        cashRegisterStatusProvider.overrideWithValue(
          const CashRegisterStatus(CashRegisterMode.closed),
        ),
        if (auth != null) authNotifierProvider.overrideWith(() => auth),
        authorizedRegistersProvider.overrideWith((_) async => const []),
      ],
      child: MaterialApp(
        home: business ? const SettingsScreen() : const DeviceSettingsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return devices;
}

Future<void> _fillDialog(
  WidgetTester tester,
  String text,
  String action,
) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.tap(find.widgetWithText(FilledButton, action));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  testWidgets(
    'Perangkat tidak menawarkan keluar usaha atau sembunyikan Pemilik',
    (tester) async {
      await _pump(tester, storage: _Storage('existing'));
      expect(find.text('Lepaskan perangkat ini'), findsNothing);
      expect(find.text('Tampilkan saya di daftar kasir'), findsNothing);
    },
  );

  for (final (id, password) in [
    ('existing', 'benar'),
    (null, 'benar'),
    ('existing', 'salah'),
    (null, 'salah'),
  ]) {
    testWidgets('Pengaturan Keluar: id=$id sandi=$password', (tester) async {
      final storage = _Storage(id);
      final auth = _Auth();
      final devices = await _pump(
        tester,
        storage: storage,
        auth: auth,
        business: true,
      );
      await tester.ensureVisible(find.text('Keluar'));
      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      expect(find.text('Kata sandi Pemilik'), findsOneWidget);
      await _fillDialog(tester, password, 'Keluar');
      final success = password == 'benar';
      expect(storage.token, success ? isNull : 'token-uji');
      expect(storage.id, success ? isNull : id);
      expect(auth.exits, success ? 1 : 0);
      expect(devices.revokedId, success ? id : null);
      expect(devices.verifiedPassword, success);
      if (success && id == null) {
        expect(
          find.textContaining('Cabut juga perangkat ini dari daftar.'),
          findsOneWidget,
        );
      }
    });
  }

  testWidgets('Manajer bertoken tidak mendapat Keluar usaha', (tester) async {
    await _pump(
      tester,
      role: 'manager',
      storage: _Storage('existing'),
      business: true,
    );
    expect(find.text('Keluar'), findsNothing);
  });

  testWidgets('Keluar dari sesi email biasa tidak meminta kata sandi', (
    tester,
  ) async {
    final auth = _Auth();
    final devices = await _pump(tester, auth: auth, business: true);
    await tester.ensureVisible(find.text('Keluar'));
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    expect(find.text('Yakin mau keluar?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
    await tester.pumpAndSettle();
    expect(auth.exits, 1);
    expect(devices.verifiedPassword, isFalse);
  });

  testWidgets('Owner sees registered devices and last use', (tester) async {
    await _pump(tester);
    expect(find.text('Kasir Depan'), findsOneWidget);
    expect(find.textContaining('10:35'), findsOneWidget);
  });

  testWidgets('registration asks for a password and refreshes the list', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('Daftarkan perangkat ini'));
    await tester.pumpAndSettle();
    await _fillDialog(tester, 'Kasir Belakang', 'Lanjut');
    expect(
      tester.widget<TextField>(find.byType(TextField)).obscureText,
      isTrue,
    );
    await _fillDialog(tester, 'password', 'Daftarkan');
    expect(find.text('Kasir Belakang'), findsOneWidget);
  });

  testWidgets('nama kosong memakai nama otomatis dari server', (tester) async {
    final service = await _pump(tester);
    await tester.tap(find.byTooltip('Daftarkan perangkat ini'));
    await tester.pumpAndSettle();
    expect(find.text('Kosongkan untuk nama otomatis'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Lanjut'));
    await tester.pumpAndSettle();
    await _fillDialog(tester, 'password', 'Daftarkan');

    expect(service.lastName, isNull);
    expect(find.text('Perangkat 1 · Usaha Uji'), findsOneWidget);
  });

  testWidgets('daftar menyebut cabang aktif', (tester) async {
    await _pump(tester);

    expect(
      find.text('Daftar perangkat di cabang Cabang Utama.'),
      findsOneWidget,
    );
  });

  testWidgets('revoking a device removes it and shows the empty state', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cabut perangkat'));
    await tester.pumpAndSettle();
    await _fillDialog(tester, 'password', 'Cabut perangkat');
    expect(find.text('Belum ada perangkat terdaftar.'), findsOneWidget);
  });

  testWidgets('failed Auth session delete warns the Owner on screen', (
    tester,
  ) async {
    await _pump(tester, sessionsDeleted: false);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cabut perangkat'));
    await tester.pumpAndSettle();
    await _fillDialog(tester, 'password', 'Cabut perangkat');
    expect(find.textContaining('masih berlaku'), findsOneWidget);
  });

  testWidgets('Owner can update the idle interval', (tester) async {
    await _pump(tester);
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15 menit').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButton<int>>(find.byType(DropdownButton<int>))
          .value,
      15,
    );
  });

  testWidgets('non-Owner does not see the device list or registration action', (
    tester,
  ) async {
    await _pump(tester, role: 'manager');
    expect(find.text('Kasir Depan'), findsNothing);
    expect(find.byTooltip('Daftarkan perangkat ini'), findsNothing);
  });

  testWidgets('offline Owner cannot change registration', (tester) async {
    await _pump(tester, offline: true);
    final register = find.widgetWithIcon(
      IconButton,
      Icons.add_circle_outline_rounded,
    );
    expect(tester.widget<IconButton>(register).onPressed, isNull);
  });
}
