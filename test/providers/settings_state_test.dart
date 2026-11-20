import 'dart:io';

import 'package:etoong/providers/settings_provider.dart';
import 'package:flutter_test/flutter_test.dart';

/// Field dekoratif yang dulu disimpan tetapi tidak pernah dibaca total,
/// struk, atau kasir. Setelah UI-nya dihapus, field dan kunci prefs-nya
/// ikut dibuang supaya tidak ada state tanpa pembaca kedua.
const _decorative = <String>[
  'dineInEnabled',
  'takeAwayEnabled',
  'deliveryEnabled',
  'openingHours',
  'qrisEnabled',
  'transferEnabled',
  'selfPickupEnabled',
  'courierEnabled',
  'standardDeliveryFee',
  'taxInclusive',
  'serviceFeeEnabled',
  'serviceFeeName',
  'serviceFeeRate',
  'packagingFeeEnabled',
  'packagingFeeName',
  'packagingFeeAmount',
];

void main() {
  test('field dekoratif tidak lagi ada di sumber SettingsState', () {
    final source = File(
      'lib/providers/settings_provider.dart',
    ).readAsStringSync();

    for (final name in _decorative) {
      expect(source, isNot(contains(name)), reason: name);
    }
  });

  test('mutator lama hilang, penyimpan rekening tetap ada', () {
    final source = File(
      'lib/providers/settings_provider.dart',
    ).readAsStringSync();

    expect(source, contains('Future<bool> updateBankAccount('));
    expect(source, isNot(contains('updateOrderMethods')));
    expect(source, isNot(contains('updateShippingMethods')));
    expect(source, isNot(contains('updatePaymentMethods')));
  });

  test('rekening transfer tetap ada di state dan bisa diubah', () {
    final state =
        SettingsState(
          storeName: 'Toko A',
          storeAddress: 'Jl. A',
          storePhone: '0812',
          taxEnabled: true,
          taxName: 'PPN',
          taxRate: 11,
          receiptType: 'Pembayaran',
        ).copyWith(
          bankName: 'BCA',
          bankAccount: '1234567890',
          bankAccountHolder: 'ETOONG JAYA',
        );

    expect(state.bankName, 'BCA');
    expect(state.bankAccount, '1234567890');
    expect(state.bankAccountHolder, 'ETOONG JAYA');
  });
}
