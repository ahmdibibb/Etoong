import 'dart:async';

import 'package:etoong/config/permissions.dart';
import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/features/cash_shift/providers/cash_register_status_provider.dart';
import 'package:etoong/features/cash_shift/providers/cash_shift_providers.dart';
import 'package:etoong/features/devices/models/device_models.dart';
import 'package:etoong/features/devices/providers/device_providers.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/rbac_provider.dart';
import 'package:etoong/providers/register_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _cashierPermissions = {
  Perm.posSell,
  Perm.shiftOpen,
  Perm.shiftClose,
  Perm.shiftCashMovement,
};

const _register = Register(
  id: 'laci-a',
  storeId: 'toko-a',
  code: 'REG-01',
  name: 'Laci Utama',
  isActive: true,
);

const _otherRegister = Register(
  id: 'laci-b',
  storeId: 'toko-a',
  code: 'REG-02',
  name: 'Laci Dua',
  isActive: true,
);

const _inactiveRegister = Register(
  id: 'laci-c',
  storeId: 'toko-a',
  code: 'REG-03',
  name: 'Laci Tiga',
  isActive: false,
);

CashShift _shift({
  String registerId = 'laci-a',
  String storeId = 'toko-a',
  String status = 'open',
  String openedBy = 'kasir-aktif',
}) => CashShift(
  id: 'kasir-a',
  storeId: storeId,
  registerId: registerId,
  shiftNumber: 'SH-001',
  status: status,
  openedBy: openedBy,
  openingCash: 0,
  openedAt: DateTime(2026, 11, 26),
);

class _Access extends StoreAccessNotifier {
  _Access(this._build);
  final Future<StoreAccess> Function() _build;

  @override
  Future<StoreAccess> build() => _build();
}

class _Selected extends SelectedRegisterNotifier {
  _Selected(this._build);
  final Future<Register?> Function() _build;

  @override
  Future<Register?> build() => _build();
}

class _Shift extends ActiveShiftNotifier {
  _Shift(this._build);
  final Future<CashShift?> Function() _build;

  @override
  Future<CashShift?> build() => _build();
}

ProviderContainer _container({
  Future<StoreAccess> Function()? access,
  Future<List<Register>> Function()? registers,
  Future<Register?> Function()? selection,
  Future<CashShift?> Function()? shift,
  DeviceRoster? roster,
}) => ProviderContainer(
  retry: (_, _) => null,
  overrides: [
    currentUserIdProvider.overrideWithValue('kasir-aktif'),
    deviceTokenProvider.overrideWith(
      (_) async => roster == null ? null : 'token-uji',
    ),
    if (roster != null) deviceRosterProvider.overrideWith((_) async => roster),
    storeAccessProvider.overrideWith(
      () => _Access(
        access ??
            () async => const StoreAccess(
              role: 'kasir',
              permissions: _cashierPermissions,
            ),
      ),
    ),
    authorizedRegistersProvider.overrideWith(
      (_) => (registers ?? () async => [_register])(),
    ),
    selectedRegisterProvider.overrideWith(
      () => _Selected(selection ?? () async => _register),
    ),
    activeShiftProvider.overrideWith(() => _Shift(shift ?? () async => null)),
  ],
);

/// Tunggu semua provider async selesai (termasuk galat) lalu baca status.
///
/// Status adalah `Provider` biasa; ia perlu dihitung ulang setelah AsyncValue
/// berubah, jadi semua future diselesaikan lebih dulu sebelum dibaca sekali.
Future<CashRegisterStatus> _settle(
  ProviderContainer container, [
  Object? pending,
]) async {
  await Future.wait<void>([
    container
        .read(storeAccessProvider.future)
        .then<void>((_) {}, onError: (_) {}),
    container
        .read(authorizedRegistersProvider.future)
        .then<void>((_) {}, onError: (_) {}),
    container
        .read(selectedRegisterProvider.future)
        .then<void>((_) {}, onError: (_) {}),
    container
        .read(activeShiftProvider.future)
        .then<void>((_) {}, onError: (_) {}),
  ]);
  await Future<void>.delayed(Duration.zero);
  return container.read(cashRegisterStatusProvider);
}

