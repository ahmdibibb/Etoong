import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/inventory/screens/stock_movement_screen.dart';
import 'package:etoong/features/pin/models/pin_models.dart';
import 'package:etoong/features/pin/providers/pin_providers.dart';
import 'package:etoong/features/pin/repositories/pin_repository.dart';
import 'package:etoong/features/purchasing/models/purchase_invoice.dart';
import 'package:etoong/features/purchasing/models/supplier.dart';
import 'package:etoong/features/purchasing/providers/purchasing_providers.dart';
import 'package:etoong/features/purchasing/screens/purchase_detail_screen.dart';
import 'package:etoong/features/purchasing/screens/purchase_form_screen.dart';
import 'package:etoong/features/purchasing/screens/purchase_list_screen.dart';
import 'package:etoong/features/rbac/screens/manage_access_screen.dart';
import 'package:etoong/features/stock_opname/screens/stock_opname_detail_screen.dart';
import 'package:etoong/features/stock_opname/screens/stock_opname_list_screen.dart';
import 'package:etoong/features/stock_opname/screens/stock_opname_review_screen.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/stock_movement.dart';
import 'package:etoong/models/stock_opname_session.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/inventory_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/stock_opname_provider.dart';
import 'package:etoong/widgets/app_bar_navigation_lead.dart';
import 'package:etoong/widgets/hamburger_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

const _register = Register(
  id: 'reg-1',
  storeId: 'st1',
  code: 'REG-01',
  name: 'Kasir Utama',
  isActive: true,
);

class _Access extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: StoreRole.owner,
    permissions: {
      Perm.staffManage,
      Perm.reportsView,
      Perm.purchasingManage,
      Perm.purchasingReceive,
      Perm.inventoryView,
      Perm.opnameCount,
      Perm.shiftOpen,
      Perm.shiftClose,
      Perm.shiftManage,
    },
  );
}

class _Invoices extends PurchaseInvoicesNotifier {
  @override
  Future<List<PurchaseInvoice>> build() async => const [];
}

class _Suppliers extends SuppliersNotifier {
  @override
  Future<List<Supplier>> build() async => const [];
}

class _Sessions extends StockOpnameSessionsNotifier {
  @override
  Future<List<StockOpnameSession>> build() async => const [];
}

class _Members extends StoreMembersNotifier {
  @override
  Future<List<StoreMember>> build() async => const [];
}

class _Products extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => const [];
}

class _SelectedRegister extends SelectedRegisterNotifier {
  @override
  Future<Register?> build() async => _register;
}

class _ActiveShift extends ActiveShiftNotifier {
  @override
  Future<CashShift?> build() async => null;
}

class _ShiftHistory extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => const [];
}

