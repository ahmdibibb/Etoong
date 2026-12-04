import 'package:etoong/config/app_theme.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/rekap_kas/models/daily_expense.dart';
import 'package:etoong/features/rekap_kas/models/daily_summary.dart';
import 'package:etoong/features/rekap_kas/models/expense_category.dart';
import 'package:etoong/features/rekap_kas/providers/rekap_kas_providers.dart';
import 'package:etoong/features/rekap_kas/repositories/rekap_kas_repository.dart';
import 'package:etoong/features/rekap_kas/screens/add_expense_screen.dart';
import 'package:etoong/features/rekap_kas/screens/rekap_kas_screen.dart';
import 'package:etoong/features/rekap_kas/widgets/rekap_kas_date_nav_bar.dart';
import 'package:etoong/features/rekap_kas/widgets/rekap_kas_empty_expenses.dart';
import 'package:etoong/features/rekap_kas/widgets/rekap_kas_expense_summary_card.dart';
import 'package:etoong/features/rekap_kas/widgets/rekap_kas_expense_tile.dart';
import 'package:etoong/features/rekap_kas/widgets/rekap_kas_open_register_hint.dart';
import 'package:etoong/models/cart_item.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/cart_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/screens/pos/widgets/open_cash_register_popup.dart';
import 'package:etoong/utils/date_range.dart';
import 'package:etoong/widgets/app_badge.dart';
import 'package:etoong/widgets/app_kpi_strip.dart';
import 'package:etoong/widgets/app_page.dart';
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

class _EmptyCartNotifier extends CartNotifier {
  @override
  List<CartItem> build() => const [];
}

class _FakeRekapRepo implements RekapKasRepository {
  _FakeRekapRepo(this.summary);

  final DailySummary summary;

  @override
  Future<DailySummary> getDailySummary(DateTime date) async => summary;

  @override
  Future<List<DailyExpense>> getExpensesByDate(DateTime date) async =>
      summary.expenses;

