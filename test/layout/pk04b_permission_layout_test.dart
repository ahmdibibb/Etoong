import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/cash_shift/screens/cash_shift_screen.dart';
import 'package:etoong/features/rekap_kas/models/daily_expense.dart';
import 'package:etoong/features/rekap_kas/models/daily_summary.dart';
import 'package:etoong/features/rekap_kas/providers/rekap_kas_providers.dart';
import 'package:etoong/features/rekap_kas/repositories/rekap_kas_repository.dart';
import 'package:etoong/features/rekap_kas/screens/rekap_kas_screen.dart';
import 'package:etoong/features/rbac/screens/manage_access_screen.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/branch_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/widgets/permission_gate_screen.dart';
import 'package:etoong/screens/products/product_form_screen.dart';
import 'package:etoong/screens/settings/settings_screen.dart';
import 'package:etoong/utils/date_range.dart';
import 'package:etoong/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Dua ukuran wajib PK-04b: ponsel sempit dan tablet lanskap.
const _viewports = [Size(360, 800), Size(1280, 800)];

/// Skala teks wajib PK-04b: normal dan aksesibilitas maksimum.
const _scales = [1.0, 2.0];

class _AccessNotifier extends StoreAccessNotifier {
  _AccessNotifier(this.role, this.permissions);

  final String role;
  final Set<String> permissions;

  @override
  Future<StoreAccess> build() async =>
      StoreAccess(role: role, permissions: permissions);
}

class _BranchesNotifier extends BranchesNotifier {
  @override
  Future<List<Branch>> build() async => const [
    Branch(
      id: 'store-a',
      organizationId: 'org-a',
      organizationName: 'Usaha Keluarga',
      name: 'Cabang Utama Jalan Merdeka Nomor 123',
      businessType: 'retail_store',
      inventoryEnabled: true,
      isActive: true,
      role: StoreRole.owner,
      isCurrent: true,
      canManage: true,
    ),
  ];
}

class _CartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class _SettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    storeId: 'store-a',
    storeName: 'Cabang Utama Jalan Merdeka Nomor 123',
    isLoaded: true,
  );
}

class _RegistersNotifier extends RegisterManagementNotifier {
  @override
  Future<List<Register>> build() async => const [];
}

class _ProductsNotifier extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => [
    Product(
      id: 'product-1',
      name: 'Kopi Susu Gula Aren Spesial dengan Topping Cokelat dan Keju',
      category: 'Minuman',
      price: 15000,
      currentStock: 8,
      trackStock: true,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 2),
    ),
  ];
}

class _MembersNotifier extends StoreMembersNotifier {
  @override
  Future<List<StoreMember>> build() async => [
    _member('owner', StoreRole.owner),
    _member('manager', StoreRole.manager),
    _member('cashier', StoreRole.cashier),
    _member('me-manager', StoreRole.manager),
  ];
}

StoreMember _member(String userId, String role) => StoreMember(
  storeId: 'store-a',
  userId: userId,
  role: role,
  isActive: true,
  createdAt: DateTime.utc(2026, 1, 1),
  fullName: userId,
  email: '$userId@example.com',
);

class _EmptyActiveShift extends ActiveShiftNotifier {
  @override
  Future<CashShift?> build() async => null;
}

class _EmptyShiftHistory extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => const [];
}

class _FakeRekapRepository implements RekapKasRepository {
  _FakeRekapRepository(this.summary);

  final DailySummary summary;

  @override
  Future<DailySummary> getDailySummary(DateTime date) async => summary;

