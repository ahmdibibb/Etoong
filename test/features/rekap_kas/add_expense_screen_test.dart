import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/rekap_kas/models/expense_category.dart';
import 'package:etoong/features/rekap_kas/providers/rekap_kas_providers.dart';
import 'package:etoong/features/rekap_kas/repositories/rekap_kas_repository.dart';
import 'package:etoong/features/rekap_kas/screens/add_expense_screen.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';

const _serverMessage = 'Buka kasir dulu sebelum mencatat pengeluaran.';

class _FakeActiveShift extends ActiveShiftNotifier {
  _FakeActiveShift(this.shift);

  final CashShift? shift;

  @override
  Future<CashShift?> build() async => shift;
}

class _FakeCategories extends ExpenseCategoriesNotifier {
  @override
  Future<List<ExpenseCategory>> build() async => const [
    ExpenseCategory(id: 'c1', name: 'Bahan Baku', isDefault: true),
  ];
}

class _FakeRekapRepository implements RekapKasRepository {
  _FakeRekapRepository({this.rejectDrawer = false});

  final bool rejectDrawer;
  final calls = <Map<String, Object?>>[];

  @override
  Future<Map<String, dynamic>> addExpense({
    required String registerId,
    required String categoryId,
    required int amount,
    String? description,
    required String fundSource,
    String? fundSourceNote,
    required String idempotencyKey,
  }) async {
    if (rejectDrawer && fundSource == 'drawer') {
      throw Exception(
        'PostgrestException(message: $_serverMessage, code: P0001)',
      );
    }
    calls.add({
      'registerId': registerId,
      'categoryId': categoryId,
      'amount': amount,
      'description': description,
      'fundSource': fundSource,
      'fundSourceNote': fundSourceNote,
      'idempotencyKey': idempotencyKey,
    });
    return {'id': 'e1', 'fund_source': fundSource};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

CashShift _openShift() => CashShift(
  id: 'sh1',
  storeId: 'st1',
  registerId: 'laci-perangkat',
  shiftNumber: 'SHIFT-1',
  status: 'open',
  openingCash: 100000,
  expectedCash: 150000,
  openedBy: 'kasir-lain',
  openedAt: DateTime(2026, 11, 13, 8),
);

const _register = Register(
  id: 'laci-perangkat',
  storeId: 'st1',
  code: 'REG-01',
  name: 'Kasir Utama',
  isActive: true,
);

Future<void> _pump(
  WidgetTester tester, {
  required _FakeRekapRepository repository,
  CashShift? shift,
  Size size = const Size(390, 844),
  double textScale = 1.0,
  bool canManageShift = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        rekapKasRepositoryProvider.overrideWithValue(repository),
        expenseCategoriesProvider.overrideWith(_FakeCategories.new),
        activeShiftProvider.overrideWith(() => _FakeActiveShift(shift)),
        cashRegisterStatusProvider.overrideWithValue(
          CashRegisterStatus(
            shift == null ? CashRegisterMode.closed : CashRegisterMode.open,
            register: _register,
            shift: shift,
          ),
        ),
        canProvider(Perm.shiftOpen).overrideWithValue(true),
        canProvider(Perm.storeSettings).overrideWithValue(canManageShift),
        currentUserIdProvider.overrideWithValue('user1'),
        canProvider(Perm.shiftManage).overrideWithValue(canManageShift),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const AddExpenseScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _fillAndSubmit(
  WidgetTester tester, {
  String? fundSourceNote,
}) async {
  await tester.enterText(find.byType(TextField).first, '25000');
  if (fundSourceNote != null) {
    await tester.enterText(
      find.widgetWithText(TextField, 'uang pemilik, transfer BCA'),
      fundSourceNote,
    );
  }
  await tester.pump();
  await tester.tap(find.text('Bahan Baku'));
  await tester.pump();
  final submit = find.text('Simpan Pengeluaran');
  await tester.ensureVisible(submit);
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('pengeluaran memakai laci yang dibuka orang lain', (
    tester,
  ) async {
    final repository = _FakeRekapRepository();
    await _pump(tester, repository: repository, shift: _openShift());

    await _fillAndSubmit(tester);

    expect(repository.calls, hasLength(1));
    expect(repository.calls.single['fundSource'], 'drawer');
    expect(repository.calls.single['registerId'], 'laci-perangkat');
    expect(repository.calls.single['categoryId'], 'c1');
    expect(repository.calls.single['amount'], 25000);
    expect(
      (repository.calls.single['idempotencyKey'] as String).startsWith(
        'expense:',
      ),
      isTrue,
    );
  });

  testWidgets('pengelola juga perlu laci terbuka untuk pengeluaran', (
    tester,
  ) async {
    final repository = _FakeRekapRepository();
    await _pump(tester, repository: repository, canManageShift: true);

    expect(find.text('Simpan Pengeluaran'), findsNothing);
    expect(repository.calls, isEmpty);
  });

  testWidgets('keterangan sumber dana terkirim dan memperbarui isian RPC', (
    tester,
  ) async {
    final repository = _FakeRekapRepository();
    await _pump(tester, repository: repository, shift: _openShift());

    await _fillAndSubmit(tester, fundSourceNote: 'transfer BCA');

    expect(repository.calls.single['fundSourceNote'], 'transfer BCA');
  });

  testWidgets('penolakan server tampil apa adanya tanpa aksi ganti sumber', (
    tester,
  ) async {
    final repository = _FakeRekapRepository(rejectDrawer: true);
    await _pump(tester, repository: repository, shift: _openShift());

    await _fillAndSubmit(tester);

    expect(find.text(_serverMessage), findsOneWidget);
    expect(repository.calls, isEmpty);
    expect(find.byType(SnackBarAction), findsNothing);
  });

  testWidgets('kasir tanpa shift sendiri diblokir dan diarahkan buka kasir', (
    tester,
  ) async {
    final repository = _FakeRekapRepository();
    await _pump(tester, repository: repository);

    expect(
      find.text('Buka kasir dulu sebelum mencatat pengeluaran.'),
      findsOneWidget,
    );
    expect(find.text('Buka Kasir'), findsOneWidget);
    expect(find.text('Simpan Pengeluaran'), findsNothing);
    expect(repository.calls, isEmpty);
  });

  group('Layout form di HP dan tablet', () {
    for (final size in const [
      Size(390, 844),
      Size(844, 390),
      Size(800, 1280),
      Size(1280, 800),
    ]) {
      for (final scale in const [1.0, 1.5, 2.0]) {
        testWidgets(
          'tanpa overflow ${size.width.toInt()}x${size.height.toInt()} '
          'scale $scale',
          (tester) async {
            await _pump(
              tester,
              repository: _FakeRekapRepository(),
              shift: _openShift(),
              size: size,
              textScale: scale,
            );

            expect(tester.takeException(), isNull);
            expect(find.text('SUMBER DANA *'), findsOneWidget);
            expect(find.text('Uang laci'), findsOneWidget);
            expect(find.text('Di luar laci'), findsOneWidget);
            expect(
              find.text('KETERANGAN SUMBER DANA (OPSIONAL)'),
              findsOneWidget,
            );
          },
        );
      }
    }
  });
}