  @override
  Future<List<ExpenseCategory>> getCategories({
    bool activeOnly = true,
  }) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Register _testRegister() => const Register(
  id: 'reg-1',
  storeId: 'store-1',
  code: 'K01',
  name: 'Kasir Utama',
  isActive: true,
);

DailySummary _buildSummary({required List<DailyExpense> expenses}) {
  final today = DateRange.nowJakarta();
  var drawer = 0;
  var nonDrawer = 0;
  for (final e in expenses) {
    if (e.isDrawerFund) {
      drawer += e.amount;
    } else {
      nonDrawer += e.amount;
    }
  }
  return DailySummary(
    date: today,
    totalIncome: 500000,
    grossIncome: 500000,
    totalExpenses: drawer + nonDrawer,
    netProfit: 500000 - drawer - nonDrawer,
    transactionCount: 5,
    drawerExpenses: drawer,
    nonDrawerExpenses: nonDrawer,
    cashRemaining: 500000 - drawer,
    expenses: expenses,
  );
}

List<DailyExpense> _twoExpenses() {
  final today = DateRange.nowJakarta();
  return [
    DailyExpense(
      id: 'exp-1',
      expenseDate: today,
      categoryId: 'cat-1',
      categoryName: 'Belanja Bahan',
      categoryIcon: '🥬',
      amount: 75000,
      description: 'Sayur pagi',
      createdAt: DateTime(today.year, today.month, today.day, 9, 15),
      fundSource: 'drawer',
      fundSourceNote: 'Kas depan',
    ),
    DailyExpense(
      id: 'exp-2',
      expenseDate: today,
      categoryId: 'cat-2',
      categoryName: 'Listrik & Air',
      categoryIcon: '⚡',
      amount: 120000,
      description: 'Token listrik',
      createdAt: DateTime(today.year, today.month, today.day, 10, 45),
      fundSource: 'non_drawer',
      fundSourceNote: 'Transfer BCA',
    ),
  ];
}

Future<void> _pumpRekap(
  WidgetTester tester, {
  required Size size,
  double textScale = 1.0,
  List<DailyExpense>? expenses,
  CashRegisterStatus? registerStatus,
  String role = StoreRole.owner,
  Set<String> permissions = const {
    Perm.reportsView,
    Perm.expensesRecord,
    Perm.expensesManage,
    Perm.shiftOpen,
  },
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final summary = _buildSummary(expenses: expenses ?? _twoExpenses());
  final status =
      registerStatus ??
      CashRegisterStatus(CashRegisterMode.closed, register: _testRegister());

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        currentUserProvider.overrideWithValue(null),
        currentUserIdProvider.overrideWithValue(null),
        isOfflineProvider.overrideWithValue(false),
        cartProvider.overrideWith(_EmptyCartNotifier.new),
        rekapKasRepositoryProvider.overrideWithValue(_FakeRekapRepo(summary)),
        cashRegisterStatusProvider.overrideWithValue(status),
        storeAccessProvider.overrideWith(
          () => _AccessNotifier(role, permissions),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const RekapKasScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpAddExpense(
  WidgetTester tester, {
  required Size size,
  CashRegisterStatus? registerStatus,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final status =
      registerStatus ??
      CashRegisterStatus(CashRegisterMode.closed, register: _testRegister());

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        currentUserProvider.overrideWithValue(null),
        currentUserIdProvider.overrideWithValue(null),
        isOfflineProvider.overrideWithValue(false),
        rekapKasRepositoryProvider.overrideWithValue(
          _FakeRekapRepo(_buildSummary(expenses: const [])),
        ),
        cashRegisterStatusProvider.overrideWithValue(status),
        storeAccessProvider.overrideWith(
          () => _AccessNotifier(StoreRole.owner, const {
            Perm.reportsView,
            Perm.expensesRecord,
            Perm.expensesManage,
            Perm.shiftOpen,
          }),
        ),
      ],
      child: MaterialApp(theme: AppTheme.lightTheme, home: const AddExpenseScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _addExpenseButtonTextFinder() => find.byWidgetPredicate((widget) {
  if (widget is! Text) return false;
  final data = widget.data;
  if (data == null) return false;
  return data == 'Catat' || RegExp(r'^Catat Pengeluaran').hasMatch(data);
});

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('DS-3c 3c-1 & 3c-2 AppPage + AppKpiStrip', () {
    for (final size in [const Size(360, 800), const Size(1280, 800)]) {
      testWidgets(
        'RekapKasScreen memakai AppPage dan AppKpiStrip terang pada $size',
        (tester) async {
          await _pumpRekap(tester, size: size);

          expect(tester.takeException(), isNull);
          expect(find.byType(AppPage), findsOneWidget);
          expect(find.text('Rekap Kas'), findsOneWidget);
          expect(find.byType(AppKpiStrip), findsOneWidget);
          expect(find.text('TOTAL PENGELUARAN'), findsOneWidget);
          expect(
            find.descendant(
              of: find.byType(AppKpiStrip),
              matching: find.text('Uang laci'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byType(AppKpiStrip),
              matching: find.text('Di luar laci'),
            ),
            findsOneWidget,
          );
          if (size.width < 600) {
            await tester.scrollUntilVisible(
              find.text('Listrik & Air'),
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();
          }
          expect(
            find.descendant(
              of: find.byType(RekapKasExpenseTile),
              matching: find.text('Uang laci'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byType(RekapKasExpenseTile),
              matching: find.text('Di luar laci'),
            ),
            findsOneWidget,
          );

          // Pastikan kartu summary tidak memakai warna gelap lama #0F172A.
          final darkContainers = find.descendant(
            of: find.byType(RekapKasExpenseSummaryCard),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).color ==
                      const Color(0xFF0F172A),
            ),
          );
          expect(darkContainers, findsNothing);

          for (final tip in [
            'Kelola Kategori',
            'Riwayat Harian',
            'Muat ulang',
          ]) {
            final btn = find.byTooltip(tip);
            expect(btn, findsOneWidget);
            final box = tester.getSize(btn);
            expect(box.width, greaterThanOrEqualTo(48));
            expect(box.height, greaterThanOrEqualTo(48));
          }
        },
      );
    }

    testWidgets('mode ringkas Kasir memakai AppPage dan onRefresh', (
      tester,
    ) async {
      await _pumpRekap(
        tester,
        size: const Size(393, 851),
        role: StoreRole.cashier,
        permissions: const {Perm.expensesRecord},
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(AppPage), findsOneWidget);
      expect(find.text('Pengeluaran Saya Hari Ini'), findsOneWidget);
      expect(find.byTooltip('Muat ulang'), findsOneWidget);
      expect(_addExpenseButtonTextFinder(), findsOneWidget);
    });
  });

  group('DS-3c 3c-3 CTA tunggal Catat Pengeluaran*', () {
    for (final size in [
      const Size(360, 800),
      const Size(393, 851),
      const Size(1024, 720),
      const Size(1280, 800),
    ]) {
      for (final isEmpty in [false, true]) {
        testWidgets(
          'tepat satu CTA terlihat di ${size.width.toInt()}x${size.height.toInt()} '
          'empty=$isEmpty',
          (tester) async {
            await _pumpRekap(
              tester,
              size: size,
              expenses: isEmpty ? const [] : _twoExpenses(),
            );

            expect(tester.takeException(), isNull);
            final ctaFinder = _addExpenseButtonTextFinder();
            expect(ctaFinder, findsOneWidget);

            final isTablet = size.width >= 600;
            if (isTablet) {
              // CTA di tablet berada di header (di atas strip tanggal).
              final ctaY = tester.getTopLeft(ctaFinder).dy;
              final navY = tester
                  .getTopLeft(find.byType(RekapKasDateNavBar))
                  .dy;
              expect(ctaY, lessThan(navY));
              if (isEmpty) {
                expect(
                  find.descendant(
                    of: find.byType(RekapKasEmptyExpenses),
                    matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
                  ),
                  findsNothing,
                );
              }
            } else {
              // CTA di HP tidak di header; saat kosong tampil di empty state.
              final navBottom = tester
                  .getBottomLeft(find.byType(RekapKasDateNavBar))
                  .dy;
              final ctaY = tester.getTopLeft(ctaFinder).dy;
              expect(ctaY, greaterThan(navBottom));
              if (isEmpty) {
                expect(
                  find.descendant(
                    of: find.byType(RekapKasEmptyExpenses),
                    matching: ctaFinder,
                  ),
                  findsOneWidget,
                );
              }
            }

            final button = find.ancestor(
              of: ctaFinder,
              matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
            );
            expect(button, findsOneWidget);
            expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
          },
        );
      }
    }
  });

  group('DS-3c 3c-4 & 3c-5 Banner Buka Kasir & nol celah kosong', () {
    for (final size in [const Size(1024, 720), const Size(1280, 800)]) {
      testWidgets(
        'tablet: banner warningSurface + OutlinedButton Buka Kasir tanpa celah kosong di $size',
        (tester) async {
          await _pumpRekap(tester, size: size);

          final hintFinder = find.byType(RekapKasOpenRegisterHint);
          expect(hintFinder, findsOneWidget);

          final bannerBox = find.descendant(
            of: hintFinder,
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).color ==
                      AppColors.warningSurface,
            ),
          );
          expect(bannerBox, findsOneWidget);

          final msgFinder = find.text(
            'Buka kasir dulu sebelum mencatat pengeluaran.',
          );
          expect(msgFinder, findsOneWidget);
          final msgWidget = tester.widget<Text>(msgFinder);
          expect(msgWidget.style?.color, AppColors.onWarningSurface);

          final btnFinder = find.widgetWithText(OutlinedButton, 'Buka Kasir');
          expect(btnFinder, findsOneWidget);
          expect(tester.getSize(btnFinder).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(btnFinder).width, greaterThanOrEqualTo(48));

          final gapBetweenSummaryAndBanner =
              tester.getTopLeft(hintFinder).dy -
              tester.getBottomLeft(find.byType(RekapKasExpenseSummaryCard)).dy;
          expect(gapBetweenSummaryAndBanner, lessThanOrEqualTo(24));

          final gapBetweenMsgAndBtn =
              tester.getTopLeft(btnFinder).dy -
              tester.getBottomLeft(msgFinder).dy;
          expect(gapBetweenMsgAndBtn, lessThanOrEqualTo(24));

          await tester.tap(btnFinder);
          await tester.pumpAndSettle();
          expect(find.byType(OpenCashRegisterPopup), findsOneWidget);
        },
      );
    }

    testWidgets(
      'AddExpenseScreen banner Buka Kasir memakai warningSurface dan alur sama',
      (tester) async {
        await _pumpAddExpense(tester, size: const Size(393, 851));

        expect(tester.takeException(), isNull);
        final msgFinder = find.text(
          'Buka kasir dulu sebelum mencatat pengeluaran.',
        );
        expect(msgFinder, findsOneWidget);
        expect(
          tester.widget<Text>(msgFinder).style?.color,
          AppColors.onWarningSurface,
        );

        final warningContainer = find.ancestor(
          of: msgFinder,
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration as BoxDecoration).color ==
                    AppColors.warningSurface,
          ),
        );
        expect(warningContainer, findsOneWidget);

        final btnFinder = find.widgetWithText(OutlinedButton, 'Buka Kasir');
        expect(btnFinder, findsOneWidget);
        expect(tester.getSize(btnFinder).height, greaterThanOrEqualTo(48));

        await tester.tap(btnFinder);
        await tester.pumpAndSettle();
        expect(find.byType(OpenCashRegisterPopup), findsOneWidget);
      },
    );
  });

  group('DS-3c 3c-6 Daftar pengeluaran & matriks ukuran/skala', () {
    testWidgets('hairline divider, nominal priceMd tnum rata kanan, dan AppBadge kategori', (
      tester,
    ) async {
      await _pumpRekap(tester, size: const Size(1280, 800));

      expect(
        find.descendant(
          of: find.byType(RekapKasExpenseTile),
          matching: find.ancestor(
            of: find.text('Belanja Bahan'),
            matching: find.byType(AppBadge),
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(RekapKasExpenseTile),
          matching: find.ancestor(
            of: find.text('Uang laci'),
            matching: find.byType(AppBadge),
          ),
        ),
        findsOneWidget,
      );

      final amountFinder = find.text('- Rp 75.000');
      expect(amountFinder, findsOneWidget);
      final amountText = tester.widget<Text>(amountFinder);
      expect(amountText.style?.fontSize, AppTextStyles.priceMd.fontSize);
      expect(amountText.style?.fontWeight, AppTextStyles.priceMd.fontWeight);
      expect(amountText.style?.fontFeatures, contains(const FontFeature.tabularFigures()));
      expect(amountText.textAlign, TextAlign.right);

      expect(
        find.byWidgetPredicate(
          (w) => w is Divider && w.height == 1 && w.color == AppColors.border,
        ),
        findsAtLeastNWidgets(1),
      );
    });

    for (final size in [
      const Size(360, 800),
      const Size(393, 851),
      const Size(1024, 720),
      const Size(1280, 800),
    ]) {
      for (final scale in [1.0, 1.3, 1.5, 2.0]) {
        testWidgets(
          'bebas overflow dan target >= 48dp di ${size.width.toInt()}x${size.height.toInt()} skala $scale',
          (tester) async {
            await _pumpRekap(tester, size: size, textScale: scale);

            expect(tester.takeException(), isNull);
            for (final tip in [
              'Kelola Kategori',
              'Riwayat Harian',
              'Muat ulang',
              'Hari Sebelumnya',
              'Hari Berikutnya',
            ]) {
              final box = tester.getSize(find.byTooltip(tip));
              expect(box.width, greaterThanOrEqualTo(48));
              expect(box.height, greaterThanOrEqualTo(48));
            }
          },
        );
      }
    }
  });
}
