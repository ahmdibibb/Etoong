import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../models/cash_shift.dart';
import '../screens/shift_close_flow_sheet.dart';
import 'cash_shift_movement_sheet.dart';

class CashShiftActiveCard extends ConsumerWidget {
  const CashShiftActiveCard({
    super.key,
    required this.shift,
    required this.canClose,
    required this.canForceClose,
    required this.canMovement,
    required this.currentUserId,
  });

  final CashShift shift;
  final bool canClose;
  final bool canForceClose;
  final bool canMovement;
  final String? currentUserId;

  /// Menutup shift orang lain adalah penutupan paksa: butuh `shift.manage`.
  ///
  /// Server (`close_cash_shift_v3`) memakai `opened_by IS NOT DISTINCT FROM
  /// actor`; shift tanpa pemilik (`opened_by` NULL) karena itu bukan "milik
  /// sendiri" dan wajib `shift.manage`.
  bool get _canCloseThisShift => _isForcedClose ? canForceClose : canClose;

  /// `true` bila shift ini bukan milik pengguna aktif, termasuk shift lama yang
  /// `opened_by`-nya kosong.
  bool get _isForcedClose {
    final openedBy = shift.openedBy;
    return openedBy == null || openedBy != currentUserId;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppColors.revenueGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shift.shiftNumber,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Dibuka ${AppDateFormat.dateTimeShortId.format(shift.openedAt)}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  shift.statusLabel,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Uang seharusnya di laci',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 11,
            ),
          ),
          Text(
            CurrencyFormatter.format(shift.computedExpectedCash),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 20,
            runSpacing: 8,
            children: [
              _metric('Modal awal', shift.openingCash),
              _metric('Penjualan tunai', shift.cashSales),
              _metric('Non-tunai', shift.nonCashSales),
              _metric('Kas masuk', shift.cashInTotal),
              _metric('Kas keluar', shift.cashOutTotal),
              if (shift.priorShiftVoidCash > 0)
                _metric('Pembatalan dari shift lain', shift.priorShiftVoidCash),
              _metric('Transaksi', shift.transactionCount, isCount: true),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final movementRow = Row(
                children: [
                  Expanded(child: _movementButton(context, ref, 'cash_in')),
                  const SizedBox(width: 8),
                  Expanded(child: _movementButton(context, ref, 'cash_out')),
                ],
              );
              final closeButton = _closeButton(context);
              final showClose = _canCloseThisShift;

              if (constraints.maxWidth < 440) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (canMovement) movementRow,
                    if (canMovement && showClose) const SizedBox(height: 8),
                    if (showClose) closeButton,
                  ],
                );
              }

              return Row(
                children: [
                  if (canMovement) Expanded(flex: 2, child: movementRow),
                  if (canMovement && showClose) const SizedBox(width: 8),
                  if (showClose) Expanded(child: closeButton),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _metric(String label, int value, {bool isCount = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.65),
            fontSize: 10,
          ),
        ),
        Text(
          isCount ? '$value' : CurrencyFormatter.format(value),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _movementButton(BuildContext context, WidgetRef ref, String type) {
    final isCashIn = type == 'cash_in';
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: BorderSide(color: Colors.white.withValues(alpha: 0.4)),
      ),
      onPressed: () => _openMovementSheet(context, ref, type),
      icon: Icon(isCashIn ? Icons.add : Icons.remove, size: 16),
      label: Text(isCashIn ? 'Kas masuk' : 'Kas keluar'),
    );
  }

  Widget _closeButton(BuildContext context) {
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.goldBase,
      ),
      onPressed: () => _openCloseSheet(context, shift),
      icon: const Icon(Icons.lock_outline, size: 16),
      label: Text(_isForcedClose ? 'Tutup paksa' : 'Tutup shift'),
    );
  }

  Future<void> _openMovementSheet(
    BuildContext context,
    WidgetRef ref,
    String type,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => CashShiftMovementSheet(shift: shift, type: type),
    );
  }

  Future<void> _openCloseSheet(BuildContext context, CashShift shift) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ShiftCloseFlowSheet(shift: shift),
    );
  }
}
