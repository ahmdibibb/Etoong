import 'dart:async';
import 'dart:convert';

import 'package:etoong/config/app_access.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/devices/screens/device_login_screen.dart';
import 'package:etoong/features/devices/screens/device_settings_screen.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/employees/screens/team_screen.dart';
import 'package:etoong/features/employees/widgets/team_member_form.dart';
import 'package:etoong/features/pin/models/pin_models.dart';
import 'package:etoong/features/pin/providers/pin_providers.dart';
import 'package:etoong/features/pin/repositories/pin_repository.dart';
import 'package:etoong/features/pin/screens/change_pin_screen.dart';
import 'package:etoong/features/pin/screens/set_pin_screen.dart';
import 'package:etoong/features/pin/widgets/default_pin_reminder.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/features/pin/widgets/pin_settings_sheets.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/utils/adaptive_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _name = 'Karyawan dengan Nama Panjang';
const _employee = DeviceEmployee(
  employeeId: 'e',
  name: _name,
  locked: false,
  pinIsDefault: true,
);
const _user = User(
  id: 'u',
  appMetadata: {},
  userMetadata: null,
  aud: '',
  createdAt: '',
);
const _reminder = 'PIN Anda masih 123456. Ganti sekarang?';

class _Access extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: 'owner',
    permissions: {Perm.staffManage, Perm.storeSettings},
  );
}

class _Team extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => const [
    TeamMember(
      employeeId: 'e',
      userId: 'u',
      name: _name,
      role: 'staff',
      branchNames: ['Cabang dengan Nama Panjang'],
      branchIds: ['s'],
      isActive: true,
      status: 'active',
      isInternal: true,
      hasAccount: true,
    ),
  ];
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(storeId: 's');
}

class _PinRepository implements PinRepository {
  _PinRepository(this.pending);

  final Future<void> pending;

  @override
  Future<void> ensureOwnerDefaultPin() => pending;

