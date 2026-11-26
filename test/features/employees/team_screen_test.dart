import 'dart:async';

import 'package:etoong/config/permissions.dart';
import 'package:etoong/config/route_access_policy.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/employees/screens/team_screen.dart';
import 'package:etoong/features/employees/widgets/team_member_form.dart';
import 'package:etoong/features/employees/widgets/team_member_tile.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

const _weakPin =
    'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.';

TeamMember _member({
  String name = 'Budi',
  String role = 'staff',
  required bool active,
  required String status,
}) {
  return TeamMember(
    employeeId: '30000000-0000-0000-0000-000000000001',
    userId: '31000000-0000-0000-0000-000000000001',
    name: name,
    role: role,
    branchNames: const ['Pusat'],
    branchIds: const ['10000000-0000-0000-0000-000000000001'],
    isActive: active,
    status: status,
    isInternal: true,
    hasAccount: true,
  );
}

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role, this.permissions);

  final String role;
  final Set<String> permissions;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: permissions);
}

class _TeamNotifier extends TeamListNotifier {
  _TeamNotifier(this.members);

  final List<TeamMember> members;
  bool? lastActive;
  final resetPins = <String?>[];

  @override
  Future<List<TeamMember>> build() async => members;

  @override
  Future<void> refresh() async {}

  @override
  Future<void> setActive({
    required String employeeId,
    required bool active,
  }) async {
    lastActive = active;
  }

  @override
  Future<void> resetPin({
    required String employeeId,
    required String? userId,
    required String? newPin,
    required String actorPin,
  }) async {
    expect(actorPin, '246810');
    resetPins.add(newPin);
  }
}

class _ErrorTeamNotifier extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => throw Exception('Gagal memuat tim');

  @override
  Future<void> refresh() async {}
}

class _LoadingTeamNotifier extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() => Completer<List<TeamMember>>().future;
}

Future<TeamListNotifier> _pumpNotifier(
  WidgetTester tester, {
  required String role,
  required TeamListNotifier team,
  Set<String> permissions = const {Perm.staffManage},
  bool settle = true,
  double textScale = 1,
}) async {
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      storeAccessProvider.overrideWith(
        () => _AccessNotifier(role, permissions),
      ),
      teamListProvider.overrideWith(() => team),
    ],
  );
  addTearDown(container.dispose);
  await container.read(storeAccessProvider.future);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const TeamScreen(),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return team;
}

Future<_TeamNotifier> _pumpScreen(
  WidgetTester tester, {
  required String role,
  required List<TeamMember> members,
  double textScale = 1,
}) async {
  final team = _TeamNotifier(members);
  await _pumpNotifier(tester, role: role, team: team, textScale: textScale);
  return team;
}

