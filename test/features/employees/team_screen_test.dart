import 'dart:async';

import 'package:etoong/config/permissions.dart';
import 'package:etoong/config/route_access_policy.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/employees/screens/team_screen.dart';
import 'package:etoong/features/employees/services/employee_service.dart';
import 'package:etoong/features/employees/widgets/team_member_form.dart';
import 'package:etoong/features/employees/widgets/team_member_tile.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show FunctionException, PostgrestException;

const _weakPin =
    'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.';
const _duplicateNip = 'NIP sudah dipakai karyawan lain.';
const _submit = Key('team-form-submit');

TeamMember _profileMember({
  String? employeeId = 'employee',
  String? userId = 'another-user',
  String? role = 'staff',
  bool internal = true,
  String? homeStoreId,
}) {
  return TeamMember.fromJson({
    'employee_id': employeeId,
    'user_id': userId,
    'name': 'Ayu',
    'role': role,
    'is_active': true,
    'status': 'active',
    'has_account': userId != null,
    'is_internal': internal,
    'branch_ids': ['branch'],
    'branch_names': ['Pusat'],
    'position': 'Pekerja Lepas',
    'phone': '08123456789',
    'employee_number': 'AB12',
    'contact_email': 'ayu@example.com',
    'home_store_id': homeStoreId,
  });
}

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

class _Branches extends BranchesNotifier {
  _Branches([this.list = const []]);

  final List<Branch> list;

  @override
  Future<List<Branch>> build() async => list;
}

class _Settings extends SettingsNotifier {
  _Settings(this.storeId);

  final String? storeId;

  @override
  SettingsState build() => SettingsState.initial().copyWith(storeId: storeId);
}

class _TeamNotifier extends TeamListNotifier {
  _TeamNotifier(this.members);

  final List<TeamMember> members;
  bool? lastActive;
  final resetPins = <String?>[];
  Map<String, Object?>? createdEmployee;
  Map<String, Object?>? linkedAccount;
  Map<String, Object?>? accessUpdate;
  Map<String, String?>? profileUpdate;
  Object? profileError;

  @override
  Future<void> updateAccess({
    required String employeeId,
    required String role,
    required List<String> branchIds,
    String? storeId,
  }) async {
    accessUpdate = {
      'employeeId': employeeId,
      'role': role,
      'branchIds': branchIds,
      'storeId': storeId,
    };
  }

  @override
  Future<void> createEmployee({
    required String storeId,
    required String employeeId,
    required String fullName,
    required String role,
    required String? initialPin,
    required String actorPin,
    required List<String> branchIds,
    String? position,
    String? phone,
    String? employeeNumber,
    String? contactEmail,
  }) async {
    createdEmployee = {
      'storeId': storeId,
      'name': fullName,
      'role': role,
      'initialPin': initialPin,
      'actorPin': actorPin,
      'branchIds': branchIds,
      'position': position,
      'phone': phone,
      'employeeNumber': employeeNumber,
      'contactEmail': contactEmail,
    };
  }

  @override
  Future<void> linkEmployee({
    required String employeeId,
    required String? initialPin,
    required String actorPin,
  }) async {
    linkedAccount = {
      'employeeId': employeeId,
      'initialPin': initialPin,
      'actorPin': actorPin,
    };
  }

