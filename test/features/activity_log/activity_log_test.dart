import 'dart:async';

import 'package:etoong/config/app_navigation.dart';
import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/activity_log/models/activity_log_entry.dart';
import 'package:etoong/features/activity_log/providers/activity_log_provider.dart';
import 'package:etoong/features/activity_log/repositories/activity_log_repository.dart';
import 'package:etoong/features/activity_log/screens/activity_log_screen.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/employees/models/team_member.dart';
import 'package:etoong/features/employees/services/employee_service.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

class _LogCall {
  _LogCall({
    this.storeIds,
    this.actorId,
    this.actions,
    this.excludeActions,
    this.beforeCreatedAt,
    this.beforeId,
    this.limit,
  });

  final List<String>? storeIds;
  final String? actorId;
  final List<String>? actions;
  final List<String>? excludeActions;
  final DateTime? beforeCreatedAt;
  final String? beforeId;
  final int? limit;
}

class _StubActivityLogRepo extends ActivityLogRepository {
  _StubActivityLogRepo(this.handler);

  final Future<List<ActivityLogEntry>> Function(_LogCall call) handler;
  final calls = <_LogCall>[];

  @override
  Future<List<ActivityLogEntry>> fetchActivityLog({
    List<String>? storeIds,
    String? actorId,
    List<String>? actions,
    List<String>? excludeActions,
    DateTime? beforeCreatedAt,
    String? beforeId,
    int limit = 50,
  }) {
    final call = _LogCall(
      storeIds: storeIds,
      actorId: actorId,
      actions: actions,
      excludeActions: excludeActions,
      beforeCreatedAt: beforeCreatedAt,
      beforeId: beforeId,
      limit: limit,
    );
    calls.add(call);
    return handler(call);
  }
}

ActivityLogEntry _entry({
  required String id,
  String storeId = 'store-a',
  String storeName = 'Cabang Pusat',
  String? actorId = 'actor-1',
  String? actorName = 'Budi Santoso',
  String action = 'shift.closed',
  Map<String, dynamic>? detail,
  DateTime? createdAt,
}) => ActivityLogEntry(
  id: id,
  storeId: storeId,
  storeName: storeName,
  actorId: actorId,
  actorName: actorName,
  action: action,
  detail: detail,
  createdAt: createdAt ?? DateTime.utc(2026, 11, 30, 8, 0),
);

class _FakeBranchesNotifier extends BranchesNotifier {
  _FakeBranchesNotifier(this.list);

  final List<Branch> list;

  @override
  Future<List<Branch>> build() async => list;
}

class _TeamService implements EmployeeService {
  final calls = <String>[];

