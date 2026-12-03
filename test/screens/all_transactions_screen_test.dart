import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/screens/dashboard/all_transactions_screen.dart';
import 'package:etoong/utils/date_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

class _Access extends StoreAccessNotifier {
  _Access(this.canViewReports);

  final bool canViewReports;

  @override
  Future<StoreAccess> build() async => StoreAccess(
    role: canViewReports ? StoreRole.owner : StoreRole.cashier,
    permissions: {Perm.posSell, if (canViewReports) Perm.reportsView},
  );
}

const _viewports = <Size>[
  Size(390, 844),
  Size(844, 390),
  Size(800, 1280),
  Size(1280, 800),
];

const _textScales = <double>[1.0, 1.5, 2.0];

Future<void> _pump(
  WidgetTester tester, {
  required bool canViewReports,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        storeAccessProvider.overrideWith(() => _Access(canViewReports)),
        filteredTransactionsProvider.overrideWith((ref) async => []),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const AllTransactionsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _expectNoException(WidgetTester tester, String label) {
  final errors = <Object>[];
  while (true) {
    final error = tester.takeException();
    if (error == null) break;
    errors.add(error);
  }
  final details = errors
      .map((error) => error is FlutterError ? error.toStringDeep() : '$error')
      .join('\n---\n');
  expect(errors, isEmpty, reason: '$label:\n$details');
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('ada tombol kembali dan tanggal berbahasa Indonesia', (
    tester,
  ) async {
    await _pump(tester, canViewReports: true, size: const Size(1280, 800));

    // Layar ini dibuka di luar shell, jadi tablet tanpa rail dan tanpa tombol
    // kembali membuat pengguna buntu.
    expect(find.byTooltip('Kembali'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(AllTransactionsScreen)),
    );
    final filter = container.read(transactionFilterProvider);
    final expected =
        '${AppDateFormat.dateShortId.format(filter.startDate!)} - '
        '${AppDateFormat.dateShortId.format(filter.endDate!)}';
    expect(find.text(expected), findsOneWidget);
  });

  testWidgets('filter metode bayar dan status berada dalam satu baris chip', (
    tester,
  ) async {
    await _pump(tester, canViewReports: true, size: const Size(1280, 800));

    for (final label in ['Semua', 'Tunai', 'EDC', 'Transfer', 'Dibatalkan']) {
      expect(
        find.widgetWithText(ChoiceChip, label).evaluate().length +
            find.widgetWithText(FilterChip, label).evaluate().length,
        1,
        reason: label,
      );
    }
    // U1-3 (T3): pada 1280x800 isi memenuhi lebar dengan padding horizontal 24 dp.
    final chipRow = tester.getRect(find.widgetWithText(ChoiceChip, 'Semua'));
    expect(chipRow.left, 24);
  });

  testWidgets(
    'tanpa reports.view menjelaskan batas hari ini dan menyembunyikan filter tanggal',
    (tester) async {
      await _pump(tester, canViewReports: false);

      expect(
        find.text('Anda hanya melihat transaksi Anda hari ini'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.keyboard_arrow_down), findsNothing);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AllTransactionsScreen)),
      );
      final filter = container.read(transactionFilterProvider);
      expect(filter.startDate, isNotNull);
      expect(filter.endDate, isNotNull);
      expect(
        DateUtils.dateOnly(filter.startDate!),
        DateUtils.dateOnly(filter.endDate!),
      );
    },
  );

  testWidgets('reports.view mempertahankan filter rentang tanggal', (
    tester,
  ) async {
    await _pump(tester, canViewReports: true);

    expect(
      find.text('Anda hanya melihat transaksi Anda hari ini'),
      findsNothing,
    );
    expect(find.byIcon(Icons.keyboard_arrow_down), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(AllTransactionsScreen)),
    );
    final filter = container.read(transactionFilterProvider);
    expect(filter.startDate, isNotNull);
    expect(filter.endDate, isNotNull);
    expect(filter.endDate!.difference(filter.startDate!).inDays, 30);
  });

  group('layout batas akses aman di HP dan tablet', () {
    for (final size in _viewports) {
      for (final scale in _textScales) {
        testWidgets(
          '${size.width.toInt()}x${size.height.toInt()} scale $scale',
          (tester) async {
            await _pump(
              tester,
              canViewReports: false,
              size: size,
              textScale: scale,
            );

            _expectNoException(
              tester,
              '${size.width.toInt()}x${size.height.toInt()} scale $scale',
            );
            expect(
              find.text('Anda hanya melihat transaksi Anda hari ini'),
              findsOneWidget,
            );
          },
        );
      }
    }
  });
}
