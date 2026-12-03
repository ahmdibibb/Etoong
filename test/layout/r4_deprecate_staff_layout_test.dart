import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/employees/screens/team_screen.dart';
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

const _viewports = [
  Size(360, 800),
  Size(1024, 720),
  Size(1280, 800),
];

class _Access extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: StoreRole.owner,
    permissions: {Perm.staffManage},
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

class _Team extends TeamListNotifier {
  @override
  Future<List<TeamMember>> build() async => const [
    TeamMember(
      employeeId: 'emp-legacy',
      userId: 'user-legacy',
      name: 'Karyawan Lama dengan Nama Panjang',
      role: StoreRole.staff,
      branchNames: ['Cabang Utama', 'Cabang Barat'],
      branchIds: ['branch-1'],
      isActive: true,
      status: 'active',
      isInternal: true,
      hasAccount: true,
      homeStoreId: 'branch-1',
    ),
  ];
}

class _Members extends StoreMembersNotifier {
  @override
  Future<List<StoreMember>> build() async => [
    StoreMember(
      storeId: 'branch-1',
      userId: 'user-staff',
      role: StoreRole.staff,
      isActive: true,
      createdAt: DateTime.utc(2026, 1, 1),
      fullName: 'Dewi Anggota Lama',
      email: 'dewi.lama@example.com',
    ),
  ];
}

void _expectTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: 'width $finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: 'height $finder');
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final size in _viewports) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'TeamScreen peran Staf lama tanpa overflow ${size.width}x${size.height} x $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            ProviderScope(
              retry: (_, _) => null,
              overrides: [
                storeAccessProvider.overrideWith(_Access.new),
                branchesProvider.overrideWith(_Branches.new),
                settingsProvider.overrideWith(_Settings.new),
                teamListProvider.overrideWith(_Team.new),
                currentUserIdProvider.overrideWithValue('owner-1'),
              ],
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: const TeamScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('Staf (tidak dipakai lagi)'), findsOneWidget);
          expect(find.text('Cabang Utama, Cabang Barat'), findsOneWidget);
          _expectTarget(tester, find.widgetWithText(TextButton, 'Ganti peran'));
        },
      );

      testWidgets(
        'ManageAccessScreen peran Staf lama tanpa overflow ${size.width}x${size.height} x $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            ProviderScope(
              retry: (_, _) => null,
              overrides: [
                storeAccessProvider.overrideWith(_Access.new),
                storeMembersProvider.overrideWith(_Members.new),
                currentUserIdProvider.overrideWithValue('owner-1'),
              ],
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: const ManageAccessScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('Staf (tidak dipakai lagi)'), findsOneWidget);
          _expectTarget(tester, find.widgetWithText(TextButton, 'Ganti peran'));
        },
      );
    }
  }
}
