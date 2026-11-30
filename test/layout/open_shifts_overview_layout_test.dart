import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/models/open_shift_overview.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/cash_shift/repositories/cash_shift_repository.dart';
import 'package:etoong/features/cash_shift/screens/close_cash_register_panel.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/providers/auth_epoch_provider.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/screens/dashboard/widgets/open_shifts_overview_card.dart';
import 'package:etoong/services/branch_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

OpenShiftOverview _shift(
  String store, {
  bool stale = false,
  String? registerName,
}) => OpenShiftOverview.fromJson({
  'store_id': store,
  'store_name': 'Cabang $store dengan nama panjang',
  'register_id': 'register-$store-$stale',
  'register_code': 'REG-01',
  'register_name': registerName ?? 'Laci $store untuk transaksi di etalase depan',
  'shift_id': 'shift-$store-$stale',
  'shift_number': 'S1',
  'opened_by': 'opener',
  'opener_name': 'Petugas pembuka dengan nama panjang',
  'opened_at': '2026-12-04T16:59:00Z',
  'is_stale': stale,
});

class _Repository extends CashShiftRepository {
  _Repository(this.rows, {this.fail = false});

  final List<OpenShiftOverview> rows;
  bool fail;
  final requests = <List<String>?>[];
  final summaries = <String>[];

  @override
  Future<List<OpenShiftOverview>> fetchOpenShifts(
    List<String>? storeIds,
  ) async {
    requests.add(storeIds);
    if (fail) throw StateError('test failure');
    return rows;
  }

  @override
  Future<CashShift> fetchSummary(String shiftId) async {
    summaries.add(shiftId);
    final row = rows.singleWhere((row) => row.shiftId == shiftId);
    return CashShift(
      id: row.shiftId,
      storeId: row.storeId,
      shiftNumber: 'S1',
      status: 'open',
      openingCash: 0,
      openedAt: row.openedAt,
    );
  }
}

class _BranchService extends BranchService {
  String current = 'A';
  final switches = <String>[];

  @override
  Future<Branch> switchActiveBranch(String branchId) async {
    switches.add(branchId);
    current = branchId;
    return (await fetchBranches()).single;
  }

  @override
  Future<List<Branch>> fetchBranches() async => [
    Branch.fromJson({
      'id': current,
      'name': 'Cabang $current',
      'is_current': true,
    }),
  ];
}

final _offlineProvider = NotifierProvider<_Offline, bool>(_Offline.new);

class _Offline extends Notifier<bool> {
  _Offline([this.initial = false]);
  final bool initial;

  @override
  bool build() => initial;

  void setOffline(bool value) => state = value;
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  _Repository repository, {
  Size size = const Size(390, 844),
  double scale = 1,
  String role = StoreRole.owner,
  bool canClose = true,
  bool? cashierMode = false,
  bool offline = false,
  _BranchService? branches,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('owner'),
        cashierModeProvider.overrideWithValue(cashierMode),
        _offlineProvider.overrideWith(() => _Offline(offline)),
        isOfflineProvider.overrideWith((ref) => ref.watch(_offlineProvider)),
        if (branches != null) branchServiceProvider.overrideWithValue(branches),
        deviceRosterProvider.overrideWith(
          (ref) async => (storeId: 'A', employees: <DeviceEmployee>[]),
        ),
        currentRoleProvider.overrideWithValue(role),
        canProvider(
          Perm.reportsView,
        ).overrideWithValue(role == StoreRole.owner),
        canProvider(
          Perm.shiftManage,
        ).overrideWithValue(role == StoreRole.manager),
        canProvider(Perm.shiftClose).overrideWithValue(canClose),
        profileProvider.overrideWith(
          (ref) async => Profile(
            id: 'owner',
            fullName: '',
            email: '',
            storeId: branches?.current ?? 'A',
            createdAt: DateTime(2026),
          ),
        ),
        cashShiftRepositoryProvider.overrideWithValue(repository),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const Scaffold(
          body: SingleChildScrollView(child: OpenShiftsOverviewCard()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byType(OpenShiftsOverviewCard)),
  );
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  final scenarios = {
    'kosong': <OpenShiftOverview>[],
    'satu cabang': [_shift('A')],
    'banyak cabang': [_shift('B'), _shift('A')],
    'stale': [_shift('B', stale: true), _shift('A'), _shift('B')],
  };
  for (final size in [const Size(360, 800), const Size(1024, 720)]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      for (final scenario in scenarios.entries) {
        testWidgets('Laci ${scenario.key}, $size, $scale', (tester) async {
          await _pump(
            tester,
            _Repository(scenario.value),
            size: size,
            scale: scale,
          );
          expect(tester.takeException(), isNull);
          expect(
            find.text('Laci terbuka'),
            scenario.value.isEmpty ? findsNothing : findsOneWidget,
          );
          if (scenario.key == 'stale') {
            expect(find.textContaining('Cabang B'), findsOneWidget);
            expect(find.textContaining('Cabang A'), findsOneWidget);
          }
          for (final button in tester.widgetList<ButtonStyleButton>(
            find.bySubtype<ButtonStyleButton>(),
          )) {
            final size = tester.getSize(find.byWidget(button));
            expect(size.width, greaterThanOrEqualTo(48));
            expect(size.height, greaterThanOrEqualTo(48));
          }
        });
      }
    }
  }

