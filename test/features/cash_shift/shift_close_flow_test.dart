import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/models/shift_close_report.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/cash_shift/providers/open_shift_gate_provider.dart';
import 'package:etoong/features/cash_shift/screens/shift_close_flow_sheet.dart';
import 'package:etoong/features/cash_shift/widgets/cashier_session_actions.dart';
import 'package:etoong/features/pin/models/pin_models.dart';
import 'package:etoong/features/pin/providers/pin_providers.dart';
import 'package:etoong/features/pin/repositories/pin_repository.dart';
import 'package:etoong/features/pin/widgets/pin_pad.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/connectivity_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/screens/pos/widgets/open_shift_gate.dart';

const _expectedCash = 300000;

CashShift _shift({String? openedBy = 'user-1'}) => CashShift(
  id: 'sh-1',
  storeId: 'st1',
  registerId: 'reg-1',
  shiftNumber: 'SHIFT-1',
  status: 'open',
  openingCash: 100000,
  expectedCash: _expectedCash,
  cashSales: 200000,
  transactionCount: 4,
  openedAt: DateTime(2026, 11, 17, 8),
  openedBy: openedBy,
);

ShiftCloseReport _report({
  required int expectedCash,
  required int closingCash,
}) => ShiftCloseReport.fromJson({
  'schema_version': 1,
  'shift': {
    'id': 'sh-1',
    'shift_number': 'SHIFT-1',
    'store_id': 'st1',
    'opened_at': '2026-11-17T08:00:00Z',
    'closed_at': '2026-11-17T20:00:00Z',
  },
  'cash': {
    'opening_cash': 100000,
    'cash_sales': 200000,
    'expected_cash': expectedCash,
    'closing_cash': closingCash,
    'cash_difference': closingCash - expectedCash,
    'transaction_count': 4,
  },
});

class _FakePinRepository implements PinRepository {
  _FakePinRepository({this.result = const PinCheckResult(ok: true)});

  PinCheckResult result;
  String? lastPurpose;
  int verifyCalls = 0;

  @override
  Future<PinCheckResult> verify(String pin, {String? purpose}) async {
    verifyCalls += 1;
    lastPurpose = purpose;
    return result;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Meniru `CashShiftActionsNotifier` tanpa Supabase: satu skenario per test.
class _FakeActions extends CashShiftActionsNotifier {
  _FakeActions({this.outcome = const ShiftCloseOutcome(), this.preview});

  ShiftCloseOutcome outcome;
  ShiftClosePreview? preview;

  int closeCalls = 0;
  int previewCalls = 0;
  String? lastDifferenceReason;
  String? lastClosingNotes;
  int? lastClosingCash;

  @override
  Future<void> build() async {}

  @override
  Future<ShiftCloseOutcome> closeShiftDetailed({
    required String shiftId,
    required int closingCash,
    String? differenceReason,
    String? closingNotes,
    required String idempotencyKey,
    String? managerOverrideReason,
  }) async {
    closeCalls += 1;
    lastClosingCash = closingCash;
    lastDifferenceReason = differenceReason;
    lastClosingNotes = closingNotes;
    return outcome;
  }

  @override
  Future<({ShiftClosePreview? preview, String? error})> previewClose({
    required String shiftId,
    required int closingCash,
  }) async {
    previewCalls += 1;
    return (preview: preview, error: null);
  }
}

class _OwnerAccess extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: StoreRole.owner,
    permissions: {Perm.shiftOpen, Perm.shiftClose, Perm.shiftManage},
  );
}

/// Kasir: boleh menutup shift sendiri, tidak boleh menutup paksa.
class _CashierAccess extends StoreAccessNotifier {
  @override
  Future<StoreAccess> build() async => const StoreAccess(
    role: StoreRole.cashier,
    permissions: {Perm.shiftOpen, Perm.shiftClose},
  );
}

class _ExitAuth extends AuthNotifier {
  int exits = 0;