void main() {
  test('laci yang dibuka orang lain menahan pembayaran', () async {
    final container = _container(
      shift: () async => _shift(openedBy: 'kasir-lain'),
    );
    addTearDown(container.dispose);
    final status = await _settle(container);
    expect(status.mode.name, 'openByOther');
    expect(status.needsOpening, isFalse);
    expect(status.paymentBlockReason(canManageRegisters: false), isNotNull);
  });

  test('nama pembuka diambil dari roster cabang perangkat', () async {
    final container = _container(
      shift: () async => _shift(openedBy: 'kasir-lain'),
      roster: (
        storeId: 'toko-a',
        employees: const [
          DeviceEmployee(employeeId: 'kasir-lain', name: 'Nina', locked: false),
        ],
      ),
    );
    addTearDown(container.dispose);
    await container.read(deviceTokenProvider.future);
    await container.read(deviceRosterProvider.future);
    final status = await _settle(container);
    expect(status.openerName, 'Nina');
    expect(
      status.occupiedMessage(canClose: false),
      'Laci masih dibuka oleh Nina. Minta Kasir, Manajer, atau Pemilik menutup kasir.',
    );
  });

  test('akses masih dimuat -> loading', () {
    final container = _container(access: () => Completer<StoreAccess>().future);
    addTearDown(container.dispose);
    expect(
      container.read(cashRegisterStatusProvider).mode,
      CashRegisterMode.loading,
    );
  });

  test('akses gagal -> error', () async {
    final container = _container(
      access: () => Future<StoreAccess>.error(StateError('akses')),
    );
    addTearDown(container.dispose);
    final status = await _settle(
      container,
      container.read(storeAccessProvider.future),
    );
    expect(status.mode, CashRegisterMode.error);
  });

  test('tanpa izin laci -> noPermission', () async {
    final container = _container(
      access: () async => const StoreAccess(role: 'gudang', permissions: {}),
    );
    addTearDown(container.dispose);
    final status = await _settle(
      container,
      container.read(storeAccessProvider.future),
    );
    expect(status.mode, CashRegisterMode.noPermission);
    expect(status.paymentBlockReason(canManageRegisters: false), isNotNull);
  });

  test('nol laci aktif -> noActive dan pesan berbeda per izin', () async {
    final container = _container(registers: () async => const []);
    addTearDown(container.dispose);
    final status = await _settle(
      container,
      container.read(authorizedRegistersProvider.future),
    );
    expect(status.mode, CashRegisterMode.noActive);
    expect(status.needsOpening, isFalse);
    expect(
      status.paymentBlockReason(canManageRegisters: true),
      'Belum ada laci aktif di cabang ini.',
    );
    expect(
      status.paymentBlockReason(canManageRegisters: false),
      'Belum ada laci aktif. Hubungi Pemilik atau Manajer.',
    );
  });

  test('semua laci nonaktif tetap noActive', () async {
    final container = _container(
      registers: () async => const [_inactiveRegister],
    );
    addTearDown(container.dispose);
    final status = await _settle(
      container,
      container.read(authorizedRegistersProvider.future),
    );
    expect(status.mode, CashRegisterMode.noActive);
  });

  test('beberapa laci tanpa pilihan -> unselected', () async {
    final container = _container(
      registers: () async => const [_register, _otherRegister],
      selection: () async => null,
    );
    addTearDown(container.dispose);
    final status = await _settle(
      container,
      container.read(selectedRegisterProvider.future),
    );
    expect(status.mode, CashRegisterMode.unselected);
    expect(
      status.paymentBlockReason(
        canManageRegisters: false,
        canSelectRegister: false,
      ),
      'Minta Manajer memilih laci perangkat ini.',
    );
    expect(
      status.paymentBlockReason(
        canManageRegisters: false,
        canSelectRegister: true,
      ),
      'Pilih laci di Pengaturan › Perangkat ini.',
    );
  });

  test('laci terpilih nonaktif -> unselected', () async {
    final container = _container(selection: () async => _inactiveRegister);
    addTearDown(container.dispose);
    final status = await _settle(
      container,
      container.read(selectedRegisterProvider.future),
    );
    expect(status.mode, CashRegisterMode.unselected);
  });

  test('laci siap tanpa kasir terbuka -> closed', () async {
    final container = _container();
    addTearDown(container.dispose);
    final status = await _settle(
      container,
      container.read(activeShiftProvider.future),
    );
    expect(status.mode, CashRegisterMode.closed);
    expect(status.register?.id, _register.id);
    expect(status.needsOpening, isTrue);
  });

  test('kasir terbuka di laci lain -> closed untuk laci ini', () async {
    final container = _container(
      shift: () async => _shift(registerId: 'laci-b'),
    );
    addTearDown(container.dispose);
    final status = await _settle(
      container,
      container.read(activeShiftProvider.future),
    );
    expect(status.mode, CashRegisterMode.closed);
  });

  test('kasir terbuka di cabang lain -> closed', () async {
    final container = _container(shift: () async => _shift(storeId: 'toko-b'));
    addTearDown(container.dispose);
    final status = await _settle(
      container,
      container.read(activeShiftProvider.future),
    );
    expect(status.mode, CashRegisterMode.closed);
  });

  test('kasir sudah ditutup -> closed', () async {
    final container = _container(shift: () async => _shift(status: 'closed'));
    addTearDown(container.dispose);
    final status = await _settle(
      container,
      container.read(activeShiftProvider.future),
    );
    expect(status.mode, CashRegisterMode.closed);
  });

  test(
    'kasir terbuka di laci terpilih -> open membawa laci dan kasir',
    () async {
      final container = _container(shift: () async => _shift());
      addTearDown(container.dispose);
      final status = await _settle(
        container,
        container.read(activeShiftProvider.future),
      );
      expect(status.mode, CashRegisterMode.open);
      expect(status.register?.id, _register.id);
      expect(status.shift?.id, 'kasir-a');
      expect(status.needsOpening, isFalse);
      expect(status.paymentBlockReason(canManageRegisters: false), isNull);
    },
  );

  test('daftar laci gagal -> error', () async {
    final container = _container(
      registers: () => Future<List<Register>>.error(StateError('laci')),
    );
    addTearDown(container.dispose);
    final status = await _settle(
      container,
      container.read(authorizedRegistersProvider.future),
    );
    expect(status.mode, CashRegisterMode.error);
  });

  test('kasir aktif gagal dimuat -> error', () async {
    final container = _container(
      shift: () => Future<CashShift?>.error(StateError('kasir')),
    );
    addTearDown(container.dispose);
    final status = await _settle(
      container,
      container.read(activeShiftProvider.future),
    );
    expect(status.mode, CashRegisterMode.error);
  });

  test('kasir aktif masih dimuat -> loading', () async {
    final container = _container(shift: () => Completer<CashShift?>().future);
    addTearDown(container.dispose);
    expect(
      container.read(cashRegisterStatusProvider).mode,
      CashRegisterMode.loading,
    );
  });
}
