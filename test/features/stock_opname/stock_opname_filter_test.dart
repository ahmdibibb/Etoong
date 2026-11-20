import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/stock_opname_session.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/stock_opname_provider.dart';
import 'package:etoong/features/stock_opname/screens/stock_opname_list_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

StockOpnameSession _session(String status) => StockOpnameSession(
  id: 'opname-$status',
  storeId: 'store-a',
  sessionDate: DateTime.utc(2026, 11, 20),
  status: status,
  notes: 'sesi-$status',
  createdBy: 'user-a',
  createdAt: DateTime.utc(2026, 11, 20),
  updatedAt: DateTime.utc(2026, 11, 20),
);

class _Sessions extends StockOpnameSessionsNotifier {
  @override
  Future<List<StockOpnameSession>> build() async => [
    _session('draft'),
    _session('counting'),
    _session('in_progress'),
    _session('review'),
    _session('awaiting_approval'),
    _session('recount'),
    _session('posted'),
    _session('completed'),
    _session('cancelled'),
  ];
}

class _Access extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: StoreRole.owner, permissions: {Perm.opnameCount});
}

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(393, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        stockOpnameSessionsProvider.overrideWith(_Sessions.new),
        storeAccessProvider.overrideWith(_Access.new),
        // Tombol menu di AppBar menghitung isi keranjang, yang membaca
        // pengguna aktif. Test tata letak cukup memberi id tetap.
        currentUserIdProvider.overrideWithValue('user-1'),
      ],
      child: const MaterialApp(home: StockOpnameListScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapChip(WidgetTester tester, String label) async {
  final chip = find.widgetWithText(FilterChip, label);
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  testWidgets('Semua menampilkan seluruh sesi', (tester) async {
    await _pump(tester);

    for (final status in [
      'draft',
      'counting',
      'in_progress',
      'review',
      'awaiting_approval',
      'recount',
      'posted',
      'completed',
      'cancelled',
    ]) {
      expect(find.text('sesi-$status'), findsOneWidget, reason: status);
    }
  });

  testWidgets('Menghitung mencakup counting dan in_progress lama', (
    tester,
  ) async {
    await _pump(tester);
    await _tapChip(tester, 'Menghitung');

    expect(find.text('sesi-counting'), findsOneWidget);
    expect(find.text('sesi-in_progress'), findsOneWidget);
    expect(find.text('sesi-posted'), findsNothing);
    expect(find.text('sesi-awaiting_approval'), findsNothing);
  });

  testWidgets('Selesai mencakup posted dan completed lama', (tester) async {
    await _pump(tester);
    await _tapChip(tester, 'Selesai');

    expect(find.text('sesi-posted'), findsOneWidget);
    expect(find.text('sesi-completed'), findsOneWidget);
    expect(find.text('sesi-counting'), findsNothing);
  });

  testWidgets('Menunggu persetujuan memakai label sendiri', (tester) async {
    await _pump(tester);
    await _tapChip(tester, 'Menunggu persetujuan');

    expect(find.text('sesi-awaiting_approval'), findsOneWidget);
    expect(find.text('sesi-review'), findsNothing);
    expect(find.text('sesi-counting'), findsNothing);
  });

  testWidgets('Draft dan Review memisahkan statusnya', (tester) async {
    await _pump(tester);
    await _tapChip(tester, 'Draft');
    expect(find.text('sesi-draft'), findsOneWidget);
    expect(find.text('sesi-review'), findsNothing);

    await _tapChip(tester, 'Review');
    expect(find.text('sesi-review'), findsOneWidget);
    expect(find.text('sesi-draft'), findsNothing);
  });
}
