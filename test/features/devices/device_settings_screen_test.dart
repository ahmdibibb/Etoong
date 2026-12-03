import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_settings_screen.dart';
import 'package:etoong/features/devices/screens/this_device_settings_screen.dart';
import 'package:etoong/features/devices/services/device_service.dart';
import 'package:etoong/features/devices/widgets/device_pairing_codes_section.dart';
import 'package:etoong/features/devices/services/device_storage.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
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
  _Settings(this.error);

  final Object? error;

  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeId: 'store',
    storeName: 'Cabang Utama',
  );

  @override
  Future<bool> updateAutoLockMinutes(int minutes) async {
    if (error case final failure?) throw failure;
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
  String? unlockedId;
  bool verifiedPassword = false;
  String? pairingStore;
  String? revokedCode;
  Object? createPairingError;
  final pairingCodes = <PairingCode>[];

  @override
  Future<List<PairingCode>> listPairingCodes(String storeId) async => [
    ...pairingCodes,
  ];

  @override
  Future<CreatedPairingCode> createPairingCode(
    String storeId,
    String password,
  ) async {
    if (createPairingError case final error?) throw error;
    pairingStore = storeId;
    final expiresAt = DateTime(2026, 12, 4, 13, 30);
    pairingCodes.add(
      PairingCode(
        id: 'pair-id',
        createdAt: DateTime(2026, 12, 2, 13, 30),
        expiresAt: expiresAt,
      ),
    );
    return (
      id: 'pair-id',
      code: 'ABC-DEF',
      expiresAt: expiresAt,
      storeId: storeId,
    );
  }

  @override
  Future<void> revokePairingCode(String id) async {
    revokedCode = id;
    pairingCodes.removeWhere((code) => code.id == id);
  }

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
  Future<void> unlockDevice(String id, {required String password}) async {
    unlockedId = id;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Branches extends BranchesNotifier {
  _Branches({this.multiple = false});

  final bool multiple;

  @override
  Future<List<Branch>> build() async => [
    const Branch(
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
    if (multiple)
      const Branch(
        id: 'outlet',
        organizationId: 'org',
        organizationName: 'Usaha Uji',
        name: 'Cabang Kedua',
        inventoryEnabled: true,
        isActive: true,
        role: 'owner',
        isCurrent: false,
        canManage: true,
      ),
  ];
}

class _TeamList extends TeamListNotifier {
  _TeamList(this.members);
  final List<TeamMember> members;

  @override
  Future<List<TeamMember>> build() async => members;
}

class _SelectedReg extends SelectedRegisterNotifier {
  _SelectedReg(this.initial);

  final Register? initial;

  @override
  Future<Register?> build() async => initial;

  @override
  Future<void> select(Register? register) async {
    state = AsyncData(register);
  }
}

class _Workspace extends WorkspaceNotifier {
  _Workspace(super.initial);
}

Future<_Devices> _pump(
  WidgetTester tester, {
  String role = 'owner',
  bool offline = false,
  bool sessionsDeleted = true,
  bool canChangeSettings = true,
  bool? canSelectRegister,
  _Devices? service,
  _Storage? storage,
  _Auth? auth,
  bool business = false,
  bool thisDevice = false,
  OwnerWorkspace workspace = OwnerWorkspace.pusat,
  bool multiple = false,
  Object? settingsError,
  List<TeamMember> team = const [],
  List<Register> registers = const [],
  Register? selectedRegister,
  bool withRouter = false,
}) async {
  final devices = service ?? _Devices(sessionsDeleted: sessionsDeleted);
  final rolePerms = Perm.rolePermissions[role]?.toSet() ?? const <String>{};
  final allowSettings = canChangeSettings && role == StoreRole.owner;
  final allowShiftManage =
      canSelectRegister ?? rolePerms.contains(Perm.shiftManage);
  final overrides = [
    currentRoleProvider.overrideWithValue(role),
    canProvider(Perm.storeSettings).overrideWithValue(allowSettings),
    canProvider(Perm.shiftManage).overrideWithValue(allowShiftManage),
    canProvider(Perm.posSell).overrideWithValue(rolePerms.contains(Perm.posSell)),
    settingsProvider.overrideWith(() => _Settings(settingsError)),
    isOfflineProvider.overrideWithValue(offline),
    branchesProvider.overrideWith(() => _Branches(multiple: multiple)),
    deviceServiceProvider.overrideWithValue(devices),
    if (storage != null) deviceStorageProvider.overrideWithValue(storage),
    deviceTokenProvider.overrideWith((_) async => storage?.token),
    teamListProvider.overrideWith(() => _TeamList(team)),
    currentUserIdProvider.overrideWithValue('pemilik-uji'),
    currentUserProvider.overrideWithValue(null),
    profileProvider.overrideWith((_) async => null),
    hasEmailMembersProvider.overrideWithValue(false),
    cashRegisterStatusProvider.overrideWithValue(
      const CashRegisterStatus(CashRegisterMode.closed),
    ),
    if (auth != null) authNotifierProvider.overrideWith(() => auth),
    workspaceProvider.overrideWith(() => _Workspace(workspace)),
    authorizedRegistersProvider.overrideWith((_) async => registers),
    selectedRegisterProvider.overrideWith(() => _SelectedReg(selectedRegister)),
  ];
  if (withRouter) {
    final router = GoRouter(
      initialLocation: '/settings/perangkat',
      routes: [
        GoRoute(
          path: '/settings/perangkat',
          builder: (_, _) => const DeviceSettingsScreen(),
        ),
        GoRoute(
          path: '/device-connect',
          builder: (_, _) => const Scaffold(body: Text('at /device-connect')),
        ),
        GoRoute(
          path: '/settings/karyawan',
          builder: (_, _) => const Scaffold(body: Text('at /settings/karyawan')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
  } else {
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          home: business
            ? const SettingsScreen()
            : thisDevice
            ? const ThisDeviceSettingsScreen()
            : const DeviceSettingsScreen(),
        ),
      ),
    );
  }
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
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('galat server saat menyimpan kunci otomatis dipetakan (Perangkat ini)', (
    tester,
  ) async {
    await _pump(
      tester,
      thisDevice: true,
      settingsError: const PostgrestException(
        code: '42501',
        message: 'Detail izin internal',
      ),
    );
    final dropdown = find.byType(DropdownButton<int>);
    await tester.ensureVisible(dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('10 menit').last);
    await tester.pumpAndSettle();
    expect(
      find.text('Anda tidak berhak melakukan tindakan ini.'),
      findsOneWidget,
    );
    expect(find.text('Detail izin internal'), findsNothing);
    expect(find.text('Gagal menyimpan kunci otomatis.'), findsNothing);
    expect(tester.widget<DropdownButton<int>>(dropdown).value, 5);
  });

  testWidgets('non-Pemilik tidak melihat bagian kode pasang', (tester) async {
    await _pump(tester, role: 'manager');
    expect(find.text('Buat kode pasang'), findsNothing);
    expect(find.text('Kode pasang aktif'), findsNothing);
  });

  for (final multiple in [false, true]) {
    testWidgets(
      'buat kode: pemilih cabang hanya untuk beberapa cabang ($multiple)',
      (tester) async {
        final service = await _pump(tester, multiple: multiple);
        final create = find.text('Buat kode pasang');
        if (multiple) {
          expect(find.text('Pilih outlet'), findsOneWidget);
          expect(find.text('Cabang aktif sekarang'), findsNothing);
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Buat kode pasang'),
                )
                .onPressed,
            isNull,
          );
          final branchTrigger = find.descendant(
            of: find.byType(DevicePairingCodesSection),
            matching: find.byKey(const ValueKey('anchored-select-trigger')),
          );
          await tester.ensureVisible(branchTrigger);
          await tester.pumpAndSettle();
          await tester.tap(branchTrigger);
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(MenuItemButton, 'Cabang Kedua'));
          await tester.pumpAndSettle();
        }
        await tester.scrollUntilVisible(create, 180);
        await tester.tap(create);
        await tester.pumpAndSettle();
        expect(find.text('Pilih cabang'), findsNothing);
        expect(find.text('Kata sandi Pemilik'), findsOneWidget);
        await _fillDialog(tester, 'benar', 'Buat kode');
        expect(service.pairingStore, multiple ? 'outlet' : 'store');
        expect(find.text('ABC-DEF'), findsOneWidget);
        final messenger = tester.binding.defaultBinaryMessenger;
        const share = MethodChannel('dev.fluttercommunity.plus/share');
        String? copied;
        String? shared;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        });
        messenger.setMockMethodCallHandler(share, (call) async {
          shared = (call.arguments as Map)['text'] as String;
          return 'shared';
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(SystemChannels.platform, null);
          messenger.setMockMethodCallHandler(share, null);
        });
        await tester.tap(find.text('Salin'));
        await tester.pumpAndSettle();
        expect(copied, 'ABC-DEF');
        await tester.tap(find.text('Bagikan'));
        await tester.pumpAndSettle();
        expect(shared, contains('ABC-DEF'));
        expect(shared, contains('WIB'));
        expect(shared, contains('1. Di perangkat baru, buka aplikasi Etoong.'));
        expect(
          shared,
          contains(
            '2. Di layar awal atau layar Masuk, ketuk "Punya kode pasang?".',
          ),
        );
        expect(shared, contains('3. Masukkan kode ini sebelum batas berlaku.'));
        expect(shared, contains('Pengaturan › Keluar.'));
        await tester.tap(find.text('Selesai'));
        await tester.pumpAndSettle();
        expect(find.text('ABC-DEF'), findsNothing);

        final revoke = find.text('Cabut');
        await tester.scrollUntilVisible(revoke, 160);
        await tester.tap(revoke);
        await tester.pumpAndSettle();
        expect(service.revokedCode, isNull);
        expect(find.text('Kata sandi Pemilik'), findsNothing);
        await tester.tap(find.widgetWithText(FilledButton, 'Cabut kode'));
        await tester.pumpAndSettle();
        expect(service.revokedCode, 'pair-id');
        expect(find.text('Cabut'), findsNothing);
      },
    );
  }

  for (final (error, message) in [
    (
      const AuthException(
        'Invalid login credentials',
        code: 'invalid_credentials',
      ),
      'Kata sandi salah.',
    ),
    (
      const PostgrestException(
        message: 'Maksimal 5 kode pasang aktif',
        code: '23514',
      ),
      'Maksimal 5 kode pasang aktif',
    ),
    (
      const PostgrestException(
        message: 'Terlalu banyak aksi perangkat',
        code: '53400',
      ),
      'Terlalu banyak aksi perangkat. Coba lagi nanti.',
    ),
  ]) {
    testWidgets('galat buat kode ditampilkan: $message', (tester) async {
      await _pump(tester, service: _Devices()..createPairingError = error);
      final create = find.widgetWithText(FilledButton, 'Buat kode pasang');
      await tester.scrollUntilVisible(create, 180);
      await tester.tap(create);
      await tester.pumpAndSettle();
      await _fillDialog(tester, 'sandi', 'Buat kode');
      expect(find.text(message), findsOneWidget);
      expect(find.text('Kode pasang siap'), findsNothing);
    });
  }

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

  testWidgets(
    'Jadikan perangkat ini kasir outlet menolak jika belum ada karyawan non-Pemilik (R1.b)',
    (tester) async {
      await _pump(
        tester,
        withRouter: true,
        team: const [
          TeamMember(
            employeeId: 'own',
            userId: 'pemilik-uji',
            name: 'Pemilik',
            role: 'owner',
            branchNames: ['Cabang Utama'],
            branchIds: ['store'],
            isActive: true,
            status: 'active',
            isInternal: false,
            hasAccount: true,
          ),
        ],
      );
      final cta = find.text('Jadikan perangkat ini kasir outlet');
      await tester.scrollUntilVisible(cta, 180);
      await tester.ensureVisible(cta);
      await tester.pumpAndSettle();
      await tester.tap(cta);
      await tester.pumpAndSettle();
      expect(find.text('Belum ada karyawan'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Tambah karyawan'));
      await tester.pumpAndSettle();
      expect(find.text('at /settings/karyawan'), findsOneWidget);
    },
  );

  testWidgets(
    'Jadikan perangkat ini kasir outlet membuka dialog di tempat tanpa /device-connect (T5)',
    (tester) async {
      await _pump(
        tester,
        withRouter: true,
        team: const [
          TeamMember(
            employeeId: 'emp-1',
            userId: 'kasir-1',
            name: 'Sari',
            role: 'cashier',
            branchNames: ['Cabang Utama'],
            branchIds: ['store'],
            isActive: true,
            status: 'active',
            isInternal: true,
            hasAccount: true,
          ),
        ],
      );
      final cta = find.text('Jadikan perangkat ini kasir outlet');
      await tester.scrollUntilVisible(cta, 180);
      await tester.ensureVisible(cta);
      await tester.pumpAndSettle();
      await tester.tap(cta);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('at /device-connect'), findsNothing);
      expect(
        find.widgetWithText(TextField, 'Kata sandi Pemilik'),
        findsOneWidget,
      );
    },
  );

  testWidgets('tombol kasir outlet disembunyikan saat perangkat sudah bertoken', (
    tester,
  ) async {
    await _pump(tester, storage: _Storage('dev-1'));
    expect(find.text('Jadikan perangkat ini kasir outlet'), findsNothing);
    expect(find.byTooltip('Jadikan perangkat ini kasir outlet'), findsNothing);
  });

  testWidgets('daftar dikelompokkan dan aksi bekerja di cabang lain', (tester) async {
    final service = _Devices();
    service.devices
      ..clear()
      ..addAll([
        RegisteredDevice.fromJson({
          'id': 'active-device',
          'name': 'Kasir Depan',
          'store_id': 'store',
          'store_name': 'Cabang Utama',
        }),
        RegisteredDevice.fromJson({
          'id': 'other-device',
          'name': 'Kasir Belakang',
          'store_id': 'outlet',
          'store_name': 'Cabang Kedua',
        }),
      ]);
    await _pump(tester, service: service, multiple: true);
    expect(find.textContaining('Daftar perangkat di cabang'), findsNothing);
    final registeredSection = find.byKey(const Key('registered-devices-section'));
    final first = find
        .descendant(of: registeredSection, matching: find.text('Cabang Utama'))
        .first;
    final activeDevice = find.widgetWithText(ListTile, 'Kasir Depan');
    final second = find
        .descendant(of: registeredSection, matching: find.text('Cabang Kedua'))
        .first;
    final device = find.widgetWithText(ListTile, 'Kasir Belakang');
    expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(activeDevice).dy));
    expect(tester.getTopLeft(activeDevice).dy, lessThan(tester.getTopLeft(second).dy));
    expect(tester.getTopLeft(second).dy, lessThan(tester.getTopLeft(device).dy));

    final menu = find.descendant(
      of: device,
      matching: find.byType(PopupMenuButton<String>),
    );
    await tester.ensureVisible(menu);
    await tester.pumpAndSettle();
    // U13: menu titik tiga hanya berisi "Cabut perangkat" (Buka blokir dihapus dari layar).
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('Buka blokir'), findsNothing);
    await tester.tap(find.text('Cabut perangkat'));
    await tester.pumpAndSettle();
    await _fillDialog(tester, 'password', 'Cabut perangkat');

    expect(service.unlockedId, isNull);
    expect(service.revokedId, 'other-device');
    expect(device, findsNothing);
    expect(find.text('Kasir Depan'), findsOneWidget);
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

  testWidgets('Owner di Perangkat ini dapat mengubah kunci otomatis dan pusat menyembunyikannya (C4)', (tester) async {
    await _pump(tester);
    expect(find.text('Laci perangkat ini'), findsNothing);
    expect(find.text('Kunci otomatis'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, thisDevice: true);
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

  testWidgets('Manajer bertoken dapat mengganti laci dan melihat kunci otomatis Diatur Pemilik (C4)', (
    tester,
  ) async {
    const regA = Register(
      id: 'r1',
      storeId: 'store',
      code: 'KSR-01',
      name: 'Kasir Utama',
      isActive: true,
    );
    const regB = Register(
      id: 'r2',
      storeId: 'store',
      code: 'KSR-02',
      name: 'Kasir Express',
      isActive: true,
    );
    await _pump(
      tester,
      role: StoreRole.manager,
      thisDevice: true,
      storage: _Storage('dev-1'),
      registers: const [regA, regB],
      selectedRegister: regA,
    );

    expect(find.text('Laci perangkat ini'), findsOneWidget);
    expect(find.text('Kasir Utama'), findsOneWidget);
    expect(find.byType(DropdownButton<int>), findsNothing);
    expect(find.text('Diatur Pemilik'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('anchored-select-trigger')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kasir Express').last);
    await tester.pumpAndSettle();
    expect(find.text('Kasir Express'), findsOneWidget);
    // K3b: pilih laci memakai snackbar khusus, bukan alert perubahan outlet.
    expect(find.text('Laci perangkat ini: Kasir Express.'), findsOneWidget);
    expect(find.textContaining('Anda baru saja mengubah'), findsNothing);
  });

  testWidgets('K3b Pemilik di outlet: pilih laci menampilkan snackbar Laci perangkat ini, kunci otomatis menampilkan alert perubahan outlet', (
    tester,
  ) async {
    const regA = Register(
      id: 'r1',
      storeId: 'store',
      code: 'KSR-01',
      name: 'Kasir Utama',
      isActive: true,
    );
    const regB = Register(
      id: 'r2',
      storeId: 'store',
      code: 'KSR-02',
      name: 'Kasir Express',
      isActive: true,
    );
    await _pump(
      tester,
      role: StoreRole.owner,
      thisDevice: true,
      workspace: OwnerWorkspace.outlet,
      registers: const [regA, regB],
      selectedRegister: regA,
    );

    await tester.tap(find.byKey(const ValueKey('anchored-select-trigger')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kasir Express').last);
    await tester.pumpAndSettle();
    expect(find.text('Laci perangkat ini: Kasir Express.'), findsOneWidget);
    expect(find.textContaining('Anda baru saja mengubah'), findsNothing);

    ScaffoldMessenger.of(
      tester.element(find.byType(ThisDeviceSettingsScreen)),
    ).clearSnackBars();
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10 menit').last);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Anda baru saja mengubah pengaturan perangkat ini di outlet Cabang Utama.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Kasir di Perangkat ini melihat laci dan kunci otomatis baca-saja (C4)', (
    tester,
  ) async {
    const regA = Register(
      id: 'r1',
      storeId: 'store',
      code: 'KSR-01',
      name: 'Kasir Utama',
      isActive: true,
    );
    await _pump(
      tester,
      role: StoreRole.cashier,
      thisDevice: true,
      storage: _Storage('dev-1'),
      registers: const [regA],
      selectedRegister: regA,
    );

    expect(find.text('Diatur Manajer'), findsOneWidget);
    expect(find.text('Diatur Pemilik'), findsOneWidget);
    expect(find.byType(DropdownButton<int>), findsNothing);

    expect(find.byKey(const ValueKey('anchored-select-trigger')), findsNothing);
    await tester.tap(find.text('Laci perangkat ini'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih laci perangkat ini'), findsNothing);
  });

  testWidgets('non-Owner does not see the device list or registration action', (
    tester,
  ) async {
    await _pump(tester, role: 'manager');
    expect(find.text('Kasir Depan'), findsNothing);
    expect(find.byTooltip('Jadikan perangkat ini kasir outlet'), findsNothing);
  });

  testWidgets('offline Owner cannot change registration', (tester) async {
    await _pump(tester, offline: true);
    final register = find.byKey(const Key('make-cashier-device-cta'));
    expect(tester.widget<OutlinedButton>(register).onPressed, isNull);
  });

  testWidgets(
    'F3-5 menampilkan filter Semua outlet / per outlet beserta jumlah, kartu rapi, dan hanya Cabut perangkat (U13)',
    (tester) async {
      final service = _Devices();
      service.devices
        ..clear()
        ..addAll([
          RegisteredDevice.fromJson({
            'id': 'dev-1',
            'name': 'Kasir Depan',
            'store_id': 'store',
            'store_name': 'Cabang Utama',
            'last_used_at': '2026-12-01T10:15:00Z',
          }),
          RegisteredDevice.fromJson({
            'id': 'dev-2',
            'name': 'Kasir Belakang',
            'store_id': 'outlet',
            'store_name': 'Cabang Kedua',
          }),
        ]);
      await _pump(tester, service: service, multiple: true);

      final outletFilter = find.byKey(const Key('device-outlet-filter'));
      expect(outletFilter, findsOneWidget);
      expect(find.text('Semua outlet (2)'), findsWidgets);
      expect(find.text('Outlet: Cabang Utama'), findsOneWidget);
      expect(find.text('Outlet: Cabang Kedua'), findsOneWidget);
      expect(find.textContaining('Terakhir dipakai'), findsOneWidget);
      expect(find.text('Belum pernah dipakai'), findsOneWidget);

      await tester.tap(outletFilter);
      await tester.pumpAndSettle();
      expect(find.text('Cabang Utama (1)').last, findsOneWidget);
      expect(find.text('Cabang Kedua (1)').last, findsOneWidget);
      await tester.tap(find.text('Cabang Kedua (1)').last);
      await tester.pumpAndSettle();

      expect(find.text('Kasir Belakang'), findsOneWidget);
      expect(find.text('Kasir Depan'), findsNothing);
    },
  );

  testWidgets(
    'F3-5 menampilkan state kosong per outlet dan state galat beserta muat ulang',
    (tester) async {
      final service = _Devices();
      await _pump(tester, service: service, multiple: true);

      final outletFilter = find.byKey(const Key('device-outlet-filter'));
      await tester.tap(outletFilter);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cabang Kedua (0)').last);
      await tester.pumpAndSettle();

      expect(
        find.text('Belum ada perangkat aktif di outlet ini.'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentRoleProvider.overrideWithValue('owner'),
            currentUserIdProvider.overrideWithValue('pemilik-uji'),
            deviceTokenProvider.overrideWith((_) async => null),
            isOfflineProvider.overrideWithValue(false),
            registeredDevicesProvider.overrideWith(
              (_) => Future<List<RegisteredDevice>>.error(
                Exception('gagal memuat'),
              ),
            ),
            branchesProvider.overrideWith(() => _Branches()),
          ],
          child: const MaterialApp(home: DeviceSettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Daftar perangkat tidak dapat dimuat.'),
        findsOneWidget,
      );
      expect(find.text('Coba lagi'), findsOneWidget);
    },
  );
}