  @override
  Future<List<TeamMember>> listTeam(String storeId) async {
    calls.add(storeId);
    return [
      TeamMember.fromJson({
        'user_id': storeId == 'store-a' ? 'actor-a' : 'actor-b',
        'name': storeId == 'store-a' ? 'Ani Pusat' : 'Budi Barat',
        'role': 'cashier',
        'is_active': true,
        'has_account': true,
      }),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<ProviderContainer> _pumpScreen(
  WidgetTester tester, {
  required ActivityLogRepository repository,
  String role = StoreRole.owner,
  bool? cashierMode = false,
  String deviceStoreId = 'store-a',
  bool offline = false,
  int pageSize = 50,
  List<Branch>? branches,
  _TeamService? teamService,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        activityLogRepositoryProvider.overrideWithValue(repository),
        activityLogPageSizeProvider.overrideWithValue(pageSize),
        currentUserIdProvider.overrideWithValue('user-1'),
        currentRoleProvider.overrideWithValue(role),
        cashierModeProvider.overrideWithValue(cashierMode),
        deviceRosterProvider.overrideWith(
          (_) async => (storeId: deviceStoreId, employees: <DeviceEmployee>[]),
        ),
        isOfflineProvider.overrideWithValue(offline),
        canProvider(Perm.reportsView).overrideWithValue(
          role == StoreRole.owner || role == StoreRole.manager,
        ),
        canProvider(Perm.staffManage).overrideWithValue(teamService != null),
        if (teamService != null)
          employeeServiceProvider.overrideWithValue(teamService),
        branchesProvider.overrideWith(
          () => _FakeBranchesNotifier(
            branches ??
                [
                  const Branch(
                    id: 'store-a',
                    organizationId: 'org-1',
                    organizationName: 'Usaha',
                    name: 'Cabang Pusat',
                    inventoryEnabled: true,
                    isActive: true,
                    role: StoreRole.owner,
                    isCurrent: true,
                    canManage: true,
                  ),
                  const Branch(
                    id: 'store-b',
                    organizationId: 'org-1',
                    organizationName: 'Usaha',
                    name: 'Cabang Barat',
                    inventoryEnabled: true,
                    isActive: true,
                    role: StoreRole.owner,
                    isCurrent: false,
                    canManage: true,
                  ),
                ],
          ),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: const ActivityLogScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byType(ActivityLogScreen)),
  );
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('Model K37 & K38', () {
    test(
      'aksi monitoring menampilkan orang, outlet, tanggal WIB, dan label baru',
      () {
        for (final (code, label, group) in [
          (
            'employee.device_login',
            'Masuk di perangkat',
            ActivityFilterGroup.cashierAndDrawer,
          ),
          (
            'employee.cashier_exit',
            'Keluar kasir',
            ActivityFilterGroup.cashierAndDrawer,
          ),
          (
            'attendance.clocked_in',
            'Absen masuk',
            ActivityFilterGroup.employeesAndPin,
          ),
          (
            'attendance.clocked_out',
            'Absen pulang',
            ActivityFilterGroup.employeesAndPin,
          ),
        ]) {
          final entry = _entry(
            id: code,
            action: code,
            createdAt: DateTime.utc(2026, 11, 30, 19),
            detail: {'device_name': 'Tablet 1', 'email': 'contoh@example.test'},
          );
          expect(entry.actionLabel, label);
          expect(entry.group, group);
          final display = describeActivity(entry);
          expect(
            display.sentence,
            'Budi Santoso ${label.toLowerCase()} di Cabang Pusat · 01 Des 2026, 02:00 WIB',
          );
          expect(
            display.detail,
            code == 'employee.device_login' ? 'Tablet 1' : null,
          );
        }
      },
    );

    test('penggunaan fitur kasir versi baru masuk filter Kasir dan laci', () {
      const action = 'phase3.v2_rpc_used';
      final entry = _entry(
        id: action,
        action: action,
        detail: {
          'rpc_name': 'open_cash_shift_v2',
          'recorded_at': '2026-11-30T08:00:00Z',
        },
      );

      expect(entry.actionLabel, 'Gunakan fitur kasir versi baru');
      expect(entry.group, ActivityFilterGroup.cashierAndDrawer);
      final matchingGroups = ActivityFilterGroup.values.where((group) {
        final filter = actionFilterForGroups({group});
        return filter.actions?.contains(action) ??
            !(filter.excludeActions?.contains(action) ?? false);
      });
      expect(matchingGroups, [ActivityFilterGroup.cashierAndDrawer]);
      expect(describeActivity(entry).detail, isNull);
    });

    test(
      'aksi tak dikenal memakai label cadangan tanpa detail JSON mentah',
      () {
        final unknown = _entry(
          id: 'x',
          action: 'future.unknown_event',
          detail: {'secret_payload': 'abc123', 'raw': 99},
        );
        expect(unknown.actionLabel, 'Aktivitas sistem');
        expect(unknown.summaryDetail, isNull);
        expect(unknown.group, ActivityFilterGroup.other);
      },
    );

    test(
      'aksi dikenal memakai label Indonesia, ringkasan ter-whitelist, dan deteksi PIN bawaan',
      () {
        final shiftClose = _entry(
          id: '1',
          action: 'shift.closed',
          detail: {
            'closing_cash': 150000,
            'difference': -5000,
            'pin_purpose': 'close_shift',
            'used_default_pin': true,
          },
        );
        expect(shiftClose.actionLabel, 'Tutup kasir');
        expect(
          shiftClose.summaryDetail,
          'Kas akhir Rp 150.000 · Selisih -Rp 5.000',
        );
        expect(shiftClose.usesDefaultPin, isTrue);
        expect(shiftClose.group, ActivityFilterGroup.cashierAndDrawer);

        final pinReset = _entry(
          id: '2',
          action: 'reset_user_pin',
          detail: {'must_change': true, 'is_default': true},
        );
        expect(pinReset.actionLabel, 'Reset PIN');
        expect(pinReset.summaryDetail, 'Memakai PIN bawaan 123456');
        expect(pinReset.usesDefaultPin, isTrue);
        expect(pinReset.group, ActivityFilterGroup.employeesAndPin);

        expect(
          _entry(id: '3', action: 'pairing_code.created').group,
          ActivityFilterGroup.devicesAndPairing,
        );
        expect(
          _entry(id: '4', action: 'product.price_changed').group,
          ActivityFilterGroup.productsAndStock,
        );
        expect(
          _entry(id: '5', action: 'branch.created').group,
          ActivityFilterGroup.settingsAndBranches,
        );
      },
    );
  });

  group('Kebijakan cakupan K35 & K36', () {
    ActivityLogScope? readScope({
      required String role,
      required bool hasReportsView,
      required bool? cashierMode,
      String? deviceStoreId = 'store-device',
    }) {
      final container = ProviderContainer.test(
        overrides: [
          currentUserIdProvider.overrideWithValue('user-1'),
          currentRoleProvider.overrideWithValue(role),
          canProvider(Perm.reportsView).overrideWithValue(hasReportsView),
          cashierModeProvider.overrideWithValue(cashierMode),
          deviceRosterProvider.overrideWith(
            (_) async => deviceStoreId == null
                ? throw StateError('no roster')
                : (storeId: deviceStoreId, employees: <DeviceEmployee>[]),
          ),
        ],
      );
      if (cashierMode == true && deviceStoreId != null) {
        container.read(deviceRosterProvider);
      }
      return container.read(activityLogScopeProvider);
    }

    test(
      'Pemilik memakai lintas cabang (deviceStoreId null) di mode pemilik, kasir, maupun belum diketahui',
      () {
        for (final mode in [false, true, null]) {
          final scope = readScope(
            role: StoreRole.owner,
            hasReportsView: true,
            cashierMode: mode,
          );
          expect(scope, isNotNull);
          expect(scope!.deviceStoreId, isNull);
        }
      },
    );

    test(
      'Pemilik di ruang kerja outlet (tanpa token) menyaring ke outlet aktif (R2.e)',
      () async {
        final container = ProviderContainer.test(
          overrides: [
            currentUserIdProvider.overrideWithValue('user-1'),
            currentRoleProvider.overrideWithValue(StoreRole.owner),
            canProvider(Perm.reportsView).overrideWithValue(true),
            cashierModeProvider.overrideWithValue(false),
            branchesProvider.overrideWith(
              () => _FakeBranchesNotifier(const [
                Branch(
                  id: 'store-a',
                  organizationId: 'org-1',
                  organizationName: 'Usaha',
                  name: 'Cabang Pusat',
                  inventoryEnabled: true,
                  isActive: true,
                  role: StoreRole.owner,
                  isCurrent: true,
                  canManage: true,
                ),
              ]),
            ),
          ],
        );
        await container.read(branchesProvider.future);
        container.read(workspaceProvider.notifier).enterOutlet();
        final scope = container.read(activityLogScopeProvider);
        expect(scope, isNotNull);
        expect(scope!.deviceStoreId, 'store-a');
      },
    );

    test(
      'Manajer di mode pemilik null; mode kasir hanya cabang perangkat; mode belum diketahui null scope',
      () async {
        final ownerMode = readScope(
          role: StoreRole.manager,
          hasReportsView: true,
          cashierMode: false,
        );
        expect(ownerMode, isNotNull);
        expect(ownerMode!.deviceStoreId, isNull);

        final unknownMode = readScope(
          role: StoreRole.manager,
          hasReportsView: true,
          cashierMode: null,
        );
        expect(unknownMode, isNull);

        final container = ProviderContainer.test(
          overrides: [
            currentUserIdProvider.overrideWithValue('user-1'),
            currentRoleProvider.overrideWithValue(StoreRole.manager),
            canProvider(Perm.reportsView).overrideWithValue(true),
            cashierModeProvider.overrideWithValue(true),
            deviceRosterProvider.overrideWith(
              (_) async =>
                  (storeId: 'store-kasir', employees: <DeviceEmployee>[]),
            ),
          ],
        );
        await container.read(deviceRosterProvider.future);
        final cashierModeScope = container.read(activityLogScopeProvider);
        expect(cashierModeScope, isNotNull);
        expect(cashierModeScope!.deviceStoreId, 'store-kasir');
      },
    );

    test('Kasir tanpa reports.view mendapat scope null', () {
      expect(
        readScope(
          role: StoreRole.cashier,
          hasReportsView: false,
          cashierMode: true,
        ),
        isNull,
      );
    });
  });

  group('Provider paginasi, filter & permintaan usang', () {
    test(
      'halaman pertama, lanjut keyset, filter mengosongkan daftar, permintaan usang dibuang',
      () async {
        final page1 = [
          _entry(id: 'id-2', createdAt: DateTime.utc(2026, 11, 30, 10, 0)),
          _entry(id: 'id-1', createdAt: DateTime.utc(2026, 11, 30, 9, 0)),
        ];
        final page2 = [
          _entry(id: 'id-0', createdAt: DateTime.utc(2026, 11, 30, 8, 0)),
        ];
        final slowOldFilter = Completer<List<ActivityLogEntry>>();
        var phase = 0;

        final repo = _StubActivityLogRepo((call) async {
          if (phase == 0 && call.beforeId == null) return page1;
          if (phase == 0 && call.beforeId == 'id-1') return page2;
          if (phase == 1) return slowOldFilter.future;
          return [
            _entry(
              id: 'fresh-only',
              storeId: 'store-b',
              storeName: 'Cabang Barat',
            ),
          ];
        });

        final container = ProviderContainer.test(
          overrides: [
            activityLogRepositoryProvider.overrideWithValue(repo),
            activityLogPageSizeProvider.overrideWithValue(2),
            currentUserIdProvider.overrideWithValue('user-1'),
            currentRoleProvider.overrideWithValue(StoreRole.owner),
            canProvider(Perm.reportsView).overrideWithValue(true),
            cashierModeProvider.overrideWithValue(false),
            isOfflineProvider.overrideWithValue(false),
          ],
        );

        final sub = container.listen(activityLogProvider, (_, _) {});
        addTearDown(sub.close);
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);

        var state = container.read(activityLogProvider);
        expect(state.items.map((e) => e.id).toList(), ['id-2', 'id-1']);
        expect(state.hasMore, isTrue);

        await container.read(activityLogProvider.notifier).loadMore();
        state = container.read(activityLogProvider);
        expect(state.items.map((e) => e.id).toList(), ['id-2', 'id-1', 'id-0']);
        expect(state.hasMore, isFalse);
        expect(repo.calls.last.beforeId, 'id-1');
        expect(
          repo.calls.last.beforeCreatedAt,
          DateTime.utc(2026, 11, 30, 9, 0),
        );

        // Ganti filter A (lambat), langsung ganti filter B sebelum A selesai.
        phase = 1;
        final futureSlow = container
            .read(activityLogProvider.notifier)
            .setStoreFilter('store-a');
        // Segera setelah filter diubah, daftar dikosongkan dan isLoading = true.
        expect(container.read(activityLogProvider).items, isEmpty);
        expect(container.read(activityLogProvider).isLoading, isTrue);

        phase = 2;
        await container
            .read(activityLogProvider.notifier)
            .setStoreFilter('store-b');
        // Selesaikan permintaan usang A setelah B selesai: hasilnya harus dibuang.
        slowOldFilter.complete([_entry(id: 'stale-entry', storeId: 'store-a')]);
        await futureSlow;

        state = container.read(activityLogProvider);
        expect(state.items.map((e) => e.id).toList(), ['fresh-only']);
        expect(state.selectedStoreId, 'store-b');
      },
    );
  });

  group('Widget & izin menu', () {
    testWidgets(
      'menu Log Aktivitas: Kasir tidak melihat, Manajer & Pemilik melihat',
      (tester) async {
        List<String> labelsFor(String role) => visibleDestinations(
          NavigationContext(
            access: StoreAccess(
              role: role,
              permissions: Perm.rolePermissions[role]!.toSet(),
            ),
            branches: const [],
          ),
        ).map((d) => d.destination.label).toList();

        expect(labelsFor(StoreRole.cashier), isNot(contains('Log Aktivitas')));
        expect(labelsFor(StoreRole.manager), contains('Log Aktivitas'));
        expect(labelsFor(StoreRole.owner), contains('Log Aktivitas'));
      },
    );

    testWidgets(
      'daftar menampilkan label, pelaku, cabang, PIN bawaan, kelompok hari, dan tanpa JSON',
      (tester) async {
        final now = DateTime.now().toUtc();
        final yesterday = now.subtract(const Duration(days: 1));
        final repo = _StubActivityLogRepo(
          (_) async => [
            _entry(
              id: '1',
              action: 'shift.closed',
              actorName: 'Sari Kasir',
              storeName: 'Cabang Pusat',
              detail: {
                'closing_cash': 200000,
                'used_default_pin': true,
                'secret_raw': 'tidak-boleh-muncul',
              },
              createdAt: now,
            ),
            _entry(
              id: '2',
              action: 'unmapped.action_code',
              actorName: null,
              storeName: 'Cabang Barat',
              detail: {'raw_json_key': 'secret_value'},
              createdAt: yesterday,
            ),
          ],
        );

        await _pumpScreen(tester, repository: repo);

        expect(find.text('Hari ini'), findsOneWidget);
        expect(find.text('Kemarin'), findsOneWidget);
        expect(find.text('PIN bawaan'), findsOneWidget);
        expect(
          find.textContaining('Sari Kasir tutup kasir di Cabang Pusat ·'),
          findsOneWidget,
        );
        expect(find.text('Kas akhir Rp 200.000'), findsOneWidget);
        expect(
          find.textContaining('Aktivitas sistem di Cabang Barat ·'),
          findsOneWidget,
        );
        expect(find.textContaining('raw_json_key'), findsNothing);
        expect(find.textContaining('secret_value'), findsNothing);
        expect(find.textContaining('tidak-boleh-muncul'), findsNothing);
        expect(find.textContaining('{'), findsNothing);
      },
    );

    testWidgets('filter jenis memicu fetch dengan kelompok terpilih', (
      tester,
    ) async {
      final repo = _StubActivityLogRepo((_) async => []);
      await _pumpScreen(tester, repository: repo);

      await tester.tap(find.text('Kasir dan laci'));
      await tester.pumpAndSettle();

      expect(repo.calls.last.actions, contains('shift.opened'));
      expect(repo.calls.last.actions, contains('transaction.void'));
      expect(find.text('Tidak ada aktivitas yang cocok'), findsOneWidget);
      expect(find.text('Reset filter'), findsWidgets);
    });

    testWidgets('keadaan kosong, galat + coba lagi, dan offline', (
      tester,
    ) async {
      var shouldFail = true;
      final repo = _StubActivityLogRepo((_) async {
        if (shouldFail) throw Exception('server error');
        return [];
      });

      await _pumpScreen(tester, repository: repo);
      expect(find.text('Log aktivitas gagal dimuat'), findsOneWidget);
      shouldFail = false;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada aktivitas'), findsOneWidget);

      await _pumpScreen(
        tester,
        repository: _StubActivityLogRepo((_) async => []),
        offline: true,
      );
      expect(find.text('Tidak ada koneksi internet'), findsOneWidget);
    });

    testWidgets(
      'filter cabang dan pelaku lewat lembar pilihan serta blokir tanpa izin',
      (tester) async {
        final repo = _StubActivityLogRepo(
          (_) async => [
            _entry(
              id: 'e1',
              actorId: 'actor-1',
              actorName: 'Budi Santoso',
              storeId: 'store-b',
              storeName: 'Cabang Barat',
            ),
          ],
        );
        await _pumpScreen(tester, repository: repo);

        await tester.tap(find.text('Semua cabang'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cabang Barat').last);
        await tester.pumpAndSettle();
        expect(repo.calls.last.storeIds, ['store-b']);

        await tester.tap(find.text('Semua orang'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Budi Santoso'));
        await tester.pumpAndSettle();
        expect(repo.calls.last.actorId, 'actor-1');

        await _pumpScreen(
          tester,
          repository: _StubActivityLogRepo((_) async => []),
          role: StoreRole.cashier,
        );
        expect(
          find.text('Anda tidak memiliki izin untuk melihat log aktivitas.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'orang mengikuti anggota cabang, termasuk sebelum orang itu punya log',
      (tester) async {
        final repo = _StubActivityLogRepo((_) async => []);
        final team = _TeamService();
        await _pumpScreen(tester, repository: repo, teamService: team);
        await tester.tap(find.text('Semua orang'));
        await tester.pumpAndSettle();
        expect(find.text('Ani Pusat'), findsOneWidget);
        expect(find.text('Budi Barat'), findsOneWidget);
        expect(find.text('Pemilik'), findsOneWidget);
        await tester.tap(find.text('Ani Pusat'));
        await tester.pumpAndSettle();
        expect(repo.calls.last.actorId, 'actor-a');

        await tester.tap(find.text('Semua cabang'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cabang Barat'));
        await tester.pumpAndSettle();
        expect(repo.calls.last.storeIds, ['store-b']);
        expect(repo.calls.last.actorId, isNull);
        await tester.tap(find.text('Semua orang'));
        await tester.pumpAndSettle();
        expect(find.text('Ani Pusat'), findsNothing);
        expect(find.text('Budi Barat'), findsOneWidget);
        expect(find.text('Pemilik'), findsOneWidget);
        expect(team.calls.toSet(), {'store-a', 'store-b'});
      },
    );

    testWidgets(
      'L4.T5: filter Lainnya menyaring di server dan tetap menampilkan baris lama',
      (tester) async {
        final serverRows = [
          for (var i = 0; i < 50; i++)
            _entry(
              id: 'known-$i',
              action: 'branch.created',
              createdAt: DateTime.utc(
                2026,
                11,
                30,
                12,
              ).subtract(Duration(minutes: i)),
            ),
          _entry(
            id: 'cashier-1',
            action: 'shift.opened',
            createdAt: DateTime.utc(2026, 11, 29, 9),
          ),
          _entry(
            id: 'other-1',
            action: 'custom.unknown_event',
            createdAt: DateTime.utc(2026, 11, 29, 8),
          ),
          _entry(
            id: 'other-2',
            action: 'legacy.custom_event',
            createdAt: DateTime.utc(2026, 11, 29, 7),
          ),
        ];

        final repo = _StubActivityLogRepo((call) async {
          final filtered = serverRows.where((e) {
            if (call.actions != null && !call.actions!.contains(e.action)) {
              return false;
            }
            if (call.excludeActions != null &&
                call.excludeActions!.contains(e.action)) {
              return false;
            }
            return true;
          });
          return filtered.take(call.limit ?? 50).toList();
        });

        final container = await _pumpScreen(tester, repository: repo);

        // Pilih Lainnya saja -> actions null, excludeActions berisi semua aksi terpetakan.
        final otherOption = find.text('Lainnya');
        await tester.ensureVisible(otherOption);
        await tester.pumpAndSettle();
        await tester.tap(otherOption);
        await tester.pumpAndSettle();

        expect(repo.calls.last.actions, isNull);
        expect(repo.calls.last.excludeActions, isNotNull);
        expect(repo.calls.last.excludeActions, contains('shift.opened'));
        expect(repo.calls.last.excludeActions, contains('branch.created'));
        final stateOtherOnly = container.read(activityLogProvider);
        expect(stateOtherOnly.items.map((e) => e.id).toList(), [
          'other-1',
          'other-2',
        ]);

        // Tambah Kasir dan laci bersama Lainnya -> actions null,
        // excludeActions hanya aksi terpetakan di luar Kasir dan laci.
        final cashierOption = find.text('Kasir dan laci');
        await tester.ensureVisible(cashierOption);
        await tester.pumpAndSettle();
        await tester.tap(cashierOption);
        await tester.pumpAndSettle();

        expect(repo.calls.last.actions, isNull);
        expect(repo.calls.last.excludeActions, isNotNull);
        expect(repo.calls.last.excludeActions, isNot(contains('shift.opened')));
        expect(repo.calls.last.excludeActions, contains('branch.created'));
        final stateBoth = container.read(activityLogProvider);
        expect(stateBoth.items.any((e) => e.id == 'other-1'), isTrue);
        expect(stateBoth.items.any((e) => e.action == 'shift.opened'), isTrue);
      },
    );
  });
}
