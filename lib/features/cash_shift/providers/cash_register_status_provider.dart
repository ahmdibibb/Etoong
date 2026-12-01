import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/permissions.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../models/register.dart';
import '../../../utils/date_format.dart';
import '../../devices/providers/device_providers.dart';
import '../models/cash_shift.dart';
import 'cash_shift_providers.dart';

enum CashRegisterMode {
  loading,
  error,
  noPermission,
  noActive,
  unselected,
  closed,
  open,
  openByOther,
}

class CashRegisterStatus {
  const CashRegisterStatus(
    this.mode, {
    this.register,
    this.shift,
    this.openerName,
  });

  final CashRegisterMode mode;
  final Register? register;
  final CashShift? shift;
  final String? openerName;

  bool get needsOpening =>
      mode == CashRegisterMode.closed || mode == CashRegisterMode.unselected;

  String occupiedMessage({required bool canClose}) {
    final name = openerName ?? 'kasir lain';
    if (!canClose) {
      return 'Laci masih dibuka oleh $name. '
          'Minta Kasir, Manajer, atau Pemilik menutup kasir.';
    }
    final openedAt = shift?.openedAt;
    final since = openedAt == null
        ? ''
        : ' sejak ${AppDateFormat.timeHm.format(openedAt.toLocal())}';
    return 'Laci masih dibuka oleh $name$since. '
        'Tutup kasir dulu untuk mulai kasir baru.';
  }

  String? paymentBlockReason({
    required bool canManageRegisters,
    bool? canSelectRegister,
  }) => switch (mode) {
    CashRegisterMode.open => null,
    CashRegisterMode.openByOther => occupiedMessage(canClose: true),
    CashRegisterMode.loading => 'Status kasir masih dimuat.',
    CashRegisterMode.error => 'Status kasir gagal dimuat. Coba lagi.',
    CashRegisterMode.noPermission =>
      'Anda tidak punya izin menerima pembayaran.',
    CashRegisterMode.noActive =>
      canManageRegisters
          ? 'Belum ada laci aktif di cabang ini.'
          : 'Belum ada laci aktif. Hubungi Pemilik atau Manajer.',
    CashRegisterMode.unselected =>
      (canSelectRegister ?? canManageRegisters)
          ? 'Pilih laci di Pengaturan › Perangkat ini.'
          : 'Minta Manajer memilih laci perangkat ini.',
    CashRegisterMode.closed => 'Buka kasir dulu sebelum menerima pembayaran.',
  };
}

final cashRegisterStatusProvider = Provider<CashRegisterStatus>((ref) {
  final access = ref.watch(storeAccessProvider);
  if (access.isLoading) {
    return const CashRegisterStatus(CashRegisterMode.loading);
  }
  if (access.hasError) return const CashRegisterStatus(CashRegisterMode.error);
  if (![
    Perm.posSell,
    Perm.shiftOpen,
    Perm.shiftClose,
    Perm.shiftCashMovement,
    Perm.expensesRecord,
    Perm.reportsView,
    Perm.shiftManage,
  ].any((permission) => access.value?.can(permission) == true)) {
    return const CashRegisterStatus(CashRegisterMode.noPermission);
  }
  final registers = ref.watch(authorizedRegistersProvider);
  final selection = ref.watch(selectedRegisterProvider);
  if (registers.hasError || selection.hasError) {
    return const CashRegisterStatus(CashRegisterMode.error);
  }
  if (registers.isLoading || selection.isLoading) {
    return const CashRegisterStatus(CashRegisterMode.loading);
  }
  if (registers.value?.any((r) => r.isActive) != true) {
    return const CashRegisterStatus(CashRegisterMode.noActive);
  }
  final register = selection.value;
  if (register == null || !register.isActive) {
    return const CashRegisterStatus(CashRegisterMode.unselected);
  }
  final session = ref.watch(activeShiftProvider);
  if (session.hasError) return const CashRegisterStatus(CashRegisterMode.error);
  if (session.isLoading) {
    return const CashRegisterStatus(CashRegisterMode.loading);
  }
  final shift = session.value;
  if (shift != null &&
      shift.isOpen &&
      shift.registerId == register.id &&
      shift.storeId == register.storeId) {
    final user = ref.watch(currentUserIdProvider);
    if (user == null || shift.openedBy != user) {
      final roster = ref.watch(deviceTokenProvider).value == null
          ? null
          : ref.watch(deviceRosterProvider).asData?.value;
      final name = roster?.storeId == shift.storeId
          ? roster?.employees
                .where((e) => e.employeeId == shift.openedBy)
                .firstOrNull
                ?.name
                .trim()
          : null;
      return CashRegisterStatus(
        CashRegisterMode.openByOther,
        register: register,
        shift: shift,
        openerName: name == null || name.isEmpty ? null : name,
      );
    }
    return CashRegisterStatus(
      CashRegisterMode.open,
      register: register,
      shift: shift,
    );
  }
  return CashRegisterStatus(CashRegisterMode.closed, register: register);
});
