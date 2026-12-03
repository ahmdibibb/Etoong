import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/employees/screens/team_screen.dart';
import 'package:etoong/features/employees/widgets/team_member_form.dart';
import 'package:etoong/features/rbac/screens/manage_access_screen.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role);

  final String role;

  @override
  Future<StoreAccess> build() async => StoreAccess(
    role: role,
    permissions: Perm.rolePermissions[role]!.toSet(),
  );
}

class _Branches extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [
    Branch(
      id: 'branch-1',
      organizationId: 'org-1',
      organizationName: 'Usaha',
      name: 'Cabang Utama',
      inventoryEnabled: true,
      isActive: true,
      role: StoreRole.owner,
      isCurrent: true,
      canManage: true,
    ),
  ];
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(storeId: 'branch-1');
}

class _TeamSpy extends TeamListNotifier {
  _TeamSpy(this.members);

  final List<TeamMember> members;
  Map<String, Object?>? accessUpdate;

  @override
  Future<List<TeamMember>> build() async => members;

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
}

class _MembersSpy extends StoreMembersNotifier {
  _MembersSpy(this.members);

  final List<StoreMember> members;
  String? updatedRole;
  String? updatedEmail;

  @override
  Future<List<StoreMember>> build() async => members;

  @override
  Future<String?> setRole({required String email, required String role}) async {
    updatedEmail = email;
    updatedRole = role;
    return null;
  }
}

TeamMember _legacyStaff() => const TeamMember(
  employeeId: 'emp-legacy',
  userId: 'user-legacy',
  name: 'Bagus Lama',
  role: 'staff',
  branchNames: ['Cabang Utama'],
  branchIds: ['branch-1'],
  isActive: true,
  status: 'active',
  isInternal: true,
  hasAccount: true,
  homeStoreId: 'branch-1',
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('Form tambah karyawan tidak menawarkan peran Staf (K50)', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(
          body: TeamMemberForm(
            title: 'Tambah Karyawan',
            submitLabel: 'Simpan',
            branches: {'branch-1': 'Cabang Utama'},
            actorRole: 'owner',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('team-form-role')));
    await tester.pumpAndSettle();

    expect(find.text('Manajer'), findsOneWidget);
    expect(find.text('Kasir'), findsWidgets);
    expect(find.text('Gudang'), findsOneWidget);
    expect(find.widgetWithText(DropdownMenuItem<String>, 'Staf'), findsNothing);
    expect(
      find.widgetWithText(
        DropdownMenuItem<String>,
        'Staf (tidak dipakai lagi)',
      ),
      findsNothing,
    );
  });

  testWidgets('Karyawan Staf lama tampil sebagai Staf (tidak dipakai lagi) dengan tombol Ganti peran tanpa opsi Staf (K50)', (
    tester,
  ) async {
    final team = _TeamSpy([_legacyStaff()]);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          storeAccessProvider.overrideWith(
            () => _AccessNotifier(StoreRole.owner),
          ),
          branchesProvider.overrideWith(_Branches.new),
          settingsProvider.overrideWith(_Settings.new),
          teamListProvider.overrideWith(() => team),
          currentUserIdProvider.overrideWithValue('owner-1'),
        ],
        child: MaterialApp(theme: AppTheme.lightTheme, home: const TeamScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Staf (tidak dipakai lagi)'), findsOneWidget);
    expect(find.text('Cabang Utama'), findsOneWidget);
    expect(find.text('Peran Staf tidak dipakai lagi.'), findsOneWidget);
    final changeRoleBtn = find.widgetWithText(TextButton, 'Ganti peran');
    expect(changeRoleBtn, findsOneWidget);

    await tester.tap(changeRoleBtn);
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Peran Staf tidak dipakai lagi.'),
      findsWidgets,
    );
    await tester.tap(find.byKey(const Key('access-role')));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(DropdownMenuItem<String>, 'Staf'), findsNothing);
    expect(
      find.widgetWithText(
        DropdownMenuItem<String>,
        'Staf (tidak dipakai lagi)',
      ),
      findsNothing,
    );
    expect(find.text('Gudang'), findsOneWidget);

    await tester.tap(find.text('Gudang').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(team.accessUpdate, {
      'employeeId': 'emp-legacy',
      'role': 'warehouse',
      'branchIds': ['branch-1'],
      'storeId': 'branch-1',
    });
  });

  testWidgets('Layar Akun Email menandai Staf (tidak dipakai lagi) dan menu peran tidak memuat Staf', (
    tester,
  ) async {
    final membersSpy = _MembersSpy([
      StoreMember(
        storeId: 'branch-1',
        userId: 'user-staff',
        role: StoreRole.staff,
        isActive: true,
        createdAt: DateTime.utc(2026, 1, 1),
        fullName: 'Dewi Staf',
        email: 'dewi@example.com',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          storeAccessProvider.overrideWith(
            () => _AccessNotifier(StoreRole.owner),
          ),
          storeMembersProvider.overrideWith(() => membersSpy),
          currentUserIdProvider.overrideWithValue('owner-1'),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const ManageAccessScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Staf (tidak dipakai lagi)'), findsOneWidget);
    final changeBtn = find.widgetWithText(TextButton, 'Ganti peran');
    expect(changeBtn, findsOneWidget);

    await tester.tap(changeBtn);
    await tester.pumpAndSettle();

    expect(find.text('Manajer'), findsOneWidget);
    expect(find.text('Kasir'), findsOneWidget);
    expect(find.text('Gudang'), findsOneWidget);
    expect(find.text('Staf'), findsNothing);

    await tester.tap(find.text('Kasir').last);
    await tester.pumpAndSettle();
    expect(membersSpy.updatedEmail, 'dewi@example.com');
    expect(membersSpy.updatedRole, 'cashier');
  });
}
