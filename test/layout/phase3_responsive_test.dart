import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthState;

import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/models/open_shift_overview.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/cash_shift/repositories/cash_shift_repository.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/features/rekap_kas/models/daily_summary.dart';
import 'package:etoong/features/rekap_kas/providers/rekap_kas_providers.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/financial_report.dart';
import 'package:etoong/models/product.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/models/transaction.dart';
import 'package:etoong/models/transaction_item.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/product_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/providers/report_provider.dart';
import 'package:etoong/providers/saved_order_provider.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:etoong/screens/dashboard/dashboard_screen.dart';
import 'package:etoong/screens/pos/pos_screen.dart';
import 'package:etoong/screens/pos/widgets/cart_panel.dart';
import 'package:etoong/screens/pos/widgets/open_cash_register_popup.dart';
import 'package:etoong/screens/reports/report_screen.dart';
import 'package:etoong/screens/settings/settings_screen.dart';

/// 6 Target Viewports (Mobile & Tablet):
/// 1. 360 x 800 (HP Compact)
/// 2. 390 x 844 (HP Standard)
/// 3. 430 x 932 (HP Large)
/// 4. 600 x 960 (Tablet 7" portrait / mini-tablet)
/// 5. 800 x 1280 (Tablet 10" portrait)
/// 6. 1280 x 800 (Tablet 10" landscape)
const List<Size> _viewports = [
  Size(360, 800),
  Size(390, 844),
  Size(430, 932),
  Size(600, 960),
  Size(800, 1280),
  Size(1280, 800),
];

const List<double> _fontScales = [1.0, 1.3, 1.6];

final List<Product> _fakeProducts = [
  Product(
    id: 'p1',
    name: 'Kopi Susu Gula Aren',
    category: 'Kopi & Minuman',
    price: 18000,
    purchasePrice: 9000,
    currentStock: 15,
    trackStock: true,
    minStock: 10,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  ),
  Product(
    id: 'p2',
    name: 'Croissant Cokelat',
    category: 'Snack & Roti',
    price: 25000,
    purchasePrice: 12000,
    currentStock: 4,
    trackStock: true,
    minStock: 5,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  ),
  Product(
    id: 'p3',
    name: 'Nasi Goreng Spesial',
    category: 'Makanan',
    price: 32000,
    purchasePrice: 16000,
    currentStock: 0,
    trackStock: true,
    minStock: 3,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  ),
];

final List<Transaction> _fakeTransactions = [
  Transaction(
    id: 'tx1',
    invoiceNumber: 'INV-20261104-001',
    totalAmount: 43000,
    paymentMethod: 'Tunai',
    createdAt: DateTime(2026, 11, 4, 9, 30),
    items: [
      TransactionItem(
        id: 'ti1',
        transactionId: 'tx1',
        productId: 'p1',
        productName: 'Kopi Susu Gula Aren',
        productPrice: 18000,
        quantity: 1,
        subtotal: 18000,
      ),
      TransactionItem(
        id: 'ti2',
        transactionId: 'tx1',
        productId: 'p2',
        productName: 'Croissant Cokelat',
        productPrice: 25000,
        quantity: 1,
        subtotal: 25000,
      ),
    ],
  ),
  Transaction(
    id: 'tx2',
    invoiceNumber: 'INV-20261104-002',
    totalAmount: 36000,
    paymentMethod: 'QRIS',
    createdAt: DateTime(2026, 11, 4, 10, 15),
    items: [
      TransactionItem(
        id: 'ti3',
        transactionId: 'tx2',
        productId: 'p1',
        productName: 'Kopi Susu Gula Aren',
        productPrice: 18000,
        quantity: 2,
        subtotal: 36000,
      ),
    ],
  ),
];

