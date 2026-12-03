import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/screens/team_screen.dart';
import 'package:etoong/features/employees/services/employee_service.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';

class _FakeService extends Fake implements EmployeeService {
  @override
  Future<List<TeamMember>> listTeam(String storeId) async => [
    const TeamMember(
      employeeId: 'emp-1',
      userId: 'u-1',
      name: 'Ratna Dewi Puspitasari Kusumawardani',
      role: 'cashier',
      branchNames: ['Cabang Utama Bandung Selatan', 'Cabang Cimahi Utara'],
      branchIds: ['branch-a', 'branch-b'],
      isActive: true,
      status: 'active',
      isInternal: true,
      hasAccount: true,
      employeeNumber: 'KSR-2026-0098',
      position: 'Kasir Kepala Laci Pagi',
      homeStoreId: 'branch-a',
    ),
  ];
}

class _Branches extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => [
    Branch.fromJson({
      'id': 'branch-a',
      'name': 'Cabang Utama Bandung Selatan',
      'is_active': true,
      'can_manage': true,
    }),
    Branch.fromJson({
      'id': 'branch-b',
      'name': 'Cabang Cimahi Utara',
      'is_active': true,
      'can_manage': true,
    }),
  ];
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(storeId: 'branch-a', isLoaded: true);
}

class _Access extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: StoreRole.owner,
    permissions: {Perm.staffManage},
  );
}

class _Workspace extends WorkspaceNotifier {
  _Workspace() : super(OwnerWorkspace.pusat);
}

void _expectTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: 'width $finder');
  expect(size.height, greaterThanOrEqualTo(48), reason: 'height $finder');
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const viewports = [
    Size(360, 800),
    Size(1024, 720),
    Size(1280, 800),
  ];

  for (final size in viewports) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets(
        'F3-4 Karyawan pusat ${size.width.toInt()}x${size.height.toInt()} skala $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final container = ProviderContainer(
            retry: (_, _) => null,
            overrides: [
              currentUserIdProvider.overrideWithValue('owner-user'),
              deviceTokenProvider.overrideWith((_) => null),
              workspaceProvider.overrideWith(_Workspace.new),
              isOfflineProvider.overrideWithValue(false),
              storeAccessProvider.overrideWith(_Access.new),
              branchesProvider.overrideWith(_Branches.new),
              settingsProvider.overrideWith(_Settings.new),
              employeeServiceProvider.overrideWithValue(_FakeService()),
            ],
          );
          addTearDown(container.dispose);

          await container.read(branchesProvider.future);
          await container.read(storeAccessProvider.future);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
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
          expect(find.byType(FloatingActionButton), findsNothing);
          _expectTarget(tester, find.byKey(const Key('team-outlet-filter')));
          _expectTarget(tester, find.byKey(const Key('team-search-input')));
          _expectTarget(tester, find.byKey(const Key('team-add')));
          _expectTarget(
            tester,
            find.byTooltip('Aksi Ratna Dewi Puspitasari Kusumawardani'),
          );

          // Cari nama (client-side) menyaring daftar lalu dapat dihapus.
          await tester.enterText(find.byKey(const Key('team-search-input')), 'TidakAda');
          await tester.pumpAndSettle();
          expect(find.textContaining('Tidak ada karyawan bernama'), findsOneWidget);
          await tester.tap(find.byTooltip('Hapus pencarian'));
          await tester.pumpAndSettle();
          expect(find.text('Ratna Dewi Puspitasari Kusumawardani'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