/// PIN selalu benar pada test tata letak.
class _FakePinRepository implements PinRepository {
  @override
  Future<PinCheckResult> verify(String pin, {String? purpose}) async =>
      const PinCheckResult(ok: true);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<Override> _overrides() => [
  storeAccessProvider.overrideWith(_Access.new),
  purchaseInvoicesProvider.overrideWith(_Invoices.new),
  suppliersProvider.overrideWith(_Suppliers.new),
  stockOpnameSessionsProvider.overrideWith(_Sessions.new),
  storeMembersProvider.overrideWith(_Members.new),
  productsProvider.overrideWith(_Products.new),
  stockMovementsProvider.overrideWith((ref) async => const <StockMovement>[]),
  authorizedRegistersProvider.overrideWith((ref) async => const [_register]),
  selectedRegisterProvider.overrideWith(_SelectedRegister.new),
  activeShiftProvider.overrideWith(_ActiveShift.new),
  shiftHistoryProvider.overrideWith(_ShiftHistory.new),
  currentUserIdProvider.overrideWithValue('user-1'),
  pinRepositoryProvider.overrideWithValue(_FakePinRepository()),
];

/// Menjalankan `screen` dalam dua mode: sebagai halaman yang didorong (`push`)
/// sehingga ada halaman di bawahnya, atau sebagai halaman tingkat atas.
Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  required bool pushed,
  Size size = const Size(390, 844),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final router = GoRouter(
    initialLocation: pushed ? '/base' : '/target',
    routes: [
      GoRoute(
        path: '/base',
        builder: (_, _) => const Scaffold(body: SizedBox.shrink()),
      ),
      GoRoute(path: '/target', builder: (_, _) => screen),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: _overrides(),
      child: MaterialApp.router(
        routerConfig: router,
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  if (pushed) {
    router.push('/target');
    await tester.pumpAndSettle();
  }
}

final _screens = <String, Widget>{
  'Pembelian': const PurchaseListScreen(),
  'Stok Opname': const StockOpnameListScreen(),
  'Mutasi Stok': const StockMovementScreen(),
  'Hak Akses': const ManageAccessScreen(),
};

void _expectBack(WidgetTester tester) {
  expect(find.byTooltip('Kembali'), findsOneWidget);
  expect(find.byTooltip('Buka menu'), findsNothing);
}

void _expectMenu(WidgetTester tester) {
  expect(find.byTooltip('Buka menu'), findsOneWidget);
  expect(find.byTooltip('Kembali'), findsNothing);
}

void _expectTabletTopLevel(WidgetTester tester) {
  expect(find.byTooltip('Buka menu'), findsNothing);
  expect(find.byTooltip('Kembali'), findsNothing);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('lima layar: tombol navigasi mengikuti mode', () {
    for (final entry in _screens.entries) {
      testWidgets('${entry.key}: didorong memakai tombol kembali', (
        tester,
      ) async {
        await _pump(
          tester,
          entry.value,
          pushed: true,
          size: const Size(360, 800),
        );
        _expectBack(tester);
      });

      testWidgets('${entry.key}: tingkat atas memakai menu', (tester) async {
        await _pump(
          tester,
          entry.value,
          pushed: false,
          size: const Size(360, 800),
        );
        _expectMenu(tester);
      });
    }
  });

  group('tablet: tombol mengikuti mode', () {
    for (final entry in _screens.entries) {
      testWidgets('${entry.key}: tablet didorong memakai tombol kembali', (
        tester,
      ) async {
        await _pump(
          tester,
          entry.value,
          pushed: true,
          size: const Size(1024, 800),
        );
        _expectBack(tester);
      });

      testWidgets('${entry.key}: tablet tingkat atas tanpa tombol menu/kembali', (
        tester,
      ) async {
        await _pump(
          tester,
          entry.value,
          pushed: false,
          size: const Size(1024, 800),
        );
        _expectTabletTopLevel(tester);
      });
    }
  });

  group('matriks lebar dan skala teks', () {
    const widths = <double>[320, 360, 390];
    const tabletWidths = <double>[600, 840, 1024];
    const scales = <double>[1.0, 1.3, 2.0];

    for (final entry in _screens.entries) {
      testWidgets('${entry.key}: ponsel selalu punya tombol', (tester) async {
        for (final width in widths) {
          for (final scale in scales) {
            await _pump(
              tester,
              entry.value,
              pushed: false,
              size: Size(width, 800),
              textScale: scale,
            );
            _expectMenu(tester);
          }
        }
      });

      testWidgets('${entry.key}: tablet tingkat atas tanpa tombol menu/kembali', (
        tester,
      ) async {
        for (final width in tabletWidths) {
          for (final scale in scales) {
            await _pump(
              tester,
              entry.value,
              pushed: false,
              size: Size(width, 1000),
              textScale: scale,
            );
            _expectTabletTopLevel(tester);
          }
        }
      });
    }

    testWidgets('ponsel lanskap tetap punya tombol', (tester) async {
      await _pump(
        tester,
        const PurchaseListScreen(),
        pushed: false,
        size: const Size(844, 390),
      );
      _expectMenu(tester);
    });
  });

  testWidgets('tingkat atas: tombol menu membuka drawer', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            appBar: AppBar(leading: appBarNavigationLead(context)),
            drawer: const AppDrawerPlaceholder(),
            body: const SizedBox.shrink(),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [currentUserIdProvider.overrideWithValue('user-1')],
        child: MaterialApp.router(
          routerConfig: router,
          theme: AppTheme.lightTheme,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppDrawerPlaceholder), findsNothing);
    await tester.tap(find.byTooltip('Buka menu'));
    await tester.pumpAndSettle();
    expect(find.byType(AppDrawerPlaceholder), findsOneWidget);
  });

  testWidgets('tombol menu punya nama untuk pembaca layar', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final handle = tester.ensureSemantics();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [currentUserIdProvider.overrideWithValue('user-1')],
        child: const MaterialApp(home: Scaffold(body: AppHamburgerButton())),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel('Buka menu'),
      findsWidgets,
      reason: 'Semantics "Buka menu" memberi nama kontrol ikon',
    );
    handle.dispose();
  });

  group('layar anak tetap memakai tombol kembali bawaan', () {
    final children = <String, Widget>{
      'Detail Pembelian': const PurchaseDetailScreen(invoiceId: 'inv-1'),
      'Formulir Pembelian': const PurchaseFormScreen(),
      'Detail Stok Opname': const StockOpnameDetailScreen(sessionId: 'sess-1'),
      'Tinjau Stok Opname': const StockOpnameReviewScreen(sessionId: 'sess-1'),
    };

    for (final entry in children.entries) {
      testWidgets('${entry.key}: masih ada tombol kembali', (tester) async {
        await _pump(tester, entry.value, pushed: true);

        expect(find.byType(BackButton), findsOneWidget);
        expect(find.byTooltip('Buka menu'), findsNothing);
      });
    }
  });
}

/// Drawer minimal; `AppDrawer` asli menarik banyak provider yang tidak perlu
/// di test tombol.
class AppDrawerPlaceholder extends StatelessWidget {
  const AppDrawerPlaceholder({super.key});

  @override
  Widget build(BuildContext context) =>
      const Drawer(child: Center(child: Text('menu')));
}
