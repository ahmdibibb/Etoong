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
}) {
  if (userId == null) {
    return 'Sesi login telah berakhir. Silakan login ulang.';
  }
  if (register == null) {
    return 'Pilih register di menu Shift Kasir sebelum menerima pembayaran.';
  }
  if (!register.isActive) return 'Register yang dipilih sudah tidak aktif.';
  if (shift == null || !shift.isOpen) {
    return 'Buka shift pada register yang dipilih sebelum menerima pembayaran.';
  }
  if (shift.registerId != register.id) {
    return 'Shift aktif tidak sesuai dengan register yang dipilih.';
  }
  if (shift.openedBy != userId) {
    return 'Shift register ini dibuka oleh kasir lain.';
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