  @override
  Future<void> signOut() async => exits++;
}

Future<_FakeActions> _pump(
  WidgetTester tester, {
  _FakePinRepository? pin,
  _FakeActions? actions,
  String userId = 'user-1',
  CashShift? shift,
  StoreAccessNotifier Function()? access,
  _ExitAuth? exitAuth,
  bool startWithoutShift = false,
}) async {
  tester.view.physicalSize = const Size(430, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final fakeActions = actions ?? _FakeActions();
  final sheetShift = shift ?? _shift();

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        storeAccessProvider.overrideWith(access ?? _OwnerAccess.new),
        currentUserIdProvider.overrideWithValue(userId),
        pinRepositoryProvider.overrideWithValue(pin ?? _FakePinRepository()),
        shiftSummaryProvider('sh-1').overrideWith((ref) async => _shift()),
        cashShiftActionsProvider.overrideWith(() => fakeActions),
        isOfflineProvider.overrideWithValue(false),
        if (exitAuth != null) ...[
          authNotifierProvider.overrideWith(() => exitAuth),
          openShiftGateProvider.overrideWithValue(
            OpenShiftGateState(
              mode: startWithoutShift
                  ? OpenShiftGateMode.needsOpen
                  : OpenShiftGateMode.hidden,
              ownShift: startWithoutShift ? null : sheetShift,
            ),
          ),
        ],
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => Center(
              child: ElevatedButton(
                onPressed: exitAuth != null
                    ? () => leaveCashier(context, ref)
                    : () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => ShiftCloseFlowSheet(shift: sheetShift),
                      ),
                child: const Text('buka'),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.text('buka'));
  await tester.pumpAndSettle();
  return fakeActions;
}

/// Isi PIN 6 digit lalu tekan tombol centang.
Future<void> _enterPin(WidgetTester tester) async {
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
}

/// Isi uang fisik lalu lanjut ke konfirmasi dan pratinjau.
Future<void> _fillAndPreview(
  WidgetTester tester, {
  required String closingCash,
  String? reason,
}) async {
  final field = find.widgetWithText(TextFormField, 'Uang fisik dihitung (Rp)');
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, closingCash);
  await tester.pumpAndSettle();

  if (reason != null) {
    final reasonField = find.widgetWithText(TextFormField, 'Alasan selisih');
    await tester.ensureVisible(reasonField);
    await tester.pumpAndSettle();
    await tester.enterText(reasonField, reason);
    await tester.pumpAndSettle();
  }

  final next = find.text('Lanjut ke konfirmasi');
  await tester.ensureVisible(next);
  await tester.pumpAndSettle();
  await tester.tap(next);
  await tester.pumpAndSettle();

  final previewButton = find.text('Lihat pratinjau laporan');
  await tester.ensureVisible(previewButton);
  await tester.pumpAndSettle();
  await tester.tap(previewButton);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  testWidgets(
    'Keluar Kasir dengan shift: membatalkan sheet tidak mengakhiri sesi',
    (tester) async {
      final auth = _ExitAuth();
      await _pump(tester, exitAuth: auth);
      expect(find.text('Keluar'), findsNothing);
      await tester.tap(find.text('Tutup Kasir'));
      await tester.pumpAndSettle();
      expect(find.byType(ShiftCloseFlowSheet), findsOneWidget);
      Navigator.of(tester.element(find.byType(ShiftCloseFlowSheet))).pop();
      await tester.pumpAndSettle();
      expect(auth.exits, 0);
    },
  );

  testWidgets('Keluar Kasir tanpa shift: konfirmasi mengakhiri sesi', (
    tester,
  ) async {
    final auth = _ExitAuth();
    await _pump(tester, exitAuth: auth, startWithoutShift: true);
    expect(find.text('Yakin mau keluar?'), findsOneWidget);
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    expect(auth.exits, 1);
  });

  testWidgets(
    'Keluar Kasir menunggu hasil tutup yang berhasil dan laporan selesai',
    (tester) async {
      final auth = _ExitAuth();
      final report = _report(
        expectedCash: _expectedCash,
        closingCash: _expectedCash,
      );
      final actions = _FakeActions(
        preview: ShiftClosePreview(
          shiftId: 'sh-1',
          expectedCash: _expectedCash,
          closingCash: _expectedCash,
          cashDifference: 0,
          differenceReasonRequired: false,
          report: report,
        ),
        outcome: ShiftCloseOutcome(payload: const {}, report: report),
      );
      await _pump(tester, actions: actions, exitAuth: auth);
      await tester.tap(find.text('Tutup Kasir'));
      await tester.pumpAndSettle();
      await _enterPin(tester);
      await _fillAndPreview(tester, closingCash: '$_expectedCash');
      await tester.tap(find.text('Tutup Kasir'));
      await tester.pumpAndSettle();
      expect(auth.exits, 0);
      await tester.tap(find.text('Selesai'));
      await tester.pumpAndSettle();
      expect(auth.exits, 1);
    },
  );

  group('Alur tutup shift 4 langkah', () {
    testWidgets('langkah 1 meminta PIN dengan tujuan close_shift', (
      tester,
    ) async {
      final pin = _FakePinRepository();
      await _pump(tester, pin: pin);

      expect(find.text('Verifikasi PIN'), findsOneWidget);
      expect(find.text('Langkah 1 dari 4'), findsOneWidget);
      expect(find.byType(PinPad), findsOneWidget);

      await _enterPin(tester);

      expect(pin.verifyCalls, 1);
      expect(pin.lastPurpose, 'close_shift');
      expect(find.text('Hitung uang laci'), findsOneWidget);
    });

    testWidgets('shift milik kasir lain memakai tujuan force_close_shift', (
      tester,
    ) async {
      final pin = _FakePinRepository();
      await _pump(tester, pin: pin, userId: 'user-2');

      expect(find.textContaining('Penutupan paksa'), findsOneWidget);
      await _enterPin(tester);

      expect(pin.lastPurpose, 'force_close_shift');
    });

    testWidgets(
      'shift tanpa pemilik tercatat memakai tujuan force_close_shift',
      (tester) async {
        // Server memakai `opened_by IS NOT DISTINCT FROM actor`; NULL berarti
        // bukan milik sendiri, jadi PIN harus bertujuan `force_close_shift`.
        final pin = _FakePinRepository();
        await _pump(tester, pin: pin, shift: _shift(openedBy: null));

        expect(find.textContaining('Penutupan paksa'), findsOneWidget);
        await _enterPin(tester);

        expect(pin.lastPurpose, 'force_close_shift');
      },
    );

    testWidgets('kasir tanpa shift.manage tidak bisa menutup paksa', (
      tester,
    ) async {
      final pin = _FakePinRepository();
      await _pump(
        tester,
        pin: pin,
        userId: 'user-2',
        access: _CashierAccess.new,
      );

      expect(find.byType(PinPad), findsNothing);
      expect(
        find.textContaining('memerlukan izin mengelola semua shift'),
        findsOneWidget,
      );
      expect(pin.verifyCalls, 0);
    });

    testWidgets('PIN salah tetap di langkah PIN dan menampilkan pesan', (
      tester,
    ) async {
      final pin = _FakePinRepository(
        result: const PinCheckResult(ok: false, remainingAttempts: 3),
      );
      await _pump(tester, pin: pin);

      await _enterPin(tester);

      expect(find.text('Verifikasi PIN'), findsOneWidget);
      expect(find.textContaining('PIN salah'), findsOneWidget);
    });

    testWidgets('langkah 1-3 tidak menulis apa pun ke server', (tester) async {
      final actions = _FakeActions(
        preview: ShiftClosePreview(
          shiftId: 'sh-1',
          expectedCash: _expectedCash,
          closingCash: _expectedCash,
          cashDifference: 0,
          differenceReasonRequired: false,
          report: _report(
            expectedCash: _expectedCash,
            closingCash: _expectedCash,
          ),
        ),
      );
      await _pump(tester, actions: actions);

      await _enterPin(tester);
      await _fillAndPreview(tester, closingCash: '$_expectedCash');

      expect(actions.previewCalls, 1);
      expect(actions.closeCalls, 0);
      expect(find.text('Pratinjau laporan'), findsOneWidget);
      expect(find.text('Tutup Kasir'), findsOneWidget);
    });
  });

  group('Cetak memakai respons final, bukan pratinjau', () {
    testWidgets('angka final sama dengan pratinjau: tanpa pemberitahuan', (
      tester,
    ) async {
      final report = _report(
        expectedCash: _expectedCash,
        closingCash: _expectedCash,
      );
      final actions = _FakeActions(
        preview: ShiftClosePreview(
          shiftId: 'sh-1',
          expectedCash: _expectedCash,
          closingCash: _expectedCash,
          cashDifference: 0,
          differenceReasonRequired: false,
          report: report,
        ),
        outcome: ShiftCloseOutcome(payload: const {}, report: report),
      );
      await _pump(tester, actions: actions);

      await _enterPin(tester);
      await _fillAndPreview(tester, closingCash: '$_expectedCash');
      await tester.tap(find.text('Tutup Kasir'));
      await tester.pumpAndSettle();

      expect(actions.closeCalls, 1);
      expect(find.text('Shift ditutup'), findsOneWidget);
      expect(find.textContaining('Angka final berbeda'), findsNothing);
    });

    testWidgets('angka final berbeda dari pratinjau diberitahukan', (
      tester,
    ) async {
      // Pratinjau 300.000, final 320.000 (ada transaksi tunai baru).
      final preview = ShiftClosePreview(
        shiftId: 'sh-1',
        expectedCash: _expectedCash,
        closingCash: _expectedCash,
        cashDifference: 0,
        differenceReasonRequired: false,
        report: _report(
          expectedCash: _expectedCash,
          closingCash: _expectedCash,
        ),
      );
      final finalReport = _report(
        expectedCash: 320000,
        closingCash: _expectedCash,
      );
      final actions = _FakeActions(
        preview: preview,
        outcome: ShiftCloseOutcome(payload: const {}, report: finalReport),
      );
      await _pump(tester, actions: actions);

      await _enterPin(tester);
      await _fillAndPreview(tester, closingCash: '$_expectedCash');
      await tester.tap(find.text('Tutup Kasir'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Angka final berbeda'), findsOneWidget);
      // Cetakan & tampilan memakai angka final (320.000), bukan pratinjau.
      expect(find.text('Rp 320.000'), findsWidgets);
    });

    testWidgets('respons final tanpa laporan tidak menawarkan cetak', (
      tester,
    ) async {
      final actions = _FakeActions(
        preview: ShiftClosePreview(
          shiftId: 'sh-1',
          expectedCash: _expectedCash,
          closingCash: _expectedCash,
          cashDifference: 0,
          differenceReasonRequired: false,
          report: _report(
            expectedCash: _expectedCash,
            closingCash: _expectedCash,
          ),
        ),
        outcome: const ShiftCloseOutcome(payload: {}),
      );
      await _pump(tester, actions: actions);

      await _enterPin(tester);
      await _fillAndPreview(tester, closingCash: '$_expectedCash');
      await tester.tap(find.text('Tutup Kasir'));
      await tester.pumpAndSettle();

      expect(find.text('Cetak thermal'), findsNothing);
      expect(find.text('PDF'), findsNothing);
      expect(
        find.textContaining('Server tidak mengembalikan laporan'),
        findsOneWidget,
      );
    });
  });

  group('Kegagalan final mengarahkan ke langkah yang tepat', () {
    testWidgets('23514 alasan selisih wajib → kembali ke hitung uang', (
      tester,
    ) async {
      final actions = _FakeActions(
        preview: ShiftClosePreview(
          shiftId: 'sh-1',
          expectedCash: _expectedCash,
          closingCash: 290000,
          cashDifference: -10000,
          differenceReasonRequired: true,
          report: _report(expectedCash: _expectedCash, closingCash: 290000),
        ),
        outcome: const ShiftCloseOutcome(
          failure: ShiftCloseFailureKind.differenceReasonRequired,
          message: 'Alasan selisih wajib diisi',
        ),
      );
      await _pump(tester, actions: actions);

      await _enterPin(tester);
      await _fillAndPreview(
        tester,
        closingCash: '290000',
        reason: 'Uang kurang',
      );
      await tester.tap(find.text('Tutup Kasir'));
      await tester.pumpAndSettle();

      // Kembali ke langkah hitung uang; angka tidak dihapus.
      expect(find.text('Hitung uang laci'), findsOneWidget);
      expect(find.text('290000'), findsWidgets);
      expect(
        find.textContaining('Server meminta alasan selisih'),
        findsOneWidget,
      );
      // Alasan yang sudah diketik tetap ada.
      final reasonField = tester.widget<TextFormField>(
        find.widgetWithText(TextFormField, 'Alasan selisih'),
      );
      expect(reasonField.controller?.text, 'Uang kurang');
    });

    testWidgets('42501 PIN ditolak → kembali ke PIN tanpa menghapus isian', (
      tester,
    ) async {
      final actions = _FakeActions(
        preview: ShiftClosePreview(
          shiftId: 'sh-1',
          expectedCash: _expectedCash,
          closingCash: 290000,
          cashDifference: -10000,
          differenceReasonRequired: true,
          report: _report(expectedCash: _expectedCash, closingCash: 290000),
        ),
        outcome: const ShiftCloseOutcome(
          failure: ShiftCloseFailureKind.pinRejected,
          message: 'Verifikasi PIN diperlukan',
        ),
      );
      final pin = _FakePinRepository();
      await _pump(tester, pin: pin, actions: actions);

      await _enterPin(tester);
      await _fillAndPreview(
        tester,
        closingCash: '290000',
        reason: 'Uang kurang',
      );
      await tester.tap(find.text('Tutup Kasir'));
      await tester.pumpAndSettle();

      expect(find.text('Verifikasi PIN'), findsOneWidget);
      expect(find.text('Verifikasi PIN diperlukan'), findsOneWidget);

      // Kembali ke langkah hitung uang: angka dan alasan masih utuh.
      await _enterPin(tester);
      expect(find.text('Hitung uang laci'), findsOneWidget);
      expect(find.text('290000'), findsWidgets);
      final reasonField = tester.widget<TextFormField>(
        find.widgetWithText(TextFormField, 'Alasan selisih'),
      );
      expect(reasonField.controller?.text, 'Uang kurang');
    });

    testWidgets('offline tidak mengubah langkah, hanya menampilkan pesan', (
      tester,
    ) async {
      final actions = _FakeActions(
        preview: ShiftClosePreview(
          shiftId: 'sh-1',
          expectedCash: _expectedCash,
          closingCash: _expectedCash,
          cashDifference: 0,
          differenceReasonRequired: false,
          report: _report(
            expectedCash: _expectedCash,
            closingCash: _expectedCash,
          ),
        ),
        outcome: const ShiftCloseOutcome(
          failure: ShiftCloseFailureKind.offline,
          message: 'Tutup kasir membutuhkan koneksi internet.',
        ),
      );
      await _pump(tester, actions: actions);

      await _enterPin(tester);
      await _fillAndPreview(tester, closingCash: '$_expectedCash');
      await tester.tap(find.text('Tutup Kasir'));
      await tester.pumpAndSettle();

      expect(find.text('Pratinjau laporan'), findsOneWidget);
      expect(
        find.textContaining('membutuhkan koneksi internet'),
        findsOneWidget,
      );
    });
  });
}