void main() {
  testWidgets('PIN awal kosong tetap meminta PIN pelaku dan bisa disimpan', (
    tester,
  ) async {
    final values = <TeamMemberFormValues>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TeamMemberForm(
            title: 'Buat Akun',
            submitLabel: 'Buat',
            branches: const {},
            actorRole: 'owner',
            lockedName: 'Budi',
            withAccessFields: false,
            onSubmit: (value) async => values.add(value),
          ),
        ),
      ),
    );
    expect(find.text('PIN awal: 123456'), findsOneWidget);
    final submit = find.byKey(const Key('team-form-submit'));
    await tester.tap(submit);
    await tester.pump();
    expect(find.text('PIN Anda belum diisi'), findsOneWidget);
    await tester.tap(find.byKey(const Key('team-form-actor-pin')));
    await tester.pumpAndSettle();
    tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted('246810');
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(values.single.initialPin, isNull);
    expect(values.single.actorPin, '246810');
  });

  testWidgets(
    'PIN pilihan yang ditolak Edge tetap ditampilkan sebagai galat form',
    (tester) async {
      TeamMemberFormValues? submitted;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TeamMemberForm(
              title: 'Buat Akun',
              submitLabel: 'Buat',
              branches: const {},
              actorRole: 'owner',
              lockedName: 'Budi',
              withAccessFields: false,
              onSubmit: (value) async {
                submitted = value;
                throw const FunctionException(
                  status: 400,
                  details: {'error': _weakPin},
                );
              },
            ),
          ),
        ),
      );
      for (final (key, pin) in [
        ('team-form-initial-pin', '123456'),
        ('team-form-actor-pin', '246810'),
      ]) {
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted(pin);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const Key('team-form-submit')));
      await tester.pumpAndSettle();
      expect(submitted?.initialPin, '123456');
      expect(find.text(_weakPin), findsOneWidget);
    },
  );

  for (final newPin in [null, '864209']) {
    testWidgets('reset PIN ${newPin == null ? 'bawaan' : 'pilihan'}', (
      tester,
    ) async {
      final team = await _pumpScreen(
        tester,
        role: 'owner',
        members: [_member(active: true, status: 'active')],
      );
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset PIN'));
      await tester.pumpAndSettle();
      expect(
        find.text('Budi wajib mengganti PIN saat masuk berikutnya.'),
        findsOneWidget,
      );
      await tester.tap(
        find.text(newPin == null ? 'Kembalikan ke 123456' : 'Pakai PIN lain'),
      );
      await tester.pumpAndSettle();
      if (newPin != null) {
        tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted(newPin);
        await tester.pumpAndSettle();
      }
      expect(team.resetPins, isEmpty);
      tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted('246810');
      await tester.pumpAndSettle();
      expect(team.resetPins, [newPin]);
      expect(
        find.text(
          newPin == null
              ? 'PIN Budi sekarang 123456'
              : 'PIN Budi sudah diganti',
        ),
        findsOneWidget,
      );
    });
  }

  test('rute Karyawan mengikuti izin efektif pengelolaan staf', () {
    final uri = Uri.parse('/settings/karyawan');
    for (final role in Perm.rolePermissions.keys) {
      expect(
        defaultRouteAccessPolicy.evaluate(
          uri: uri,
          permissions: Perm.rolePermissions[role]!.toSet(),
        ),
        role == 'owner' || role == 'manager'
            ? RouteAccessDecision.allowed
            : RouteAccessDecision.denied,
        reason: role,
      );
    }
  });

  testWidgets('FAB Tambah Karyawan memakai staff.manage', (tester) async {
    final members = [_member(active: true, status: 'active')];
    final fab = find.widgetWithText(FloatingActionButton, 'Tambah Karyawan');

    await _pumpNotifier(
      tester,
      role: 'manager',
      team: _TeamNotifier(members),
      permissions: const {Perm.staffManage},
    );
    expect(fab, findsOneWidget);

    await _pumpNotifier(
      tester,
      role: 'manager',
      team: _TeamNotifier(members),
      permissions: const {Perm.attendanceManage},
    );
    expect(fab, findsNothing);
  });

  test(
    'filter status membedakan aktif, nonaktif, wajib ganti PIN, dan terkunci',
    () {
      final active = _member(active: true, status: 'active');
      final inactive = _member(active: false, status: 'inactive');
      final mustChange = _member(active: true, status: 'must_change_pin');
      final locked = _member(active: true, status: 'locked');

      expect(TeamStatusFilter.active.matches(active), isTrue);
      expect(TeamStatusFilter.inactive.matches(inactive), isTrue);
      expect(TeamStatusFilter.mustChangePin.matches(mustChange), isTrue);
      expect(TeamStatusFilter.locked.matches(locked), isTrue);
      expect(TeamStatusFilter.active.matches(locked), isFalse);
    },
  );

  testWidgets('Manajer tidak mendapat pilihan role Manajer', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TeamMemberForm(
            title: 'Tambah Karyawan',
            submitLabel: 'Buat',
            branches: {'10000000-0000-0000-0000-000000000001': 'Pusat'},
            actorRole: 'manager',
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('team-form-role')));
    await tester.pumpAndSettle();

    expect(find.text('Manajer'), findsNothing);
    expect(find.text('Kasir'), findsOneWidget);
    expect(find.text('Gudang'), findsOneWidget);
    expect(find.text('Staf'), findsWidgets);
  });

  testWidgets('Manajer tidak mendapat aksi untuk target Manajer', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      role: 'manager',
      members: [
        _member(
          name: 'Maya Manager',
          role: 'manager',
          active: true,
          status: 'active',
        ),
        _member(
          name: 'Sari Staff',
          role: 'staff',
          active: true,
          status: 'active',
        ),
      ],
    );

    final managerTile = find.ancestor(
      of: find.text('Maya Manager'),
      matching: find.byType(TeamMemberTile),
    );
    final staffTile = find.ancestor(
      of: find.text('Sari Staff'),
      matching: find.byType(TeamMemberTile),
    );

    expect(
      find.descendant(
        of: managerTile,
        matching: find.byType(PopupMenuButton<String>),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: staffTile,
        matching: find.byType(PopupMenuButton<String>),
      ),
      findsOneWidget,
    );
  });

  testWidgets('filter layar hanya menampilkan status yang dipilih', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      role: 'owner',
      members: [
        _member(name: 'A Aktif', active: true, status: 'active'),
        _member(name: 'B Nonaktif', active: false, status: 'inactive'),
        _member(name: 'C PIN', active: true, status: 'must_change_pin'),
        _member(name: 'D Terkunci', active: true, status: 'locked'),
      ],
    );

    expect(find.text('A Aktif'), findsOneWidget);
    expect(find.text('D Terkunci'), findsOneWidget);

    await tester.tap(find.byKey(const Key('team-filter-locked')));
    await tester.pumpAndSettle();

    expect(find.text('D Terkunci'), findsOneWidget);
    expect(find.text('A Aktif'), findsNothing);
    expect(find.text('B Nonaktif'), findsNothing);
    expect(find.text('C PIN'), findsNothing);
  });

  testWidgets('empty, error, dan loading memiliki state yang terlihat', (
    tester,
  ) async {
    await _pumpScreen(tester, role: 'owner', members: const []);
    expect(find.text('Belum ada karyawan di toko ini.'), findsOneWidget);

    await _pumpNotifier(tester, role: 'owner', team: _ErrorTeamNotifier());
    expect(find.text('Terjadi kesalahan. Coba lagi.'), findsOneWidget);
    expect(find.textContaining('Gagal memuat tim'), findsNothing);
    expect(find.text('Muat ulang'), findsOneWidget);

    await _pumpNotifier(
      tester,
      role: 'owner',
      team: _LoadingTeamNotifier(),
      settle: false,
    );
    expect(find.byKey(const Key('team-loading')), findsOneWidget);
  });

  testWidgets('form menampilkan validasi dan memakai PinPad untuk PIN', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TeamMemberForm(
            title: 'Tambah Karyawan',
            submitLabel: 'Buat',
            branches: {},
            actorRole: 'owner',
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('team-form-submit')));
    await tester.pump();
    expect(find.text('Nama karyawan wajib diisi'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('team-form-name')),
      'Karyawan Baru',
    );
    await tester.tap(find.byKey(const Key('team-form-initial-pin')));
    await tester.pumpAndSettle();
    expect(find.byType(PinPad), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PinPad),
        matching: find.byType(TextField),
      ),
      findsNothing,
    );
  });

  testWidgets('nonaktifkan memakai konfirmasi tanpa meminta PIN aktor', (
    tester,
  ) async {
    final team = await _pumpScreen(
      tester,
      role: 'owner',
      members: [_member(active: true, status: 'active')],
    );

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nonaktifkan'));
    await tester.pumpAndSettle();

    expect(find.text('Nonaktifkan karyawan?'), findsOneWidget);
    expect(find.byType(PinPad), findsNothing);

    await tester.tap(find.byKey(const Key('confirm-deactivate')));
    await tester.pumpAndSettle();
    expect(team.lastActive, isFalse);
  });

  testWidgets('form mempertahankan ID saat penyimpanan gagal dan dicoba lagi', (
    tester,
  ) async {
    final submitted = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TeamMemberForm(
            title: 'Tambah Karyawan',
            submitLabel: 'Buat',
            branches: const {},
            actorRole: 'owner',
            onSubmit: (values) async {
              submitted.add(values.employeeId);
              throw StateError('detail internal');
            },
          ),
        ),
      ),
    );
    await tester.enterText(find.byKey(const Key('team-form-name')), 'Budi');
    for (final key in ['team-form-initial-pin', 'team-form-actor-pin']) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      for (final digit in '123456'.split('')) {
        await tester.tap(find.text(digit).last);
        await tester.pump();
      }
      if (key == 'team-form-initial-pin') {
        await tester.tap(
          find.descendant(
            of: find.byType(PinPad),
            matching: find.widgetWithText(FilledButton, 'Lanjut'),
          ),
        );
      }
      await tester.pumpAndSettle();
    }
    final submit = find.byKey(const Key('team-form-submit'));
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Karyawan belum dapat disimpan'),
      findsOneWidget,
    );
    expect(find.textContaining('detail internal'), findsNothing);
    expect(find.text('Budi'), findsOneWidget);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(submitted, hasLength(2));
    expect(submitted.last, submitted.first);
  });

  for (final size in [const Size(360, 800), const Size(800, 1280)]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'layout ${size.width}x${size.height} skala $scale tidak overflow',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final overflows = <FlutterErrorDetails>[];
          final previous = FlutterError.onError;
          FlutterError.onError = (details) {
            if (details.exceptionAsString().contains('overflowed')) {
              overflows.add(details);
            } else {
              previous?.call(details);
            }
          };
          try {
            await _pumpScreen(
              tester,
              role: 'owner',
              members: [
                _member(
                  name: 'Karyawan dengan Nama Panjang',
                  active: true,
                  status: 'must_change_pin',
                ),
              ],
              textScale: scale,
            );
          } finally {
            FlutterError.onError = previous;
          }

          expect(overflows.map((detail) => detail.toString()), isEmpty);
        },
      );
    }
  }
}
