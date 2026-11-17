import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/models/shift_close_report.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/cash_shift/screens/cash_shift_screen.dart';
import 'package:etoong/features/pin/models/pin_models.dart';
import 'package:etoong/features/pin/providers/pin_providers.dart';
import 'package:etoong/features/pin/repositories/pin_repository.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:etoong/utils/currency_formatter.dart';

const _register = Register(
  id: 'reg-1',
  storeId: 'st1',
  code: 'REG-01',
  name: 'Kasir Utama',
  isActive: true,
);

/// Server menghitung 280.000; rumus lokal 275.000. Layar wajib memakai angka
/// server, bukan rumus.
const _serverExpectedCash = 280000;

CashShift _openShift({String openedBy = 'user-1'}) => CashShift(
  id: 'sh-open',
  storeId: 'st1',
  registerId: 'reg-1',
  shiftNumber: 'SHIFT-OPEN',
  status: 'open',
  openingCash: 100000,
  expectedCash: _serverExpectedCash,
  cashSales: 150000,
  nonCashSales: 50000,
  priorShiftVoidCash: 20000,
  cashInTotal: 60000,
  cashOutTotal: 15000,
  transactionCount: 9,
  openedAt: DateTime(2026, 11, 13, 8),
  openedBy: openedBy,
);

CashShift _closedShift() => CashShift(
  id: 'sh-closed',
  storeId: 'st1',
  registerId: 'reg-1',
  shiftNumber: 'SHIFT-CLOSED',
  status: 'closed',
  openingCash: 50000,
  expectedCash: 250000,
  closingCash: 245000,
  cashDifference: -5000,
  cashSales: 220000,
  cashInTotal: 10000,
  cashOutTotal: 30000,
  transactionCount: 14,
  openedAt: DateTime(2026, 11, 12, 8),
  closedAt: DateTime(2026, 11, 12, 20),
  postCloseCorrections: PostCloseCorrections(
    count: 2,
    cashEffect: -30000,
    items: [
      PostCloseCorrectionItem(
        type: 'sale_void',
        reference: 'TRX-001',
        occurredAt: DateTime(2026, 11, 12, 21),
        amount: 20000,
        cashImpact: -20000,
        reason: 'Salah input',
      ),
      PostCloseCorrectionItem(
        type: 'cash_movement',
        occurredAt: DateTime(2026, 11, 12, 22),
        amount: 10000,
        cashImpact: -10000,
        reason: 'Beli gas',
      ),
    ],
  ),
);

class _FakeAccess extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: StoreRole.owner,
    permissions: {
      Perm.shiftOpen,
      Perm.shiftClose,
      Perm.shiftCashMovement,
      Perm.shiftManage,
      Perm.reportsView,
    },
  );
}

class _CashierAccess extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: StoreRole.cashier,
    permissions: {Perm.shiftOpen, Perm.shiftClose, Perm.shiftCashMovement},
  );
}

/// Manajer yang hanya boleh mengelola shift (bukan kasir di register ini).
class _ShiftManagerAccess extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: StoreRole.manager,
    permissions: {Perm.shiftManage, Perm.shiftCashMovement},
  );
}

class _FakeSelectedRegister extends SelectedRegisterNotifier {
  @override
  Future<Register?> build() async => _register;
}

class _FakeActiveShift extends ActiveShiftNotifier {
  @override
  Future<CashShift?> build() async => _openShift();
}

class _FixedActiveShift extends ActiveShiftNotifier {
  _FixedActiveShift(this.shift);

  final CashShift shift;

  @override
  Future<CashShift?> build() async => shift;
}

class _FakeShiftHistory extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => [_closedShift()];
}

class _EmptyShiftHistory extends ShiftHistoryNotifier {
  @override
  Future<List<CashShift>> build() async => [];
}

/// PIN selalu benar pada test layout: yang diuji tata letak, bukan PIN.
class _FakePinRepository implements PinRepository {
  String? lastPurpose;
  int verifyCalls = 0;

