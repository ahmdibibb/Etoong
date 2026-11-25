import 'package:flutter_test/flutter_test.dart';

import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/screens/pos/widgets/open_shift_gate.dart';

const _register = Register(
  id: 'reg-1',
  storeId: 'st1',
  code: 'REG-01',
  name: 'Kasir Utama',
  isActive: true,
);

const _inactiveRegister = Register(
  id: 'reg-2',
  storeId: 'st1',
  code: 'REG-02',
  name: 'Kasir Lama',
  isActive: false,
);

CashShift _shift({
  String status = 'open',
  String? registerId = 'reg-1',
  String? openedBy = 'user-1',
}) => CashShift(
  id: 'sh-1',
  storeId: 'st1',
  registerId: registerId,
  shiftNumber: 'SHIFT-1',
  status: status,
  openingCash: 100000,
  expectedCash: 100000,
  cashSales: 0,
  nonCashSales: 0,
  priorShiftVoidCash: 0,
  cashInTotal: 0,
  cashOutTotal: 0,
  transactionCount: 0,
  openedAt: DateTime(2026, 11, 17, 8),
  openedBy: openedBy,
);

OpenShiftGateState _evaluate({
  bool canOpenShift = true,
  bool canManageShift = false,
  Register? register = _register,
  CashShift? shift,
  String? userId = 'user-1',
  bool registerLoaded = true,
  bool shiftLoaded = true,
  Object? error,
  String? otherCashierName,
}) => evaluateOpenShiftGate(
  canOpenShift: canOpenShift,
  canManageShift: canManageShift,
  register: register,
  shift: shift,
  userId: userId,
  registerLoaded: registerLoaded,
  shiftLoaded: shiftLoaded,
  error: error,
  otherCashierName: otherCashierName,
);

void main() {
  group('Peran tanpa hak membuka shift tidak terkunci', () {
    // Peran `warehouse`/`staff` tidak punya `shift.open`: POS harus tetap bisa
    // dibuka. Server tetap menolak penjualan tanpa shift.
    test('canOpenShift=false → notApplicable, POS tidak diblokir', () {
      final state = _evaluate(canOpenShift: false, shift: null);

      expect(state.mode, OpenShiftGateMode.notApplicable);
      expect(state.blocksPos, isFalse);
      expect(state.isVisible, isFalse);
    });

    test('canOpenShift=false juga berlaku saat register bermasalah', () {
      final state = _evaluate(canOpenShift: false, register: null, shift: null);

      expect(state.mode, OpenShiftGateMode.notApplicable);
      expect(state.blocksPos, isFalse);
    });

    test(
      'canOpenShift=false dan shift milik orang lain tetap tidak dikunci',
      () {
        final state = _evaluate(
          canOpenShift: false,
          shift: _shift(openedBy: 'user-9'),
          userId: 'user-1',
        );

        expect(state.mode, OpenShiftGateMode.notApplicable);
        expect(state.blocksPos, isFalse);
      },
    );
  });

  group('Gate untuk peran yang berhak membuka shift', () {
    test('shift sendiri terbuka → gate tersembunyi', () {
      final state = _evaluate(shift: _shift());

      expect(state.mode, OpenShiftGateMode.hidden);
      expect(state.shift?.openedBy, 'user-1');
      expect(state.ownShift?.openedBy, 'user-1');
      expect(state.isVisible, isFalse);
      expect(state.blocksPos, isFalse);
    });
    test('K17: shift sendiri di register lain tidak menghalangi keluar', () {
      final state = _evaluate(shift: _shift(registerId: 'register-lain'));
      expect(state.mode, OpenShiftGateMode.mismatch);
      expect(state.ownShift, isNull);
    });

    test('belum ada shift → needsOpen dan POS terkunci', () {
      final state = _evaluate(shift: null);

      expect(state.mode, OpenShiftGateMode.needsOpen);
      expect(state.isVisible, isTrue);
      expect(state.blocksPos, isTrue);
    });

    test('shift orang lain → otherCashier, kasir tidak boleh tutup paksa', () {
      final state = _evaluate(
        shift: _shift(openedBy: 'user-9'),
        userId: 'user-1',
        otherCashierName: 'Siti',
      );

      expect(state.mode, OpenShiftGateMode.otherCashier);
      expect(state.blocksPos, isTrue);
      expect(state.canForceClose, isFalse);
      expect(state.otherCashierName, 'Siti');
    });

    test('shift orang lain + shift.manage → boleh tutup paksa', () {
      final state = _evaluate(
        canManageShift: true,
        shift: _shift(openedBy: 'user-9'),
        userId: 'user-1',
      );

      expect(state.mode, OpenShiftGateMode.otherCashier);
      expect(state.canForceClose, isTrue);
    });

    test('register belum dipilih → registerProblem', () {
      final state = _evaluate(register: null, shift: null);

      expect(state.mode, OpenShiftGateMode.registerProblem);
      expect(state.blocksPos, isTrue);
    });

    test('register tidak aktif → registerProblem', () {
      final state = _evaluate(register: _inactiveRegister, shift: null);

      expect(state.mode, OpenShiftGateMode.registerProblem);
      expect(state.blocksPos, isTrue);
    });

    test('shift terbuka pada register lain → mismatch', () {
      final state = _evaluate(
        shift: _shift(registerId: 'reg-9'),
        otherCashierName: null,
      );

      expect(state.mode, OpenShiftGateMode.mismatch);
      expect(state.blocksPos, isTrue);
    });

    test('gagal memuat shift → error, POS tidak diblokir', () {
      final state = _evaluate(error: 'timeout');

      expect(state.mode, OpenShiftGateMode.error);
      expect(state.blocksPos, isFalse);
      expect(state.isVisible, isTrue);
    });

    test('masih memuat → loading dan belum menampilkan apa pun', () {
      final state = _evaluate(registerLoaded: false);

      expect(state.mode, OpenShiftGateMode.loading);
      expect(state.isVisible, isFalse);
      expect(state.blocksPos, isFalse);
    });
  });
}