  @override
  Future<void> updateProfile({
    required String employeeId,
    required String? position,
    required String? phone,
    required String? employeeNumber,
    required String? contactEmail,
    String? storeId,
  }) async {
    profileUpdate = {
      'employeeId': employeeId,
      'position': position,
      'phone': phone,
      'employeeNumber': employeeNumber,
      'contactEmail': contactEmail,
    };
    if (profileError case final error?) throw error;
  }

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
  String? storeId = 'branch',
  List<Branch> branches = const [],
}) async {
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      currentUserIdProvider.overrideWithValue('actor'),
      branchesProvider.overrideWith(() => _Branches(branches)),
      settingsProvider.overrideWith(() => _Settings(storeId)),
      storeAccessProvider.overrideWith(
        () => _AccessNotifier(role, permissions),
      ),
      teamListProvider.overrideWith(() => team),
    ],
  );
  addTearDown(container.dispose);
  await container.read(storeAccessProvider.future);
  await container.read(branchesProvider.future);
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
  String? storeId = 'branch',
  List<Branch> branches = const [],
}) async {
  final team = _TeamNotifier(members);
  await _pumpNotifier(
    tester,
    role: role,
    team: team,
    textScale: textScale,
    storeId: storeId,
    branches: branches,
  );
  return team;
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  expect(finder, findsOneWidget);
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _submitWithActorPin(WidgetTester tester) async {
  await _tapVisible(tester, find.byKey(_submit));
  expect(find.text('Konfirmasi dengan PIN Anda'), findsOneWidget);
  tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted('246810');
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String field, String value) async {
  final finder = find.byKey(Key('team-form-$field'));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.enterText(finder, value);
  await tester.pumpAndSettle();
}

Finder _profileInput(String field) => find.descendant(
  of: find.byKey(Key('team-form-$field')),
  matching: find.byType(TextField),
);

Future<void> _selectOrigin(WidgetTester tester, String outlet) async {
  await _tapVisible(
    tester,
    find.descendant(
      of: find.byKey(const Key('team-form-origin')),
      matching: find.byKey(const ValueKey('anchored-select-trigger')),
    ),
  );
  await _tapVisible(tester, find.widgetWithText(MenuItemButton, outlet));
}

void main() {
  testWidgets('tambah karyawan menormalkan detail sebelum disimpan', (
    tester,
  ) async {
    final team = await _pumpScreen(
      tester,
      role: 'owner',
      members: [],
      branches: [
        Branch.fromJson({'id': 'branch', 'name': 'Outlet Utama'}),
      ],
    );
    await _tapVisible(tester, find.byKey(const Key('team-add')));
    expect(find.text('Contoh: Pekerja Lepas'), findsOneWidget);
    expect(find.text('Kosongkan untuk nomor otomatis'), findsOneWidget);
    expect(
      find.text('Hanya untuk kontak, tidak dipakai untuk masuk'),
      findsOneWidget,
    );
    await _enter(tester, 'name', 'Budi');
    await _enter(tester, 'position', '  Pekerja Lepas  ');
    await _enter(tester, 'phone', '  +62 812-3456-789  ');
    await _enter(tester, 'employee-number', ' ab12 ');
    await _enter(tester, 'contact-email', '  BUDI@Example.COM  ');
    expect(
      tester.widget<TextField>(_profileInput('phone')).keyboardType,
      TextInputType.phone,
    );
    expect(
      tester.widget<TextField>(_profileInput('contact-email')).keyboardType,
      TextInputType.emailAddress,
    );
    await _selectOrigin(tester, 'Outlet Utama');
    await _submitWithActorPin(tester);
    expect(team.createdEmployee, {
      'storeId': 'branch',
      'name': 'Budi',
      'role': 'cashier',
      'initialPin': null,
      'actorPin': '246810',
      'branchIds': ['branch'],
      'position': 'Pekerja Lepas',
      'phone': '+628123456789',
      'employeeNumber': 'AB12',
      'contactEmail': 'budi@example.com',
    });
    expect(find.text('Karyawan ditambahkan'), findsOneWidget);
  });

  testWidgets('form tambah mengirim NULL saat semua detail kosong', (
    tester,
  ) async {
    final team = await _pumpScreen(
      tester,
      role: 'owner',
      members: [],
      branches: [
        Branch.fromJson({'id': 'branch', 'name': 'Outlet Utama'}),
      ],
    );
    await _tapVisible(tester, find.byKey(const Key('team-add')));
    await _enter(tester, 'name', 'Budi');
    await _enter(tester, 'employee-number', '  ');
    await _selectOrigin(tester, 'Outlet Utama');
    await _submitWithActorPin(tester);
    expect(team.createdEmployee, {
      'storeId': 'branch',
      'name': 'Budi',
      'role': 'cashier',
      'initialPin': null,
      'actorPin': '246810',
      'branchIds': ['branch'],
      'position': null,
      'phone': null,
      'employeeNumber': null,
      'contactEmail': null,
    });
  });

  testWidgets('buat akun lama tetap memakai PIN tanpa mengubah detail', (
    tester,
  ) async {
    final team = await _pumpScreen(
      tester,
      role: 'owner',
      members: [_profileMember(role: null, userId: null, internal: false)],
    );
    await _tapVisible(tester, find.byTooltip('Aksi Ayu'));
    await _tapVisible(tester, find.text('Buat akun'));
    for (final field in [
      'name',
      'role',
      'position',
      'phone',
      'employee-number',
      'contact-email',
    ]) {
      expect(find.byKey(Key('team-form-$field')), findsNothing);
    }
    expect(find.text('PIN awal: 123456'), findsOneWidget);
    await _submitWithActorPin(tester);
    expect(team.linkedAccount, {
      'employeeId': 'employee',
      'initialPin': null,
      'actorPin': '246810',
    });
    expect(find.text('Akun karyawan dibuat'), findsOneWidget);
  });

  testWidgets('detail lintas cabang tetap tampil tanpa aksi Ubah data', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      role: 'owner',
      members: [_profileMember(homeStoreId: 'other-branch')],
      storeId: 'branch',
    );
    expect(find.text('NIP AB12'), findsOneWidget);
    expect(find.text('Pekerja Lepas'), findsOneWidget);
    await _tapVisible(tester, find.byTooltip('Aksi Ayu'));
    expect(find.text('Ubah data'), findsNothing);
  });

  testWidgets('detail cabang aktif tetap bisa diubah', (tester) async {
    await _pumpScreen(
      tester,
      role: 'owner',
      members: [_profileMember(homeStoreId: 'branch')],
      storeId: 'branch',
    );
    await _tapVisible(tester, find.byTooltip('Aksi Ayu'));
    expect(find.text('Ubah data'), findsOneWidget);
  });

  for (final (field, input, message) in [
    ('position', 'A' * 61, 'Posisi maksimal 60 karakter.'),
    (
      'phone',
      '08123',
      'No ponsel harus diawali 08, 62, atau +62 dan berisi 10–15 digit.',
    ),
    (
      'phone',
      '07123456789',
      'No ponsel harus diawali 08, 62, atau +62 dan berisi 10–15 digit.',
    ),
    (
      'phone',
      '+6281234567890123',
      'No ponsel harus diawali 08, 62, atau +62 dan berisi 10–15 digit.',
    ),
    ('employee-number', 'AB_C', 'NIP harus berisi 4–20 huruf A–Z atau angka.'),
    ('employee-number', 'A12', 'NIP harus berisi 4–20 huruf A–Z atau angka.'),
    (
      'employee-number',
      'A12345678901234567890',
      'NIP harus berisi 4–20 huruf A–Z atau angka.',
    ),
    ('employee-number', 'ß123', 'NIP harus berisi 4–20 huruf A–Z atau angka.'),
    ('contact-email', 'ayu@@example.com', 'Masukkan alamat email yang valid.'),
    ('contact-email', 'ayu@example', 'Masukkan alamat email yang valid.'),
    (
      'contact-email',
      'ayu nama@example.com',
      'Masukkan alamat email yang valid.',
    ),
    (
      'contact-email',
      '${'x' * 244}@example.com',
      'Email maksimal 254 karakter.',
    ),
  ]) {
    testWidgets('detail $field menolak $input sebelum simpan', (tester) async {
      await _pumpScreen(tester, role: 'owner', members: [_profileMember()]);
      await _tapVisible(tester, find.byTooltip('Aksi Ayu'));
      await _tapVisible(tester, find.text('Ubah data'));
      await _enter(tester, field, input);
      await _tapVisible(tester, find.byKey(_submit));
      expect(find.text(message), findsOneWidget);
    });
  }

  testWidgets(
    'ubah data mengisi detail lama dan mengirim NULL untuk NIP kosong',
    (tester) async {
      final team = await _pumpScreen(
        tester,
        role: 'owner',
        members: [_profileMember()],
      );
      expect(find.text('NIP AB12'), findsOneWidget);
      expect(find.text('Pekerja Lepas'), findsOneWidget);
      expect(find.text('ayu@example.com'), findsNothing);
      expect(find.text('08123456789'), findsNothing);
      await _tapVisible(tester, find.byTooltip('Aksi Ayu'));
      await _tapVisible(tester, find.text('Ubah data'));
      expect(find.text('Ubah data Ayu'), findsOneWidget);
      for (final (field, value) in [
        ('position', 'Pekerja Lepas'),
        ('phone', '08123456789'),
        ('employee-number', 'AB12'),
        ('contact-email', 'ayu@example.com'),
      ]) {
        expect(
          tester.widget<TextField>(_profileInput(field)).controller!.text,
          value,
        );
      }
      for (final field in ['name', 'role', 'initial-pin', 'actor-pin']) {
        expect(find.byKey(Key('team-form-$field')), findsNothing);
      }
      await _enter(tester, 'employee-number', ' ');
      await _enter(tester, 'contact-email', '');
      await _tapVisible(tester, find.byKey(_submit));
      expect(team.profileUpdate, {
        'employeeId': 'employee',
        'position': 'Pekerja Lepas',
        'phone': '08123456789',
        'employeeNumber': null,
        'contactEmail': null,
      });
      expect(find.text('Data karyawan disimpan'), findsOneWidget);
    },
  );

  for (final (actor, role, userId, internal, employeeId, expected) in [
    ('owner', 'owner', 'another-user', true, 'employee', false),
    ('owner', 'manager', 'another-user', true, 'employee', true),
    ('owner', null, null, false, 'employee', true),
    ('owner', 'staff', 'email-user', false, 'employee', false),
    ('owner', 'staff', 'email-user', false, null, false),
    ('manager', 'manager', 'another-user', true, 'employee', false),
    ('manager', null, null, false, 'employee', false),
    ('manager', 'cashier', 'another-user', true, 'employee', true),
    ('manager', 'warehouse', 'another-user', true, 'employee', true),
    ('manager', 'staff', 'another-user', true, 'employee', true),
    ('manager', 'staff', 'actor', true, 'employee', false),
  ]) {
    testWidgets(
      '$actor ${expected ? 'bisa' : 'tidak bisa'} ubah data $role/$userId/$employeeId',
      (tester) async {
        await _pumpScreen(
          tester,
          role: actor,
          members: [
            _profileMember(
              role: role,
              userId: userId,
              internal: internal,
              employeeId: employeeId,
            ),
          ],
        );
        if (role == 'owner') {
          expect(find.text('NIP AB12'), findsNothing);
          expect(find.text('Pekerja Lepas'), findsNothing);
        }
        final menu = find.byTooltip('Aksi Ayu');
        if (menu.evaluate().isNotEmpty) await _tapVisible(tester, menu);
        expect(
          find.text('Ubah data'),
          expected ? findsOneWidget : findsNothing,
        );
      },
    );
  }

  for (final (error, message) in [
    (
      const PostgrestException(code: '23514', message: _duplicateNip),
      _duplicateNip,
    ),
    (
      const PostgrestException(code: '42501', message: 'Akses ditolak'),
      'Anda tidak berhak melakukan tindakan ini.',
    ),
    (
      const PostgrestException(
        code: '23514',
        message: 'Email kontak tidak valid.',
      ),
      'Email kontak tidak valid.',
    ),
  ]) {
    testWidgets('ubah data menampilkan "$message" dan tetap terbuka', (
      tester,
    ) async {
      final team = await _pumpScreen(
        tester,
        role: 'owner',
        members: [_profileMember()],
      );
      team.profileError = error;
      await _tapVisible(tester, find.byTooltip('Aksi Ayu'));
      await _tapVisible(tester, find.text('Ubah data'));
      await _tapVisible(tester, find.byKey(_submit));
      expect(find.text(message), findsOneWidget);
      expect(find.text('Ubah data Ayu'), findsOneWidget);
      expect(find.text('AB12'), findsOneWidget);
    });
  }

  testWidgets('tambah menampilkan pesan NIP ganda dari Edge', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TeamMemberForm(
            title: 'Tambah Karyawan',
            submitLabel: 'Buat',
            branches: const {'branch': 'Outlet Utama'},
            initialStoreId: 'branch',
            actorRole: 'owner',
            onSubmit: (_) async => throw const FunctionException(
              status: 400,
              details: {'error': _duplicateNip},
            ),
          ),
        ),
      ),
    );
    await _enter(tester, 'name', 'Budi');
    await _submitWithActorPin(tester);
    expect(find.text(_duplicateNip), findsOneWidget);
  });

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
    await _tapVisible(tester, submit);
    expect(find.text('Konfirmasi dengan PIN Anda'), findsOneWidget);
    expect(
      find.text(
        'Untuk keamanan, masukkan PIN Anda sebelum membuat akun karyawan.',
      ),
      findsOneWidget,
    );
    tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted('246810');
    await tester.pumpAndSettle();
    expect(values.single.initialPin, isNull);
    expect(values.single.actorPin, '246810');
  });

  testWidgets('batal konfirmasi PIN mempertahankan isian tambah karyawan', (
    tester,
  ) async {
    final values = <TeamMemberFormValues>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TeamMemberForm(
            title: 'Tambah Karyawan',
            submitLabel: 'Simpan',
            branches: const {'outlet': 'Cabang Satu'},
            actorRole: 'owner',
            onSubmit: (value) async => values.add(value),
          ),
        ),
      ),
    );
    await _enter(tester, 'name', 'Budi');
    await _enter(tester, 'position', 'Pekerja Lepas');
    await _selectOrigin(tester, 'Cabang Satu');
    await _tapVisible(tester, find.byKey(_submit));
    expect(find.text('Konfirmasi dengan PIN Anda'), findsOneWidget);
    expect(
      find.text('Untuk keamanan, masukkan PIN Anda sebelum menambah karyawan.'),
      findsOneWidget,
    );
    await _tapVisible(tester, find.widgetWithText(TextButton, 'Batal'));
    expect(find.text('Budi'), findsOneWidget);
    expect(find.text('Pekerja Lepas'), findsWidgets);
    expect(find.text('Cabang Satu'), findsOneWidget);
    expect(values, isEmpty);
    expect(find.text('Isi PIN Anda'), findsNothing);
    await _submitWithActorPin(tester);
    expect(values.single.name, 'Budi');
    expect(values.single.position, 'Pekerja Lepas');
    expect(values.single.storeId, 'outlet');
    expect(values.single.branchIds, ['outlet']);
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
      await _tapVisible(tester, find.byKey(const Key('team-form-initial-pin')));
      tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted('123456');
      await tester.pumpAndSettle();
      await _submitWithActorPin(tester);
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
    final fab = find.byKey(const Key('team-add'));

    await _pumpNotifier(
      tester,
      role: 'manager',
      team: _TeamNotifier(members),
      permissions: const {Perm.staffManage},
    );
    expect(fab, findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);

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

    await _tapVisible(tester, find.byKey(const Key('team-form-role')));

    expect(find.text('Manajer'), findsNothing);
    expect(find.text('Kasir'), findsWidgets);
    expect(find.text('Gudang'), findsOneWidget);
    expect(find.text('Staf'), findsNothing);
    expect(find.text('Staf (tidak dipakai lagi)'), findsNothing);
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
        _member(
          name: 'A Aktif',
          role: 'cashier',
          active: true,
          status: 'active',
        ),
        _member(
          name: 'B Nonaktif',
          role: 'cashier',
          active: false,
          status: 'inactive',
        ),
        _member(
          name: 'C PIN',
          role: 'cashier',
          active: true,
          status: 'must_change_pin',
        ),
        _member(
          name: 'D Terkunci',
          role: 'cashier',
          active: true,
          status: 'locked',
        ),
      ],
    );

    expect(find.text('A Aktif'), findsOneWidget);
    expect(find.text('D Terkunci'), findsOneWidget);

    await _tapVisible(tester, find.byKey(const Key('team-filter-locked')));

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
            branches: {'branch': 'Outlet Utama'},
            initialStoreId: 'branch',
            actorRole: 'owner',
          ),
        ),
      ),
    );

    await _tapVisible(tester, find.byKey(const Key('team-form-submit')));
    expect(find.text('Nama karyawan wajib diisi'), findsOneWidget);

    await _enter(tester, 'name', 'Karyawan Baru');
    await _tapVisible(tester, find.byKey(const Key('team-form-initial-pin')));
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
            branches: const {'branch': 'Outlet Utama'},
            initialStoreId: 'branch',
            actorRole: 'owner',
            onSubmit: (values) async {
              submitted.add(values.employeeId);
              throw StateError('detail internal');
            },
          ),
        ),
      ),
    );
    await _enter(tester, 'name', 'Budi');
    await _tapVisible(tester, find.byKey(const Key('team-form-initial-pin')));
    tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted('123456');
    await tester.pumpAndSettle();
    await _submitWithActorPin(tester);
    expect(
      find.textContaining('Karyawan belum dapat disimpan'),
      findsOneWidget,
    );
    expect(find.textContaining('detail internal'), findsNothing);
    expect(find.text('Budi'), findsOneWidget);
    await _submitWithActorPin(tester);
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

  testWidgets(
    'Kasir dapat memilih beberapa cabang di form Tambah dan Ubah Akses',
    (tester) async {
      final branches = [
        Branch.fromJson({'id': 'branch-a', 'name': 'Cabang A'}),
        Branch.fromJson({'id': 'branch-b', 'name': 'Cabang B'}),
      ];
      final member = _profileMember(role: 'cashier', homeStoreId: 'branch-a');
      final team = await _pumpScreen(
        tester,
        role: 'owner',
        members: [member],
        storeId: 'branch-b',
        branches: branches,
      );

      // Tambah karyawan: pilih outlet asal dan satu outlet tambahan.
      await _tapVisible(tester, find.byKey(const Key('team-add')));
      expect(
        find.text('Satu PIN berlaku di semua outlet yang dipilih.'),
        findsOneWidget,
      );
      await _enter(tester, 'name', 'Kasir Multi');
      await _selectOrigin(tester, 'Cabang B');
      final extra = find.byKey(const Key('team-form-branch-branch-a'));
      await _tapVisible(tester, extra);
      await _tapVisible(tester, find.byKey(const Key('team-form-role')));
      await _tapVisible(tester, find.text('Kasir').last);
      // Pilihan cabang sebelumnya tidak dihapus saat peran berubah ke Kasir.
      expect(tester.widget<FilterChip>(extra).selected, isTrue);
      expect(find.byKey(const Key('team-form-branch-branch-b')), findsNothing);
      await _submitWithActorPin(tester);
      expect(team.createdEmployee?['role'], 'cashier');
      expect(team.createdEmployee?['branchIds'], ['branch-b', 'branch-a']);

      // Ubah peran & cabang dari cabang B tetap memakai homeStoreId (branch-a).
      await _tapVisible(tester, find.byTooltip('Aksi Ayu'));
      await _tapVisible(tester, find.text('Ubah peran & cabang'));
      expect(
        find.text('Satu PIN berlaku di semua cabang yang dipilih.'),
        findsOneWidget,
      );
      await _tapVisible(
        tester,
        find.byKey(const Key('access-branch-branch-a')),
      );
      await _tapVisible(
        tester,
        find.byKey(const Key('access-branch-branch-b')),
      );
      await _tapVisible(tester, find.byKey(const Key('access-submit')));
      expect(team.accessUpdate?['storeId'], 'branch-a');
      expect(team.accessUpdate?['role'], 'cashier');
      expect(
        team.accessUpdate?['branchIds'],
        containsAll(['branch-a', 'branch-b']),
      );
    },
  );

  testWidgets('form menampilkan galat jelas bila langkah cabang kedua gagal', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TeamMemberForm(
            title: 'Tambah Karyawan',
            submitLabel: 'Buat',
            branches: const {'a': 'Cabang A', 'b': 'Cabang B'},
            initialStoreId: 'a',
            actorRole: 'owner',
            onSubmit: (_) async => throw const EmployeeBranchAccessException(
              'Karyawan dibuat di cabang ini, tetapi Anda tidak berizin mengatur cabang tambahan.',
            ),
          ),
        ),
      ),
    );
    await _enter(tester, 'name', 'Budi');
    await _submitWithActorPin(tester);
    expect(
      find.text(
        'Karyawan dibuat di cabang ini, tetapi Anda tidak berizin mengatur cabang tambahan.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'simpan ulang setelah EmployeeBranchAccessException memakai employeeId yang sama',
    (tester) async {
      final submittedIds = <String>[];
      var attempts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TeamMemberForm(
              title: 'Tambah Karyawan',
              submitLabel: 'Buat',
              branches: const {'a': 'Cabang A', 'b': 'Cabang B'},
              actorRole: 'owner',
              onSubmit: (values) async {
                attempts++;
                submittedIds.add(values.employeeId);
                if (attempts == 1) {
                  throw const EmployeeBranchAccessException(
                    'Karyawan dibuat di cabang ini, tetapi akses cabang lain gagal disimpan. Simpan lagi untuk mengulang.',
                  );
                }
              },
            ),
          ),
        ),
      );
      await _enter(tester, 'name', 'Sari');
      await _tapVisible(tester, find.byKey(const Key('team-form-role')));
      await _tapVisible(tester, find.text('Kasir').last);
      await _selectOrigin(tester, 'Cabang A');
      await _tapVisible(tester, find.byKey(const Key('team-form-branch-b')));
      await _submitWithActorPin(tester);
      expect(
        find.text(
          'Karyawan dibuat di cabang ini, tetapi akses cabang lain gagal disimpan. Simpan lagi untuk mengulang.',
        ),
        findsOneWidget,
      );
      expect(submittedIds, hasLength(1));

      await _submitWithActorPin(tester);
      expect(submittedIds, hasLength(2));
      expect(submittedIds[1], submittedIds[0]);
      expect(find.byType(TeamMemberForm), findsNothing);
    },
  );
}
