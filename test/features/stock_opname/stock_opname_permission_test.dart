import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/stock_opname/screens/stock_opname_detail_screen.dart';
import 'package:etoong/features/stock_opname/screens/stock_opname_list_screen.dart';
import 'package:etoong/features/stock_opname/screens/stock_opname_review_screen.dart';
import 'package:etoong/models/stock_opname_item.dart';
import 'package:etoong/models/stock_opname_session.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/stock_opname_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role, this.permissions);

  final String role;
  final Set<String> permissions;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: permissions);
}

StockOpnameSession _session(String status) => StockOpnameSession(
  id: 'sess-1',
  storeId: 'store-a',
  sessionDate: DateTime(2026, 11, 17),
  status: status,
  referenceNumber: 'OPN-001',
  createdBy: 'user-a',
  createdAt: DateTime(2026, 11, 17, 8),
  updatedAt: DateTime(2026, 11, 17, 9),
);

StockOpnameItem _item({
  String id = 'item-1',
  int? physicalCount,
  int systemStock = 10,
}) => StockOpnameItem(
  id: id,
  sessionId: 'sess-1',
  productId: 'prod-1',
  productName: 'Beras Premium',
  systemStock: systemStock,
  physicalCount: physicalCount,
  expectedAtCount: systemStock,
  countedAt: physicalCount == null ? null : DateTime(2026, 11, 17, 9),
  createdAt: DateTime(2026, 11, 17, 8),
);

class _Sessions extends StockOpnameSessionsNotifier {
  _Sessions(this.sessions);

  final List<StockOpnameSession> sessions;

  @override
  Future<List<StockOpnameSession>> build() async => sessions;
}

class _Items extends StockOpnameItemsNotifier {
  _Items(super.sessionId, this.items);

  final List<StockOpnameItem> items;

  @override
  Future<List<StockOpnameItem>> build() async => items;
}

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  required String role,
  required Set<String> permissions,
  required StockOpnameSession session,
  List<StockOpnameItem> items = const [],
  Size size = const Size(1280, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        storeAccessProvider.overrideWith(
          () => _AccessNotifier(role, permissions),
        ),
        stockOpnameSessionsProvider.overrideWith(() => _Sessions([session])),
        stockOpnameSessionDetailProvider(
          'sess-1',
        ).overrideWith((ref) async => session),
        stockOpnameItemsProvider(
          'sess-1',
        ).overrideWith(() => _Items('sess-1', items)),
        stockOpnameSessionSummaryProvider('sess-1').overrideWith(
          (ref) async => {
            'total_items': items.length,
            'counted_items': items.where((item) => item.isCounted).length,
            'uncounted_items': items.where((item) => !item.isCounted).length,
            'items_with_discrepancy': items
                .where((item) => item.hasDiscrepancy)
                .length,
            'total_surplus': 0,
            'total_deficit': 0,
          },
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(
          fontFamily: 'Inter',
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F172A)),
        ),
        home: MediaQuery(
          data: MediaQueryData(size: size),
          child: screen,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('Opname: Sesi Baru mengikuti opname.count', () {
    testWidgets('pemegang opname.count melihat Sesi Baru', (tester) async {
      await _pump(
        tester,
        const StockOpnameListScreen(),
        role: StoreRole.staff,
        permissions: {Perm.opnameCount, Perm.inventoryView},
        session: _session('draft'),
      );

      expect(find.text('Sesi Baru'), findsOneWidget);
    });

    testWidgets('tanpa opname.count tidak ditawari Sesi Baru', (tester) async {
      await _pump(
        tester,
        const StockOpnameListScreen(),
        role: StoreRole.cashier,
        permissions: {Perm.posSell, Perm.inventoryView},
        session: _session('draft'),
      );

      expect(find.text('Stok Opname'), findsOneWidget);
      expect(find.text('Sesi Baru'), findsNothing);
    });
  });

  group('Opname: aksi hitung mengikuti opname.count', () {
    testWidgets('penghitung melihat input dan tombol Simpan', (tester) async {
      await _pump(
        tester,
        const StockOpnameDetailScreen(sessionId: 'sess-1'),
        role: StoreRole.staff,
        permissions: {Perm.opnameCount},
        session: _session('counting'),
        items: [_item()],
      );

      expect(find.text('Simpan'), findsOneWidget);
      expect(find.byType(TextField), findsWidgets);
    });

    testWidgets('tanpa opname.count input hitungan diganti penjelasan izin', (
      tester,
    ) async {
      await _pump(
        tester,
        const StockOpnameDetailScreen(sessionId: 'sess-1'),
        role: StoreRole.manager,
        permissions: {Perm.opnameReview},
        session: _session('counting'),
        items: [_item()],
      );

      expect(find.text('Simpan'), findsNothing);
      expect(
        find.textContaining('izin menghitung stok opname'),
        findsOneWidget,
      );
    });
  });

  group('Opname: review, approve, dan posting dipisah', () {
    testWidgets('reviewer tanpa approve/post hanya melihat aksi review', (
      tester,
    ) async {
      await _pump(
        tester,
        const StockOpnameReviewScreen(sessionId: 'sess-1'),
        role: StoreRole.warehouse,
        permissions: {Perm.opnameReview},
        session: _session('awaiting_approval'),
        items: [_item(physicalCount: 8)],
      );

      expect(find.text('Batalkan'), findsOneWidget);
      expect(find.text('Setujui'), findsNothing);
      expect(find.text('Tolak'), findsNothing);
      expect(find.text('Posting Stok'), findsNothing);
    });

    testWidgets('approver melihat Setujui dan Tolak, bukan Posting', (
      tester,
    ) async {
      await _pump(
        tester,
        const StockOpnameReviewScreen(sessionId: 'sess-1'),
        role: StoreRole.manager,
        permissions: {Perm.opnameApprove},
        session: _session('awaiting_approval'),
        items: [_item(physicalCount: 8)],
      );

      expect(find.text('Setujui'), findsOneWidget);
      expect(find.text('Tolak'), findsOneWidget);
      expect(find.text('Posting Stok'), findsNothing);
      expect(find.text('Batalkan'), findsNothing);
    });
  });
}