  @override
  Future<List<DailyExpense>> getExpensesByDate(DateTime date) async =>
      summary.expenses;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DailySummary _summary() {
  final today = DateRange.nowJakarta();
  return DailySummary(
    date: today,
    totalIncome: 500000,
    totalDiscount: 0,
    totalTax: 0,
    grossIncome: 500000,
    totalExpenses: 75000,
    netProfit: 425000,
    transactionCount: 4,
    drawerExpenses: 75000,
    nonDrawerExpenses: 0,
    cashRemaining: 425000,
    expenses: [
      DailyExpense(
        id: 'exp-1',
        expenseDate: today,
        categoryId: 'cat-1',
        categoryName: 'Belanja Bahan Baku dan Perlengkapan Harian',
        amount: 75000,
        description: 'Sayur pagi untuk dapur cabang utama',
        createdAt: today,
      ),
    ],
  );
}

List<Override> _commonOverrides({
  required String role,
  required Set<String> permissions,
  String? currentUserId,
  List<Override> extra = const [],
}) => [
  currentUserProvider.overrideWithValue(null),
  currentUserIdProvider.overrideWithValue(currentUserId),
  branchesProvider.overrideWith(_BranchesNotifier.new),
  cartProvider.overrideWith(_CartNotifier.new),
  settingsProvider.overrideWith(_SettingsNotifier.new),
  storeAccessProvider.overrideWith(() => _AccessNotifier(role, permissions)),
  registerManagementProvider.overrideWith(_RegistersNotifier.new),
  profileProvider.overrideWith(
    (ref) async => Profile(
      id: 'user-a',
      fullName: 'Pengguna Uji',
      email: 'user@example.com',
      storeId: 'store-a',
      createdAt: DateTime.utc(2026, 1, 1),
    ),
  ),
  ...extra,
];

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  required Size size,
  required double scale,
  required List<Override> overrides,
  bool wrapInScaffold = true,
  Future<void> Function(ProviderContainer container)? preload,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: overrides,
    retry: (_, _) => null,
  );
  addTearDown(container.dispose);
  if (preload != null) await preload(container);

  // GoRouter dipakai supaya widget yang memakai `context.go`/`context.pop`
  // (drawer, rail, formulir produk) berperilaku sama seperti di aplikasi.
  final router = GoRouter(
    initialLocation: '/screen',
    routes: [
      GoRoute(
        path: '/screen',
        builder: (_, _) => wrapInScaffold ? Scaffold(body: screen) : screen,
      ),
      GoRoute(
        path: '/dashboard',
        builder: (_, _) => const Scaffold(body: Text('Beranda')),
      ),
      GoRoute(
        path: '/products',
        builder: (_, _) => const Scaffold(body: Text('Daftar Produk')),
      ),
      GoRoute(
        path: '/settings',
        builder: (_, _) => const Scaffold(body: Text('Pengaturan')),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Tidak boleh ada overflow maupun exception framework yang lolos.
void _expectNoOverflow(WidgetTester tester) {
  expect(tester.takeException(), isNull);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID', null);
  });

  for (final size in _viewports) {
    for (final scale in _scales) {
      final label = '${size.width.toInt()}x${size.height.toInt()} skala $scale';

      testWidgets('drawer Kasir tanpa tujuan terlarang — $label', (
        tester,
      ) async {
        await _pump(
          tester,
          const AppDrawer(currentRoute: '/dashboard'),
          size: size,
          scale: scale,
          overrides: _commonOverrides(
            role: StoreRole.cashier,
            permissions: {
              Perm.posSell,
              Perm.inventoryView,
              Perm.expensesRecord,
              Perm.attendanceView,
              Perm.attendanceClock,
            },
          ),
        );

        _expectNoOverflow(tester);
        expect(find.text('Laporan'), findsNothing);
        expect(find.text('Pembelian'), findsNothing);
        await tester.scrollUntilVisible(
          find.text('Keluar Kasir'),
          180,
          scrollable: find
              .descendant(
                of: find.byType(AppDrawer),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.text('Keluar Kasir'), findsOneWidget);
      });

      testWidgets('drawer Owner memuat tujuan pengelolaan — $label', (
        tester,
      ) async {
        await _pump(
          tester,
          const AppDrawer(currentRoute: '/dashboard'),
          size: size,
          scale: scale,
          overrides: _commonOverrides(
            role: StoreRole.owner,
            permissions: Perm.rolePermissions[StoreRole.owner]!.toSet(),
          ),
        );

        _expectNoOverflow(tester);
        expect(find.text('Beranda'), findsOneWidget);
        // Daftar drawer bisa digulir; tujuan pengelolaan tetap ada di katalog.
        await tester.scrollUntilVisible(
          find.text('Laporan'),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Laporan'), findsOneWidget);
      });

      testWidgets('layar izin gagal dimuat tetap terbaca — $label', (
        tester,
      ) async {
        await _pump(
          tester,
          PermissionGateScreen.error(onRetry: () {}),
          size: size,
          scale: scale,
          overrides: _commonOverrides(
            role: StoreRole.cashier,
            permissions: const {},
          ),
          wrapInScaffold: false,
        );

        _expectNoOverflow(tester);
        expect(find.text('Coba lagi'), findsOneWidget);
        expect(
          find.textContaining('Izin akses belum dapat dimuat'),
          findsOneWidget,
        );
      });

      testWidgets('Settings Kasir hanya memuat bagian yang berhak — $label', (
        tester,
      ) async {
        await _pump(
          tester,
          const SettingsScreen(),
          size: size,
          scale: scale,
          overrides: _commonOverrides(
            role: StoreRole.cashier,
            permissions: {
              Perm.posSell,
              Perm.shiftOpen,
              Perm.shiftClose,
              Perm.shiftCashMovement,
            },
          ),
          wrapInScaffold: false,
        );

        _expectNoOverflow(tester);
        expect(find.text('Profil Toko'), findsNothing);
        expect(find.text('Akun Email'), findsNothing);
        expect(find.text('Ganti PIN'), findsOneWidget);
      });

      testWidgets('harga produk read-only tetap terbaca — $label', (
        tester,
      ) async {
        await _pump(
          tester,
          const ProductFormScreen(productId: 'product-1'),
          size: size,
          scale: scale,
          overrides: _commonOverrides(
            role: StoreRole.warehouse,
            permissions: {
              Perm.productsManage,
              Perm.inventoryView,
              Perm.inventoryAdjust,
            },
            extra: [productsProvider.overrideWith(_ProductsNotifier.new)],
          ),
          wrapInScaffold: false,
          preload: (container) async {
            // Formulir membaca `productsProvider.value` di initState.
            await container.read(productsProvider.future);
            await container.read(storeAccessProvider.future);
          },
        );

        _expectNoOverflow(tester);
        expect(
          find.textContaining('Perubahan harga jual memerlukan izin khusus'),
          findsOneWidget,
        );
        expect(find.text('HAPUS PRODUK'), findsNothing);
      });

      testWidgets('Rekap Kas ringkas Kasir tanpa kontrol penuh — $label', (
        tester,
      ) async {
        await _pump(
          tester,
          const RekapKasScreen(),
          size: size,
          scale: scale,
          overrides: _commonOverrides(
            role: StoreRole.cashier,
            permissions: {Perm.expensesRecord},
            extra: [
              rekapKasRepositoryProvider.overrideWithValue(
                _FakeRekapRepository(_summary()),
              ),
            ],
          ),
          wrapInScaffold: false,
        );

        _expectNoOverflow(tester);
        expect(find.text('Pengeluaran Saya Hari Ini'), findsOneWidget);
        expect(find.text('Catat Pengeluaran'), findsOneWidget);
        expect(find.byTooltip('Kelola Kategori'), findsNothing);
        expect(find.byTooltip('Riwayat Harian'), findsNothing);
      });

      testWidgets(
        'Akun Email Manajer: alasan baris terkunci terbaca — $label',
        (tester) async {
          await _pump(
            tester,
            const ManageAccessScreen(),
            size: size,
            scale: scale,
            overrides: _commonOverrides(
              role: StoreRole.manager,
              permissions: {Perm.staffManage},
              currentUserId: 'me-manager',
              extra: [storeMembersProvider.overrideWith(_MembersNotifier.new)],
            ),
            wrapInScaffold: false,
          );

          _expectNoOverflow(tester);
          await tester.scrollUntilVisible(
            find.text('Anda tidak dapat mengubah akses sendiri.'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(
            find.text('Hanya Pemilik yang dapat mengubah Manajer.'),
            findsOneWidget,
          );
          expect(
            find.text('Anda tidak dapat mengubah akses sendiri.'),
            findsOneWidget,
          );
        },
      );
    }
  }

  testWidgets('shift Kasir dengan akses kosong tidak menawarkan aksi tulis', (
    tester,
  ) async {
    await _pump(
      tester,
      const CashShiftScreen(),
      size: const Size(360, 800),
      scale: 2.0,
      overrides: _commonOverrides(
        role: StoreRole.cashier,
        permissions: const {},
        extra: [
          activeShiftProvider.overrideWith(_EmptyActiveShift.new),
          shiftHistoryProvider.overrideWith(_EmptyShiftHistory.new),
        ],
      ),
      wrapInScaffold: false,
    );

    _expectNoOverflow(tester);
    expect(find.text('Tutup shift'), findsNothing);
    expect(find.text('Tutup paksa'), findsNothing);
  });
}