  @override
  Future<MyPinStatus> getStatus() async =>
      const MyPinStatus(hasPin: false, mustChange: false);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _open(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _target(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: finder.toString());
  expect(size.height, greaterThanOrEqualTo(48), reason: finder.toString());
}

void _keypadTargets(WidgetTester tester) {
  final targets = find.descendant(
    of: find.byType(PinPad),
    matching: find.byType(InkWell),
  );
  final count =
      tester.widget<PinPad>(find.byType(PinPad).first).submitOnComplete
      ? 12
      : 13;
  expect(targets, findsNWidgets(count));
  for (var i = 0; i < count; i++) {
    _target(tester, targets.at(i));
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final size in const [Size(360, 800), Size(1024, 720), Size(1280, 800)]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('H1b ${size.width}x${size.height} skala $scale', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        Future<void> pump(
          Widget home, {
          List<Override> overrides = const [],
          GlobalKey<NavigatorState>? navigator,
          bool settle = true,
        }) async {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                isOfflineProvider.overrideWithValue(false),
                currentUserProvider.overrideWithValue(_user),
                ...overrides,
              ],
              child: MaterialApp(
                navigatorKey: navigator,
                theme: AppTheme.lightTheme,
                builder: (context, child) {
                  return MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(scale)),
                    child: navigator == null
                        ? child!
                        : DefaultPinReminder(
                            navigatorKey: navigator,
                            child: child!,
                          ),
                  );
                },
                home: home,
              ),
            ),
          );
          if (settle) await tester.pumpAndSettle();
        }

        await pump(
          Scaffold(
            body: Builder(
              builder: (context) {
                return TextButton(
                  onPressed: () => showAdaptiveSheet<void>(
                    context: context,
                    builder: (_) => const TeamMemberForm(
                      title: 'Tambah Karyawan',
                      submitLabel: 'Buat',
                      branches: {'s': 'Cabang dengan Nama Panjang'},
                      initialStoreId: 's',
                      actorRole: 'owner',
                    ),
                  ),
                  child: const Text('Buka form'),
                );
              },
            ),
          ),
        );
        await _open(tester, find.text('Buka form'));
        expect(find.text('PIN awal: 123456'), findsOneWidget);
        final custom = find.byKey(const Key('team-form-initial-pin'));
        _target(tester, custom);
        final submit = find.byKey(const Key('team-form-submit'));
        _target(tester, submit);
        expect(
          find.text('Anda akan diminta PIN Anda untuk konfirmasi.'),
          findsOneWidget,
        );
        await _open(tester, custom);
        _keypadTargets(tester);
        tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted('864209');
        await tester.pumpAndSettle();
        expect(find.text('PIN pilihan sudah diisi'), findsOneWidget);
        _target(tester, find.widgetWithText(TextButton, 'Pakai 123456'));
        final name = find.byKey(const Key('team-form-name'));
        await tester.ensureVisible(name);
        await tester.enterText(name, 'Nina');
        await _open(tester, submit);
        expect(find.text('Konfirmasi dengan PIN Anda'), findsOneWidget);
        _keypadTargets(tester);
        final cancel = find.widgetWithText(TextButton, 'Batal');
        _target(tester, cancel);
        await _open(tester, cancel);
        expect(find.text('Nina'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'form dan PIN pilihan');

        await pump(
          const TeamScreen(),
          overrides: [
            storeAccessProvider.overrideWith(_Access.new),
            teamListProvider.overrideWith(_Team.new),
          ],
        );
        await _open(tester, find.byType(PopupMenuButton<String>));
        await _open(tester, find.text('Reset PIN'));
        expect(
          find.text('$_name wajib mengganti PIN saat masuk berikutnya.'),
          findsOneWidget,
        );
        _target(
          tester,
          find.widgetWithText(FilledButton, 'Kembalikan ke 123456'),
        );
        final resetOther = find.widgetWithText(
          OutlinedButton,
          'Pakai PIN lain',
        );
        _target(tester, resetOther);
        await _open(tester, resetOther);
        _keypadTargets(tester);
        tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted('864209');
        await tester.pumpAndSettle();
        expect(find.text('PIN Anda'), findsOneWidget);
        _keypadTargets(tester);
        expect(tester.takeException(), isNull, reason: 'reset dan PIN pelaku');

        await pump(
          const DeviceLoginScreen(),
          overrides: [
            deviceRosterProvider.overrideWith(
              (_) async => (storeId: null, employees: const [_employee]),
            ),
          ],
        );
        final picker = find.widgetWithText(OutlinedButton, 'Pilih Karyawan');
        _target(tester, picker);
        await _open(tester, picker);
        await _open(tester, find.widgetWithText(MenuItemButton, _name));
        expect(find.text('PIN awal: 123456'), findsOneWidget);
        _keypadTargets(tester);
        expect(find.text('Pilih nama lain'), findsNothing);
        expect(tester.takeException(), isNull, reason: 'PIN perangkat');

        final pending = Completer<void>();
        await pump(
          const SetPinScreen(),
          settle: false,
          overrides: [
            pinRepositoryProvider.overrideWithValue(
              _PinRepository(pending.future),
            ),
          ],
        );
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'set PIN loading');
        pending.complete();
        await tester.pumpAndSettle();
        expect(find.byType(PinPad), findsOneWidget);
        _keypadTargets(tester);
        _target(tester, find.widgetWithText(TextButton, 'Coba lagi'));
        expect(tester.takeException(), isNull, reason: 'set PIN cadangan');

        await pump(
          const ChangePinScreen(),
          overrides: [
            deviceTokenProvider.overrideWith((_) async => 'perangkat-uji'),
          ],
        );
        _keypadTargets(tester);
        _target(tester, find.widgetWithText(TextButton, 'Keluar Kasir'));
        expect(tester.takeException(), isNull, reason: 'ganti PIN wajib');

        await pump(
          const DeviceSettingsScreen(),
          overrides: [
            currentRoleProvider.overrideWithValue('owner'),
            storeAccessProvider.overrideWith(_Access.new),
            canProvider(Perm.storeSettings).overrideWithValue(true),
            settingsProvider.overrideWith(_Settings.new),
            registeredDevicesProvider.overrideWith((_) async => const []),
          ],
        );
        expect(tester.takeException(), isNull, reason: 'pengaturan perangkat');
        expect(find.text('Tampilkan saya di daftar kasir'), findsNothing);

        final auth = StreamController<AuthState>();
        addTearDown(auth.close);
        await pump(
          const Scaffold(body: Text('Kasir')),
          navigator: GlobalKey(),
          overrides: [
            authStateProvider.overrideWith((_) => auth.stream),
            appAccessProvider.overrideWith((ref) async {
              await ref.watch(myPinStatusProvider.future);
              return AppAccessState.ready;
            }),
            myPinStatusProvider.overrideWith(
              (_) async => const MyPinStatus(
                hasPin: true,
                mustChange: false,
                isDefault: true,
              ),
            ),
          ],
        );
        final token = base64Url.encode(
          utf8.encode('{"session_id":"session","iat":1}'),
        );
        auth.add(
          AuthState(
            AuthChangeEvent.signedIn,
            Session(
              accessToken: 'header.$token.signature',
              tokenType: 'bearer',
              user: _user,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(_reminder), findsOneWidget);
        _target(tester, find.widgetWithText(TextButton, 'Nanti'));
        final change = find.widgetWithText(FilledButton, 'Ganti');
        _target(tester, change);
        expect(tester.takeException(), isNull, reason: 'dialog pengingat');
        await _open(tester, change);
        _keypadTargets(tester);
        expect(tester.takeException(), isNull, reason: 'sheet ganti PIN');

        await pump(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showForgotPinSheet(context),
                child: const Text('Buka pemulihan'),
              ),
            ),
          ),
        );
        await _open(tester, find.text('Buka pemulihan'));
        _keypadTargets(tester);
        for (var i = 0; i < 2; i++) {
          tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted('864209');
          await tester.pumpAndSettle();
        }
        _target(tester, find.widgetWithText(FilledButton, 'Pulihkan PIN'));
        expect(tester.takeException(), isNull, reason: 'sheet pemulihan PIN');
      });
    }
  }
}