/// Fixture laporan memakai DTO server yang sama dengan layar, PDF, dan Excel.
///
/// Angka mengikuti definisi M3: penjualan bersih tanpa pajak, pajak sebagai
/// kewajiban terpisah, dan hasil operasional = penjualan − pengeluaran.
FinancialReport _fakeFinancialReport() {
  final day = DateTime(2026, 11, 4);
  return FinancialReport(
    meta: FinancialReportMeta(
      startDate: day,
      endDate: day,
      timezone: 'Asia/Jakarta',
      scope: ReportScope.store,
      storeIds: const ['st1'],
      storeNames: const ['Cabang Utama'],
      registerId: null,
      shiftId: null,
      paymentMethod: null,
      expensesIncluded: true,
      days: 1,
      generatedAt: day,
    ),
    totals: const FinancialReportTotals(
      netSales: 79000,
      discounts: 0,
      tax: 0,
      grossReceipts: 79000,
      cashReceipts: 43000,
      nonCashReceipts: 36000,
      expenses: 20000,
      operatingResult: 59000,
      transactionCount: 2,
      averageTicket: 39500,
      productSubtotal: 79000,
      productQuantity: 3,
      cashLedgerNet: 43000,
      openingCashTotal: 100000,
    ),
    paymentMethods: const [
      FinancialPaymentMethodRow(
        method: 'Cash',
        count: 1,
        netSales: 43000,
        gross: 43000,
        cashImpact: 43000,
      ),
      FinancialPaymentMethodRow(
        method: 'Transfer',
        count: 1,
        netSales: 36000,
        gross: 36000,
      ),
    ],
    daily: [
      FinancialDailyRow(
        date: day,
        netSales: 79000,
        gross: 79000,
        expenses: 20000,
        operatingResult: 59000,
        transactionCount: 2,
      ),
    ],
    hourly: const [
      FinancialHourlyRow(hour: 9, netSales: 43000, transactionCount: 1),
      FinancialHourlyRow(hour: 10, netSales: 36000, transactionCount: 1),
    ],
    products: const [
      FinancialProductRow(
        productName: 'Kopi Susu Gula Aren',
        quantity: 3,
        revenue: 54000,
      ),
      FinancialProductRow(
        productName: 'Croissant Cokelat',
        quantity: 1,
        revenue: 25000,
      ),
    ],
    expenses: [
      FinancialExpenseRow(
        id: 'ex1',
        date: day,
        categoryName: 'Bahan Baku',
        categoryIcon: '📦',
        description: 'Susu UHT',
        amount: 20000,
        createdAt: day,
      ),
    ],
  );
}

class _FakeActiveShiftNotifier extends ActiveShiftNotifier {
  _FakeActiveShiftNotifier({this.open = true});

  final bool open;

  @override
  Future<CashShift?> build() async => !open
      ? null
      : CashShift(
          id: 'sh1',
          storeId: 'st1',
          registerId: _posRegister.id,
          openedBy: 'kasir-a',
          shiftNumber: 'Shift 1',
          status: 'open',
          openingCash: 100000,
          cashSales: 43000,
          nonCashSales: 36000,
          cashInTotal: 0,
          cashOutTotal: 0,
          transactionCount: 2,
          openedAt: DateTime(2026, 11, 4, 8, 0),
        );
}

const _posRegister = Register(
  id: 'laci-st1',
  storeId: 'st1',
  code: 'REG-01',
  name: 'Laci Utama',
  isActive: true,
);

class _PosRegisterNotifier extends SelectedRegisterNotifier {
  _PosRegisterNotifier(this.value);
  final Register? value;
  @override
  Future<Register?> build() async => value;
}

class _FakeAccessNotifier extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: StoreRole.owner,
    permissions: {
      Perm.storeSettings,
      Perm.storeTax,
      Perm.posSell,
      Perm.inventoryView,
      Perm.staffManage,
      Perm.shiftOpen,
      Perm.shiftClose,
      Perm.shiftCashMovement,
      Perm.shiftManage,
      Perm.reportsView,
      Perm.attendanceView,
      Perm.attendanceManage,
      Perm.attendanceClock,
      Perm.attendanceReport,
    },
  );
}

class _FakeProductsNotifier extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => _fakeProducts;
}

