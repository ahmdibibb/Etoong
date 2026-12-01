import 'package:flutter/material.dart';

import '../../features/cash_shift/models/cash_shift.dart';
import '../../models/register.dart';
import '../../models/transaction.dart';
import '../../providers/settings_provider.dart';
import '../../services/receipt_service.dart';

Future<void> persistSavedOrderBeforeClearingCart({
  required Future<void> Function() persist,
  required void Function() clearCart,
}) async {
  await persist();
  clearCart();
}

String? checkoutRegisterShiftBlockReason({
  required Register? register,
  required CashShift? shift,
  required String? userId,
  bool canSelectRegister = false,
}) {
  if (userId == null) {
    return 'Sesi login telah berakhir. Silakan login ulang.';
  }
  if (register == null || !register.isActive) {
    return canSelectRegister
        ? 'Pilih laci di Pengaturan › Perangkat ini.'
        : 'Minta Manajer memilih laci perangkat ini.';
  }
  if (shift == null ||
      !shift.isOpen ||
      shift.registerId != register.id ||
      shift.storeId != register.storeId) {
    return 'Buka kasir dulu sebelum menerima pembayaran.';
  }
  if (shift.openedBy != userId) {
    return 'Tutup kasir dulu untuk mulai kasir baru.';
  }
  return null;
}

Future<bool> runCheckoutWhenAuthorized({
  required String? blockReason,
  required Future<void> Function() checkout,
}) async {
  if (blockReason != null) return false;
  await checkout();
  return true;
}

typedef CheckoutReceiptPresenter =
    void Function(
      BuildContext context,
      Transaction transaction,
      String method,
      SettingsState settings, {
      int? receivedAmount,
      int? changeAmount,
      bool isBill,
      String receiptType,
      bool isPreviewOnly,
      String? cashierName,
      String? orderName,
    });

void presentCanonicalCheckoutReceipt({
  required BuildContext context,
  required Transaction serverTransaction,
  required String method,
  required SettingsState settings,
  int? receivedAmount,
  int? changeAmount,
  String? cashierName,
  String? orderName,
  CheckoutReceiptPresenter? presenter,
}) {
  final showReceipt = presenter ?? ReceiptService.showReceiptDialog;
  showReceipt(
    context,
    serverTransaction,
    method,
    settings,
    receivedAmount: receivedAmount,
    changeAmount: changeAmount,
    isBill: false,
    receiptType: 'Pembayaran',
    isPreviewOnly: false,
    cashierName: cashierName,
    orderName: orderName,
  );
}
