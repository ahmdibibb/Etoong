import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/providers/team_providers.dart';
import 'package:etoong/features/employees/screens/team_screen.dart';
import 'package:etoong/features/employees/services/employee_service.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/widgets/anchored_select.dart';

Branch _branch(
  String id,
  String name, {
  bool isActive = true,
  bool canManage = true,
}) {
  return Branch(
    id: id,
    organizationId: 'org-1',
    organizationName: 'Usaha Nusantara',
    name: name,
    address: 'Jl. Merdeka',
    phone: '08123456',
    businessType: 'retail_store',
    inventoryEnabled: true,
    isActive: isActive,
    role: 'owner',
    isCurrent: id == 'branch-a',
    canManage: canManage,
  );
}

TeamMember _member({
  required String? employeeId,
  required String? userId,
  required String name,
  required String role,
  required List<String> branchIds,
  required List<String> branchNames,
  String? homeStoreId,
  String? employeeNumber,
  bool isActive = true,
  String status = 'active',
  bool hasAccount = true,
}) {
  return TeamMember(
    employeeId: employeeId,
    userId: userId,
    name: name,
    role: role,
    branchNames: branchNames,
    branchIds: branchIds,
    isActive: isActive,
    status: status,
    isInternal: true,
    hasAccount: hasAccount,
    employeeNumber: employeeNumber,
    homeStoreId: homeStoreId,
  );
}

class _FakeEmployeeService extends Fake implements EmployeeService {
  _FakeEmployeeService(this.byStore);

  final Map<String, List<TeamMember>> byStore;
  final List<String> listedStores = [];
  String? lastDeactivateStore;
  String? lastDeactivateEmployee;
  String? lastLinkStore;
  String? lastCreateStore;
  List<String>? lastCreateBranches;

  @override
  Future<List<TeamMember>> listTeam(String storeId) async {
    listedStores.add(storeId);
    return byStore[storeId] ?? const [];
  }

  @override
  Future<void> deactivate({
    required String storeId,
    required String employeeId,
  }) async {
    lastDeactivateStore = storeId;
    lastDeactivateEmployee = employeeId;
  }

  @override
  Future<void> linkEmployee({
    required String storeId,
    required String employeeId,
    required String? initialPin,
    required String actorPin,
  }) async {
    lastLinkStore = storeId;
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
    lastCreateStore = storeId;
    lastCreateBranches = branchIds;
  }
}

class _Branches extends BranchesNotifier {
  _Branches(this.list);

  final List<Branch> list;

  @override
  Future<List<Branch>> build() async => list;
}

class _Settings extends SettingsNotifier {
  _Settings(this.storeId);

  final String? storeId;

  @override
  SettingsState build() =>
      SettingsState.initial().copyWith(storeId: storeId, isLoaded: true);
}

class _Access extends StoreAccessNotifier {
  _Access(this.role);

  final String role;

  @override
  Future<StoreAccess> build() async => StoreAccess(
    role: role,
    permissions: const {Perm.staffManage, Perm.attendanceManage},
  );
}