class _FakeSavedOrdersNotifier extends SavedOrderNotifier {
  @override
  List<SavedOrder> build() => [
    SavedOrder(
      id: 'so-1',
      tableName: 'Meja 05',
      items: [CartItem(product: _fakeProducts[0], quantity: 2)],
      totalAmount: 36000,
      createdAt: DateTime(2026, 11, 4, 10, 0),
      version: 1,
    ),
  ];
}

class _FakeSettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState.initial().copyWith(
    printerName: 'Printer Kasir',
    printerMacAddress: '00:11:22:33:44:55',
    isLoaded: true,
  );
}

class _OpenShiftsRepository extends CashShiftRepository {
  int loads = 0;

  @override
  Future<List<OpenShiftOverview>> fetchOpenShifts(
    List<String>? storeIds,
  ) async {
    loads++;
    return [
      OpenShiftOverview.fromJson({
        'store_id': 'st1',
        'store_name': 'Cabang Utama',
        'register_name': 'Laci depan',
        'shift_id': 'shift-1',
        'opener_name': 'Pembuka uji',
        'opened_at': '2026-12-04T16:59:00Z',
        'is_stale': true,
      }),
    ];
  }
}

Future<void> _pumpWidgetWithViewport({
  required WidgetTester tester,
  required Widget widget,
  required Size size,
  required double fontScale,
  bool? hasRegisters,
  bool registerOpen = true,
  String posUser = 'kasir-a',
  bool? canClose,
  _OpenShiftsRepository? openShifts,
  String profileName = 'Ahmad Kasir',
  OwnerWorkspace workspace = OwnerWorkspace.pusat,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final reportData = _fakeFinancialReport();

  await tester.pumpWidget(
    ProviderScope(
      key: ValueKey(workspace),
      overrides: [
        currentUserProvider.overrideWithValue(null),
        currentUserIdProvider.overrideWithValue(
          hasRegisters == null && openShifts == null ? null : posUser,
        ),
        if (openShifts != null || hasRegisters != null)
          isOfflineProvider.overrideWithValue(false),
        if (openShifts != null) ...[
          cashierModeProvider.overrideWithValue(false),
          cashShiftRepositoryProvider.overrideWithValue(openShifts),
        ],
        authStateProvider.overrideWith(
          (ref) => const Stream<AuthState>.empty(),
        ),
        productsProvider.overrideWith(_FakeProductsNotifier.new),
        settingsProvider.overrideWith(_FakeSettingsNotifier.new),
        savedOrdersProvider.overrideWith(_FakeSavedOrdersNotifier.new),
        activeShiftProvider.overrideWith(
          () => _FakeActiveShiftNotifier(open: registerOpen),
        ),
        if (hasRegisters != null) ...[
          authorizedRegistersProvider.overrideWith(
            (_) async => [if (hasRegisters) _posRegister],
          ),
          selectedRegisterProvider.overrideWith(
            () => _PosRegisterNotifier(hasRegisters ? _posRegister : null),
          ),
        ],
        if (canClose != null)
          canProvider(Perm.shiftClose).overrideWithValue(canClose),
        storeAccessProvider.overrideWith(_FakeAccessNotifier.new),
        workspaceProvider.overrideWith(() => WorkspaceNotifier(workspace)),
        profileProvider.overrideWith(
          (ref) async => Profile(
            id: 'u1',
            fullName: profileName,
            email: 'ahmad@etoong.com',
            createdAt: DateTime(2026, 1, 1),
          ),
        ),
        dailySalesProvider.overrideWith(
          (ref) async => [
            {'date': '2026-10-29', 'total': 250000},
            {'date': '2026-10-30', 'total': 310000},
            {'date': '2026-10-31', 'total': 180000},
            {'date': '2026-11-01', 'total': 420000},
            {'date': '2026-11-02', 'total': 390000},
            {'date': '2026-11-03', 'total': 480000},
            {'date': '2026-11-04', 'total': 79000},
          ],
        ),
        recentTransactionsProvider.overrideWith(
          (ref) async => _fakeTransactions,
        ),
        todayTotalSalesProvider.overrideWith((ref) => 79000),
        todayStatsProvider.overrideWith(
          (ref) async => {'count': 2, 'total': 79000},
        ),
        todaySummaryProvider.overrideWithValue(
          AsyncValue.data(
            DailySummary(
              date: DateTime(2026, 11, 4),
              totalIncome: 79000,
              totalDiscount: 0,
              totalTax: 0,
              grossIncome: 79000,
              totalExpenses: 20000,
              netProfit: 59000,
              transactionCount: 2,
              expenses: [],
            ),
          ),
        ),
        reportDataProvider.overrideWith((ref) async => reportData),
        reportTransactionsProvider.overrideWith(
          (ref) async => _fakeTransactions,
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(
          fontFamily: 'Inter',
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F172A)),
        ),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(fontScale),
          ),
          child: widget,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID', null);
  });

  group('P3-07 Viewport & Responsive QA: DashboardScreen', () {
    for (final size in _viewports) {
      for (final fontScale in _fontScales) {
        testWidgets(
          'DashboardScreen ${size.width.toInt()}x${size.height.toInt()} at scale $fontScale fits without overflow',
          (tester) async {
            await _pumpWidgetWithViewport(
              tester: tester,
              widget: const DashboardScreen(),
              size: size,
              fontScale: fontScale,
              hasRegisters: true,
              openShifts: _OpenShiftsRepository(),
            );

            expect(tester.takeException(), isNull);

            // Verifies specific adaptive layout requirements
            if (size.width >= 600) {
              // Tablet Header rendered
              expect(find.textContaining('Kasir terbuka'), findsWidgets);
              expect(find.textContaining('Ahmad Kasir'), findsOneWidget);
              expect(find.text('—'), findsWidgets);
              expect(find.textContaining('143.000'), findsNothing);
              expect(find.text('Batas Minimum: 5 pcs'), findsOneWidget);
              if (size.width >= 800) {
                expect(find.text('Printer Kasir Siap'), findsNothing);
                if (fontScale == 1.0) {
                  expect(find.text('Printer Kasir Tersimpan'), findsOneWidget);
                }
              }
            } else {
              // Mobile Header rendered
              expect(find.text('ETOONG'), findsOneWidget);
            }
          },
        );
      }
    }
  });

  for (final size in [const Size(360, 800), const Size(1024, 720)]) {
    testWidgets(
      'Dashboard $size merender laci dan tarik-segarkan memuat ulang',
      (tester) async {
        final repository = _OpenShiftsRepository();
        await _pumpWidgetWithViewport(
          tester: tester,
          widget: const DashboardScreen(),
          size: size,
          fontScale: 2,
          openShifts: repository,
          profileName: '',
        );
        expect(find.text('Laci terbuka'), findsOneWidget);
        expect(find.text('Dibuka sebelum hari ini'), findsOneWidget);
        expect(
          find.textContaining(RegExp(r'^Selamat (Pagi|Siang|Sore|Malam)$')),
          findsOneWidget,
        );
        expect(repository.loads, 1);
        await tester.drag(find.byType(RefreshIndicator), const Offset(0, 400));
        await tester.pumpAndSettle();
        expect(repository.loads, 2);
        expect(tester.takeException(), isNull);
      },
    );
  }

  group('P3-07 Viewport & Responsive QA: PosScreen (Adaptive Layout)', () {
    for (final canClose in [true, false]) {
      testWidgets(
        'POS laci orang lain menawarkan tutup sesuai izin $canClose',
        (tester) async {
          await _pumpWidgetWithViewport(
            tester: tester,
            widget: const PosScreen(),
            size: const Size(390, 844),
            fontScale: 1,
            hasRegisters: true,
            posUser: 'kasir-b',
            canClose: canClose,
          );
          final popup = find.byType(OccupiedCashRegisterDialog);
          expect(popup, findsOneWidget);
          expect(find.byType(OpenCashRegisterPopup), findsNothing);
          expect(find.byType(CartPanel), findsNothing);
          expect(
            find.descendant(of: popup, matching: find.text('Tutup Kasir')),
            canClose ? findsOneWidget : findsNothing,
          );
          expect(
            find.descendant(
              of: popup,
              matching: find.textContaining(
                'Minta Kasir, Manajer, atau Pemilik',
              ),
            ),
            canClose ? findsNothing : findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
    for (final (hasRegisters, registerOpen, popup) in [
      (true, true, false),
      (true, false, true),
      (false, false, false),
    ]) {
      testWidgets(
        'POS: ada laci=$hasRegisters, sudah dibuka Kasir A=$registerOpen',
        (tester) async {
          await _pumpWidgetWithViewport(
            tester: tester,
            widget: const PosScreen(),
            size: const Size(390, 844),
            fontScale: 1.0,
            hasRegisters: hasRegisters,
            registerOpen: registerOpen,
          );
          expect(
            find.byType(OpenCashRegisterPopup),
            popup ? findsOneWidget : findsNothing,
          );
          if (popup) {
            await tester.tap(find.text('Nanti'));
            await tester.pumpAndSettle();
            expect(find.byType(OpenCashRegisterPopup), findsNothing);
          }
          expect(find.byType(PosScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
    for (final size in _viewports) {
      testWidgets(
        'PosScreen ${size.width.toInt()}x${size.height.toInt()} adapts cart layout cleanly',
        (tester) async {
          await _pumpWidgetWithViewport(
            tester: tester,
            widget: const PosScreen(),
            size: size,
            fontScale: 1.0,
          );

          expect(tester.takeException(), isNull);

          if (size.width >= 720) {
            // Tablet landscape/wide portrait: side-by-side CartPanel
            expect(find.byType(CartPanel), findsOneWidget);
          } else {
            // Mobile (360-430) and 600 mini-tablet: single column catalog with floating cart fallback
            expect(find.byType(CartPanel), findsNothing);
          }
        },
      );
    }
  });

  group(
    'P3-07 Viewport & Responsive QA: SettingsScreen (RBAC & Feature Flags)',
    () {
      for (final size in _viewports) {
        testWidgets(
          'SettingsScreen ${size.width.toInt()}x${size.height.toInt()} shows honest locks and RBAC team access',
          (tester) async {
            await _pumpWidgetWithViewport(
              tester: tester,
              widget: const SettingsScreen(),
              size: size,
              fontScale: 1.0,
            );

            expect(tester.takeException(), isNull);

            expect(find.text('Karyawan'), findsOneWidget);
            expect(find.text('Perangkat & kode pasang'), findsOneWidget);
            expect(find.text('Akun Email'), findsNothing);
            expect(find.text('Rekening Transfer'), findsNothing);
            expect(find.text('Presensi Karyawan'), findsNothing);

            await _pumpWidgetWithViewport(
              tester: tester,
              widget: const SettingsScreen(),
              size: size,
              fontScale: 1.0,
              workspace: OwnerWorkspace.outlet,
            );

            expect(tester.takeException(), isNull);

            // Modul presensi aktif; tidak ada lagi badge "Terkunci".
            expect(find.text('Presensi Karyawan'), findsOneWidget);
            expect(find.text('Terkunci'), findsNothing);

            // Tile pengaturan outlet yang benar-benar berfungsi.
            expect(find.text('Rekening Transfer'), findsOneWidget);
            expect(find.text('Format Struk'), findsOneWidget);
            expect(find.text('Karyawan'), findsNothing);

            // Konfigurasi tersimpan bukan bukti koneksi Bluetooth aktif.
            expect(find.text('Tersimpan'), findsOneWidget);
            expect(find.text('Tersimpan (Siap)'), findsNothing);
          },
        );
      }
    },
  );

  group('P3-07 Viewport & Responsive QA: ReportScreen', () {
    for (final size in _viewports) {
      testWidgets(
        'ReportScreen ${size.width.toInt()}x${size.height.toInt()} renders without overflow',
        (tester) async {
          await _pumpWidgetWithViewport(
            tester: tester,
            widget: const ReportScreen(),
            size: size,
            fontScale: 1.0,
          );

          expect(tester.takeException(), isNull);
          expect(find.text('Laporan'), findsOneWidget);
          expect(find.text('Unduh PDF'), findsOneWidget);
        },
      );
    }
  });
}