  testWidgets(
    'Pemilik melihat lintas cabang, satu judul per cabang, stale di atas dan menonjol',
    (tester) async {
      final repository = _Repository([
        _shift('B', registerName: 'Laci B Baru'),
        _shift('A'),
        _shift('B', stale: true, registerName: 'Laci B Lama'),
      ]);
      await _pump(tester, repository);
      expect(repository.requests, [null]);
      expect(find.textContaining('Cabang B'), findsOneWidget);
      expect(find.textContaining('Cabang A'), findsOneWidget);
      expect(find.text('Dibuka sebelum hari ini'), findsOneWidget);
      expect(find.text('04 Des 2026, 23:59 WIB'), findsNWidgets(3));

      final branchBTop = tester.getTopLeft(find.textContaining('Cabang B')).dy;
      final staleTop = tester.getTopLeft(find.text('Laci B Lama')).dy;
      final freshBTop = tester.getTopLeft(find.text('Laci B Baru')).dy;
      final branchATop = tester.getTopLeft(find.textContaining('Cabang A')).dy;
      expect(branchBTop, lessThan(staleTop));
      expect(staleTop, lessThan(freshBTop));
      expect(freshBTop, lessThan(branchATop));

      final colors = Theme.of(
        tester.element(find.byType(OpenShiftsOverviewCard)),
      ).colorScheme;
      Container rowBox(String registerName) => tester.widget<Container>(
        find
            .ancestor(
              of: find.text(registerName),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(
        (rowBox('Laci B Lama').decoration! as BoxDecoration).color,
        colors.errorContainer,
      );
      expect(
        (rowBox('Laci B Baru').decoration! as BoxDecoration).color,
        colors.surfaceContainerLow,
      );

      expect(find.text('Tutup Kasir'), findsOneWidget);
      expect(find.text('Buka cabang ini'), findsNWidgets(2));
    },
  );

  testWidgets('Pemilik mode kasir & belum diketahui tetap memuat lintas cabang', (
    tester,
  ) async {
    for (final mode in [true, null]) {
      final repository = _Repository([_shift('A'), _shift('B')]);
      await _pump(tester, repository, role: StoreRole.owner, cashierMode: mode);
      expect(repository.requests, [null]);
      expect(find.text('Laci terbuka'), findsOneWidget);
      expect(find.textContaining('Cabang B'), findsOneWidget);
      expect(find.text('Buka cabang ini'), findsOneWidget);
    }
  });

  testWidgets('Manajer mode kasir hanya memuat cabang perangkat', (
    tester,
  ) async {
    final repository = _Repository([_shift('A'), _shift('B')]);
    await _pump(tester, repository, role: StoreRole.manager, cashierMode: true);
    expect(repository.requests, [
      ['A'],
    ]);
    expect(find.text('Laci terbuka'), findsOneWidget);
    expect(find.textContaining('Cabang B'), findsNothing);
    expect(find.text('Buka cabang ini'), findsNothing);
  });

  testWidgets('Kasir tanpa izin laporan tidak memanggil RPC', (tester) async {
    final repository = _Repository([_shift('A')]);
    await _pump(tester, repository, role: StoreRole.cashier, cashierMode: true);
    expect(repository.requests, isEmpty);
    expect(find.text('Laci terbuka'), findsNothing);
  });

  testWidgets('Manajer mode belum diketahui tidak memanggil RPC lintas cabang', (
    tester,
  ) async {
    final repository = _Repository([_shift('A')]);
    await _pump(tester, repository, role: StoreRole.manager, cashierMode: null);
    expect(repository.requests, isEmpty);
    expect(find.text('Laci terbuka'), findsNothing);
  });

  testWidgets('Tanpa shift.close semua baris hanya informasi', (tester) async {
    await _pump(
      tester,
      _Repository([_shift('A'), _shift('B')]),
      canClose: false,
    );
    expect(find.text('Laci terbuka'), findsOneWidget);
    expect(find.text('Tutup Kasir'), findsNothing);
    expect(find.text('Buka cabang ini'), findsNothing);
  });

  testWidgets('Coba lagi memuat laci setelah gagal', (tester) async {
    final repository = _Repository([_shift('A')], fail: true);
    await _pump(tester, repository);
    expect(find.text('Laci terbuka'), findsNothing);
    expect(find.text('Coba lagi'), findsOneWidget);
    repository.fail = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(repository.requests, [null, null]);
    expect(find.text('Laci terbuka'), findsOneWidget);
  });

  testWidgets('Offline tanpa cache meminta koneksi', (tester) async {
    final repository = _Repository([_shift('A')]);
    await _pump(tester, repository, offline: true);
    expect(repository.requests, isEmpty);
    expect(find.textContaining('Sambungkan internet'), findsOneWidget);
  });

  testWidgets('Pindah cabang menawarkan panel PIN untuk laci yang dipilih', (
    tester,
  ) async {
    final branches = _BranchService();
    final repository = _Repository([_shift('A'), _shift('B')]);
    await _pump(tester, repository, branches: branches);
    await tester.tap(find.text('Buka cabang ini'));
    await tester.pumpAndSettle();
    expect(branches.switches, ['B']);
    expect(repository.summaries, isEmpty);
    expect(
      tester.getTopLeft(find.text('Tutup Kasir')).dy,
      greaterThan(tester.getTopLeft(find.textContaining('Cabang B')).dy),
    );
    await tester.tap(find.text('Tutup Kasir'));
    await tester.pumpAndSettle();
    final panel = tester.widget<CloseCashRegisterPanel>(
      find.byType(CloseCashRegisterPanel),
    );
    expect(panel.shift.id, 'shift-B-false');
    expect(find.textContaining('PIN'), findsWidgets);
    expect(repository.summaries, ['shift-B-false']);
  });

  testWidgets(
    'Offline mempertahankan data; koneksi pulih, resume, dan epoch memuat ulang',
    (tester) async {
      final repository = _Repository([_shift('A')]);
      final container = await _pump(tester, repository);
      container.read(_offlineProvider.notifier).setOffline(true);
      await tester.pumpAndSettle();
      expect(find.text('Offline. Menampilkan data terakhir.'), findsOneWidget);
      expect(find.text('Tutup Kasir'), findsNothing);
      expect(repository.requests, [null]);

      container.read(_offlineProvider.notifier).setOffline(false);
      await tester.pumpAndSettle();
      expect(repository.requests, [null, null]);
      expect(find.text('Offline. Menampilkan data terakhir.'), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(repository.requests, [null, null, null]);

      container.read(authEpochProvider.notifier).bump();
      await tester.pumpAndSettle();
      expect(repository.requests, [null, null, null, null]);
    },
  );
}