class _Workspace extends WorkspaceNotifier {
  _Workspace(super.initial);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final role in [StoreRole.owner, StoreRole.manager]) {
    testWidgets('UI-5 outlet asal dan pengiriman karyawan oleh $role', (
      tester,
    ) async {
      final service = _FakeEmployeeService({});
      final isOwner = role == StoreRole.owner;
      final container = ProviderContainer.test(
        overrides: [
          currentUserIdProvider.overrideWithValue('actor'),
          deviceTokenProvider.overrideWith((_) => null),
          isOfflineProvider.overrideWithValue(false),
          storeAccessProvider.overrideWith(() => _Access(role)),
          settingsProvider.overrideWith(() => _Settings('branch-a')),
          branchesProvider.overrideWith(
            () => _Branches([
              _branch('branch-a', 'Cabang Utama'),
              _branch('branch-b', 'Cabang Barat'),
              _branch('branch-c', 'Cabang Selatan'),
            ]),
          ),
          employeeServiceProvider.overrideWithValue(service),
        ],
      );
      await container.read(branchesProvider.future);
      await container.read(storeAccessProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const TeamScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('team-add')));
      await tester.pumpAndSettle();
      final submit = find.byKey(const Key('team-form-submit'));
      final name = find.byKey(const Key('team-form-name'));
      await tester.enterText(name, 'Kasir Baru');
      await tester.pumpAndSettle();
      final origin = find.byKey(const Key('team-form-origin'));
      if (isOwner) {
        expect(tester.widget<FilledButton>(submit).onPressed, isNull);
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(find.byType(PinPad), findsNothing);
        expect(service.lastCreateStore, isNull);
        expect(tester.widget<AnchoredSelect<String>>(origin).value, isNull);
        expect(find.text('Pilih outlet'), findsOneWidget);
        // Pick an additional outlet first. It cannot become the origin by order.
        final additional = find.byKey(const Key('team-form-branch-branch-c'));
        await tester.ensureVisible(additional);
        await tester.tap(additional);
        await tester.pumpAndSettle();
        final trigger = find.descendant(
          of: origin,
          matching: find.byKey(const ValueKey('anchored-select-trigger')),
        );
        await tester.ensureVisible(trigger);
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(MenuItemButton, 'Cabang Barat'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('team-form-branch-branch-b')),
          findsNothing,
        );
        expect(tester.widget<FilterChip>(additional).selected, isTrue);
      } else {
        expect(find.text('Juga bertugas di'), findsNothing);
        final field = tester.widget<AnchoredSelect<String>>(origin);
        expect(field.value, 'branch-a');
        expect(field.enabled, isFalse);
      }
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Konfirmasi dengan PIN Anda'), findsOneWidget);
      tester.widget<PinPad>(find.byType(PinPad)).onPinSubmitted('246810');
      await tester.pumpAndSettle();
      expect(service.lastCreateStore, isOwner ? 'branch-b' : 'branch-a');
      expect(
        service.lastCreateBranches,
        isOwner ? ['branch-b', 'branch-c'] : ['branch-a'],
      );
    });
  }

  test(
    'F3-4 Pusat memuat semua cabang aktif yang dikelola secara unik per employee_id dan membuang pemilik',
    () async {
      final ownerRow = _member(
        employeeId: 'emp-owner',
        userId: 'owner-user',
        name: 'Pak Pemilik',
        role: StoreRole.owner,
        branchIds: const ['branch-a', 'branch-b'],
        branchNames: const ['Cabang Utama', 'Cabang Barat'],
        homeStoreId: 'branch-a',
      );
      final sharedCashierA = _member(
        employeeId: 'emp-shared',
        userId: 'user-shared',
        name: 'Rina Multi',
        role: StoreRole.cashier,
        branchIds: const ['branch-a'],
        branchNames: const ['Cabang Utama'],
        homeStoreId: 'branch-a',
        employeeNumber: 'KSR01',
      );
      final sharedCashierB = _member(
        employeeId: 'emp-shared',
        userId: 'user-shared',
        name: 'Rina Multi',
        role: StoreRole.cashier,
        branchIds: const ['branch-b'],
        branchNames: const ['Cabang Barat'],
        homeStoreId: 'branch-a',
        employeeNumber: 'KSR01',
      );
      final warehouseB = _member(
        employeeId: 'emp-wh',
        userId: null,
        name: 'Dodi Gudang',
        role: StoreRole.warehouse,
        branchIds: const ['branch-b'],
        branchNames: const ['Cabang Barat'],
        homeStoreId: 'branch-b',
        hasAccount: false,
      );

      final service = _FakeEmployeeService({
        'branch-a': [ownerRow, sharedCashierA],
        'branch-b': [ownerRow, sharedCashierB, warehouseB],
        'branch-inactive': [
          _member(
            employeeId: 'emp-dead',
            userId: null,
            name: 'Nonaktif Cabang',
            role: StoreRole.cashier,
            branchIds: const ['branch-inactive'],
            branchNames: const ['Cabang Tutup'],
          ),
        ],
      });

      final container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          currentUserIdProvider.overrideWithValue('owner-user'),
          deviceTokenProvider.overrideWith((_) => null),
          workspaceProvider.overrideWith(
            () => _Workspace(OwnerWorkspace.pusat),
          ),
          storeAccessProvider.overrideWith(() => _Access(StoreRole.owner)),
          settingsProvider.overrideWith(() => _Settings('branch-a')),
          branchesProvider.overrideWith(
            () => _Branches([
              _branch('branch-a', 'Cabang Utama'),
              _branch('branch-b', 'Cabang Barat'),
              _branch('branch-inactive', 'Cabang Nonaktif', isActive: false),
            ]),
          ),
          employeeServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);

      await container.read(branchesProvider.future);
      await container.read(storeAccessProvider.future);
      final result = await container.read(teamListProvider.future);

      expect(service.listedStores, equals(['branch-a', 'branch-b']));
      expect(result.map((m) => m.employeeId).toList(), [
        'emp-wh',
        'emp-shared',
      ]);
      final shared = result.firstWhere((m) => m.employeeId == 'emp-shared');
      expect(shared.branchIds, containsAll(['branch-a', 'branch-b']));
      expect(shared.branchNames, containsAll(['Cabang Utama', 'Cabang Barat']));
      expect(result.any((m) => m.role == StoreRole.owner), isFalse);

      // Mutasi nonaktifkan memakai homeStoreId karyawan (branch-b), bukan hanya active store (branch-a).
      await container
          .read(teamListProvider.notifier)
          .setActive(employeeId: 'emp-wh', active: false);
      expect(service.lastDeactivateStore, 'branch-b');
      expect(service.lastDeactivateEmployee, 'emp-wh');

      await container
          .read(teamListProvider.notifier)
          .linkEmployee(
            employeeId: 'emp-wh',
            initialPin: '135790',
            actorPin: '246810',
          );
      expect(service.lastLinkStore, 'branch-b');
    },
  );

  testWidgets(
    'F3-4 Pusat menampilkan filter Semua outlet / per outlet, menyembunyikan Pemilik, dan merapikan kartu',
    (tester) async {
      final service = _FakeEmployeeService({
        'branch-a': [
          _member(
            employeeId: 'emp-owner',
            userId: 'owner-user',
            name: 'Bos Pemilik',
            role: StoreRole.owner,
            branchIds: const ['branch-a', 'branch-b'],
            branchNames: const ['Cabang Utama', 'Cabang Barat'],
            homeStoreId: 'branch-a',
          ),
          _member(
            employeeId: 'emp-a',
            userId: 'u-a',
            name: 'Sari Kasir',
            role: StoreRole.cashier,
            branchIds: const ['branch-a', 'branch-c'],
            branchNames: const ['Cabang Utama', 'Cabang Selatan'],
            homeStoreId: 'branch-a',
            employeeNumber: 'NIP-01',
          ),
        ],
        'branch-b': [
          _member(
            employeeId: 'emp-b',
            userId: 'u-b',
            name: 'Bambang Manajer',
            role: StoreRole.manager,
            branchIds: const ['branch-b'],
            branchNames: const ['Cabang Barat'],
            homeStoreId: 'branch-b',
            employeeNumber: 'NIP-02',
            isActive: false,
            status: 'inactive',
          ),
        ],
      });

      final container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          currentUserIdProvider.overrideWithValue('owner-user'),
          deviceTokenProvider.overrideWith((_) => null),
          workspaceProvider.overrideWith(
            () => _Workspace(OwnerWorkspace.pusat),
          ),
          isOfflineProvider.overrideWithValue(false),
          storeAccessProvider.overrideWith(() => _Access(StoreRole.owner)),
          settingsProvider.overrideWith(() => _Settings('branch-a')),
          branchesProvider.overrideWith(
            () => _Branches([
              _branch('branch-a', 'Cabang Utama'),
              _branch('branch-b', 'Cabang Barat'),
              _branch('branch-c', 'Cabang Selatan'),
            ]),
          ),
          employeeServiceProvider.overrideWithValue(service),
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
            home: const TeamScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pemilik tidak tampil; peran menjadi chip terpisah dari nama outlet.
      expect(find.text('Bos Pemilik'), findsNothing);
      expect(find.text('Sari Kasir'), findsOneWidget);
      expect(find.text('Bambang Manajer'), findsOneWidget);
      expect(find.text('Kasir'), findsOneWidget);
      expect(find.text('Cabang Utama'), findsOneWidget);
      expect(find.text('Juga di: Cabang Selatan'), findsOneWidget);
      expect(find.text('NIP NIP-01'), findsOneWidget);
      expect(find.text('Manajer'), findsOneWidget);
      expect(find.text('Cabang Barat'), findsOneWidget);

      // Karyawan cabang B di Pusat tetap bisa diubah datanya.
      await tester.tap(find.byTooltip('Aksi Bambang Manajer'));
      await tester.pumpAndSettle();
      expect(find.text('Ubah data'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Pilih filter outlet Cabang Barat.
      final outletFinder = find.byKey(const Key('team-outlet-filter'));
      expect(outletFinder, findsOneWidget);
      await tester.tap(outletFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'Cabang Barat'));
      await tester.pumpAndSettle();

      expect(find.text('Bambang Manajer'), findsOneWidget);
      expect(find.text('Sari Kasir'), findsNothing);

      // Filter penugasan tetap mengelompokkan berdasarkan outlet asal.
      await tester.tap(outletFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cabang Selatan').last);
      await tester.pumpAndSettle();
      expect(find.text('Sari Kasir'), findsOneWidget);
      expect(find.text('Cabang Utama'), findsOneWidget);
      expect(find.text('Bambang Manajer'), findsNothing);
    },
  );

  testWidgets(
    'F3-4 mode Outlet tidak menampilkan filter outlet dan tetap menyembunyikan Pemilik + offline',
    (tester) async {
      final service = _FakeEmployeeService({
        'branch-a': [
          _member(
            employeeId: 'emp-owner',
            userId: 'owner-user',
            name: 'Bos Pemilik',
            role: StoreRole.owner,
            branchIds: const ['branch-a'],
            branchNames: const ['Cabang Utama'],
          ),
          _member(
            employeeId: 'emp-a',
            userId: 'u-a',
            name: 'Sari Kasir',
            role: StoreRole.cashier,
            branchIds: const ['branch-a', 'branch-b'],
            branchNames: const ['Cabang Utama', 'Cabang Barat'],
            homeStoreId: 'branch-b',
          ),
          _member(
            employeeId: 'emp-outside',
            userId: 'u-outside',
            name: 'Kasir outlet lain',
            role: StoreRole.cashier,
            branchIds: const ['branch-b'],
            branchNames: const ['Cabang Barat'],
            homeStoreId: 'branch-b',
          ),
        ],
      });

      final container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          currentUserIdProvider.overrideWithValue('owner-user'),
          deviceTokenProvider.overrideWith((_) => null),
          workspaceProvider.overrideWith(
            () => _Workspace(OwnerWorkspace.outlet),
          ),
          isOfflineProvider.overrideWithValue(true),
          storeAccessProvider.overrideWith(() => _Access(StoreRole.owner)),
          settingsProvider.overrideWith(() => _Settings('branch-a')),
          branchesProvider.overrideWith(
            () => _Branches([
              _branch('branch-a', 'Cabang Utama'),
              _branch('branch-b', 'Cabang Barat'),
            ]),
          ),
          employeeServiceProvider.overrideWithValue(service),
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
            home: const TeamScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('team-outlet-filter')), findsNothing);
      expect(find.text('Bos Pemilik'), findsNothing);
      expect(find.text('Sari Kasir'), findsOneWidget);
      expect(find.text('Asal: Cabang Barat'), findsOneWidget);
      expect(find.text('Kasir outlet lain'), findsNothing);
      expect(
        find.text(
          'Sambungkan internet untuk menambah atau mengubah data karyawan.',
        ),
        findsOneWidget,
      );
    },
  );
}