  @override
  Future<PinCheckResult> verify(String pin, {String? purpose}) async {
    verifyCalls += 1;
    lastPurpose = purpose;
    return const PinCheckResult(ok: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Laporan beku minimal untuk blok "Cetak ulang laporan".
ShiftCloseReportEnvelope _closedEnvelope() => ShiftCloseReportEnvelope(
  shiftId: 'sh-closed',
  status: 'closed',
  reportAvailable: true,
  closeReportVersion: 1,
  closedAt: DateTime(2026, 11, 12, 20),
  report: ShiftCloseReport.fromJson({
    'schema_version': 1,
    'shift': {
      'id': 'sh-closed',
      'shift_number': 'SHIFT-CLOSED',
      'store_id': 'st1',
      'opened_at': '2026-11-12T08:00:00Z',
      'closed_at': '2026-11-12T20:00:00Z',
    },
    'cash': {
      'opening_cash': 50000,
      'cash_sales': 220000,
      'cash_in_total': 10000,
      'cash_out_total': 30000,
      'expected_cash': 250000,
      'closing_cash': 245000,
      'cash_difference': -5000,
      'transaction_count': 14,
    },
  }),
);

const _viewports = <Size>[
  Size(390, 844), // ponsel portrait
  Size(844, 390), // ponsel landscape
  Size(800, 1280), // tablet portrait
  Size(1280, 800), // tablet landscape
];

const _textScales = <double>[1.0, 1.5, 2.0];

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double textScale = 1.0,
  bool cashierAccess = false,
  bool emptyHistory = false,
  CashShift? activeShift,
  StoreAccessNotifier Function()? access,
  List<Override> extra = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        storeAccessProvider.overrideWith(
          access ?? (cashierAccess ? _CashierAccess.new : _FakeAccess.new),
        ),
        selectedRegisterProvider.overrideWith(_FakeSelectedRegister.new),
        authorizedRegistersProvider.overrideWith((ref) async => [_register]),
        activeShiftProvider.overrideWith(
          activeShift == null
              ? _FakeActiveShift.new
              : () => _FixedActiveShift(activeShift),
        ),
        shiftHistoryProvider.overrideWith(
          emptyHistory ? _EmptyShiftHistory.new : _FakeShiftHistory.new,
        ),
        currentUserIdProvider.overrideWithValue('user-1'),
        pinRepositoryProvider.overrideWithValue(_FakePinRepository()),
        shiftCloseReportProvider.overrideWith(
          (ref, shiftId) async => _closedEnvelope(),
        ),
        ...extra,
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const CashShiftScreen(),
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
  expect(errors, isEmpty, reason: '$label:\n${errors.join('\n---\n')}');
}

Future<void> _openCloseSheet(WidgetTester tester) async {
  final button = find.text('Tutup shift');
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

/// Lewati langkah PIN pada [ShiftCloseFlowSheet] (PIN palsu selalu benar).
/// Setelah ini sheet berada di langkah "Hitung uang laci".
Future<void> _passPinStep(WidgetTester tester) async {
  expect(find.byType(PinPad), findsOneWidget);
  for (final digit in ['1', '2', '3', '4', '5', '6']) {
    final key = find.descendant(
      of: find.byType(PinPad),
      matching: find.widgetWithText(InkWell, digit),
    );
    await tester.ensureVisible(key);
    await tester.pumpAndSettle();
    await tester.tap(key);
    await tester.pump();
  }
  final submit = find.descendant(
    of: find.byType(PinPad),
    matching: find.byIcon(Icons.check_rounded),
  );
  await tester.ensureVisible(submit);
  await tester.pumpAndSettle();
  await tester.tap(submit);
  await tester.pumpAndSettle();
  expect(find.text('Hitung uang laci'), findsOneWidget);
}

/// Sheet detail bisa lebih tinggi dari layar landscape; gulir dulu sebelum
/// memeriksa bagian koreksi yang berada di bawah.
Future<void> _scrollSheetTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    120,
    scrollable: find
        .descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

Future<void> _openDetailSheet(WidgetTester tester) async {
  final tile = find.text('SHIFT-CLOSED');
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('Kartu shift aktif memakai angka server', () {
    testWidgets('expected_cash server menang atas rumus lokal', (tester) async {
      await _pump(tester);

      expect(
        find.text(CurrencyFormatter.format(_serverExpectedCash)),
        findsWidgets,
      );
      // Rumus lokal (275.000) tidak boleh dipakai.
      expect(find.text(CurrencyFormatter.format(275000)), findsNothing);
    });

    testWidgets('pembatalan dari shift lain tampil bila lebih dari 0', (
      tester,
    ) async {
      await _pump(tester);

      expect(find.text('Pembatalan dari shift lain'), findsOneWidget);
      expect(find.text(CurrencyFormatter.format(20000)), findsOneWidget);
    });
  });

  group('Tutup paksa shift orang lain', () {
    testWidgets('kasir tidak ditawari menutup shift milik kasir lain', (
      tester,
    ) async {
      await _pump(
        tester,
        cashierAccess: true,
        activeShift: _openShift(openedBy: 'user-2'),
      );

      expect(find.text('Tutup shift'), findsNothing);
      expect(find.text('Tutup paksa'), findsNothing);
      // Kas masuk/keluar tetap boleh karena izinnya terpisah.
      expect(find.text('Kas masuk'), findsWidgets);
    });

    testWidgets('shift.manage melihat tombol Tutup paksa', (tester) async {
      await _pump(
        tester,
        access: _ShiftManagerAccess.new,
        activeShift: _openShift(openedBy: 'user-2'),
      );

      expect(find.text('Tutup paksa'), findsOneWidget);
      expect(find.text('Tutup shift'), findsNothing);
    });

    testWidgets('shift sendiri tetap memakai tombol Tutup shift', (
      tester,
    ) async {
      await _pump(tester, activeShift: _openShift());

      expect(find.text('Tutup shift'), findsOneWidget);
      expect(find.text('Tutup paksa'), findsNothing);
    });

    testWidgets('kasir tidak ditawari menutup shift tanpa pemilik tercatat', (
      tester,
    ) async {
      // Server: `opened_by IS NOT DISTINCT FROM actor` gagal untuk NULL, jadi
      // shift tanpa pemilik wajib `shift.manage` (close_cash_shift_v3).
      await _pump(
        tester,
        cashierAccess: true,
        activeShift: CashShift(
          id: 'sh-open',
          storeId: 'st1',
          registerId: 'reg-1',
          shiftNumber: 'SHIFT-OPEN',
          status: 'open',
          openingCash: 100000,
          expectedCash: _serverExpectedCash,
          openedAt: DateTime(2026, 11, 13, 8),
        ),
      );

      expect(find.text('Tutup shift'), findsNothing);
      expect(find.text('Tutup paksa'), findsNothing);
    });

    testWidgets('shift.manage dapat menutup paksa shift tanpa pemilik', (
      tester,
    ) async {
      await _pump(
        tester,
        access: _ShiftManagerAccess.new,
        activeShift: CashShift(
          id: 'sh-open',
          storeId: 'st1',
          registerId: 'reg-1',
          shiftNumber: 'SHIFT-OPEN',
          status: 'open',
          openingCash: 100000,
          expectedCash: _serverExpectedCash,
          openedAt: DateTime(2026, 11, 13, 8),
        ),
      );

      expect(find.text('Tutup paksa'), findsOneWidget);
      expect(find.text('Tutup shift'), findsNothing);
    });
  });

  group('Riwayat shift Kasir', () {
    testWidgets('menampilkan daftar pendek yang sudah dibatasi server', (
      tester,
    ) async {
      await _pump(tester, cashierAccess: true);

      expect(find.text('Riwayat shift'), findsOneWidget);
      expect(find.text('SHIFT-CLOSED'), findsOneWidget);
      _expectNoException(tester, 'riwayat Kasir pendek');
    });

    testWidgets('menampilkan empty state bila Kasir belum punya riwayat', (
      tester,
    ) async {
      await _pump(tester, cashierAccess: true, emptyHistory: true);

      expect(find.text('Belum ada shift tercatat'), findsOneWidget);
      expect(find.text('SHIFT-CLOSED'), findsNothing);
      _expectNoException(tester, 'riwayat Kasir kosong');
    });
  });

  group('Sheet tutup memakai ringkasan server', () {
    testWidgets('rincian dan kas seharusnya dari shiftSummaryProvider', (
      tester,
    ) async {
      await _pump(
        tester,
        extra: [
          shiftSummaryProvider(
            'sh-open',
          ).overrideWith((ref) async => _openShift()),
        ],
      );

      await _openCloseSheet(tester);
      _expectNoException(tester, 'sheet tutup (langkah PIN)');
      await _passPinStep(tester);
      _expectNoException(tester, 'sheet tutup (langkah hitung)');

      expect(find.text('Kas seharusnya'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Pembatalan dari shift lain'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(CurrencyFormatter.format(_serverExpectedCash)),
        ),
        findsOneWidget,
      );
    });
  });

  group('Sheet detail shift tertutup', () {
    testWidgets('menampilkan angka beku dan blok koreksi setelah tutup', (
      tester,
    ) async {
      await _pump(
        tester,
        extra: [
          shiftSummaryProvider(
            'sh-closed',
          ).overrideWith((ref) async => _closedShift()),
        ],
      );

      await _openDetailSheet(tester);
      _expectNoException(tester, 'sheet detail');

      expect(find.text('Koreksi setelah tutup'), findsOneWidget);
      expect(find.text('Pembatalan penjualan'), findsOneWidget);
      expect(find.text('Salah input'), findsOneWidget);
      expect(find.text('Beli gas'), findsOneWidget);
      expect(find.textContaining('2 koreksi · efek kas'), findsOneWidget);
    });

    testWidgets('42501 menampilkan pesan izin yang jelas', (tester) async {
      await _pump(
        tester,
        extra: [
          shiftSummaryProvider('sh-closed').overrideWith(
            (ref) async => throw Exception(
              'PostgrestException(message: Akses ringkasan shift ditolak, code: 42501)',
            ),
          ),
        ],
      );

      await _openDetailSheet(tester);

      expect(
        find.text('Anda tidak punya izin melihat ringkasan shift ini'),
        findsOneWidget,
      );
    });
  });

  group('Layout sheet di HP dan tablet, portrait dan landscape', () {
    for (final size in _viewports) {
      for (final scale in _textScales) {
        testWidgets('kartu, sheet tutup, sheet detail aman '
            '${size.width.toInt()}x${size.height.toInt()} scale $scale', (
          tester,
        ) async {
          await _pump(
            tester,
            size: size,
            textScale: scale,
            extra: [
              shiftSummaryProvider(
                'sh-open',
              ).overrideWith((ref) async => _openShift()),
              shiftSummaryProvider(
                'sh-closed',
              ).overrideWith((ref) async => _closedShift()),
            ],
          );
          _expectNoException(tester, 'kartu aktif');

          await _openCloseSheet(tester);
          _expectNoException(tester, 'sheet tutup (PIN)');
          await _passPinStep(tester);
          _expectNoException(tester, 'sheet tutup (hitung)');
          // Di landscape + skala besar isi sheet perlu digulir.
          await _scrollSheetTo(tester, find.text('Kas seharusnya'));
          _expectNoException(tester, 'sheet tutup (gulir)');
          expect(find.text('Kas seharusnya'), findsOneWidget);

          Navigator.of(tester.element(find.text('Kas seharusnya'))).pop();
          await tester.pumpAndSettle();

          await _openDetailSheet(tester);
          await _scrollSheetTo(tester, find.text('Koreksi setelah tutup'));
          _expectNoException(tester, 'sheet detail');
          expect(find.text('Koreksi setelah tutup'), findsOneWidget);
        });
      }
    }
  });
}
