import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../models/shift_close_report.dart';

/// Tampilan satu laporan tutup kasir.
///
/// Dipakai **dua kali** dengan data yang berbeda sumbernya:
/// 1. pratinjau (`preview_shift_close`) — belum ada angka final;
/// 2. cetak ulang / hasil akhir (`close_report` beku dari respons v3 atau
///    `get_shift_close_report`).
///
/// Widget ini tidak pernah menghitung ulang nominal: semua angka berasal dari
/// [report]. Dengan begitu tampilan dan cetakan tidak bisa menyimpang dari
/// angka yang disimpan server.
class CloseReportView extends StatelessWidget {
  const CloseReportView({
    super.key,
    required this.report,
    this.postCloseCorrections,
    this.showItemsSold = true,
    this.showVoids = true,
    this.showExpenses = true,
    this.showSavedOrders = true,
    this.compact = false,
  });

  final ShiftCloseReport report;

  /// Koreksi setelah tutup hanya ada pada cetak ulang; dicetak terpisah dan
  /// tidak menyatu dengan angka beku.
  final PostCloseCorrectionsView? postCloseCorrections;

  final bool showItemsSold;
  final bool showVoids;
  final bool showExpenses;
  final bool showSavedOrders;

  /// `true` di dalam sheet sempit (ponsel): jarak lebih rapat.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final shift = report.shift;
    final cash = report.cash;
    final gap = compact ? 10.0 : 14.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(shift),
        SizedBox(height: gap),
        _sectionTitle('Kas'),
        _row('Modal awal', cash.openingCash),
        _row('Penjualan tunai', cash.cashSales),
        _row('Kas masuk', cash.cashInTotal),
        _row('Kas keluar', -cash.cashOutTotal),
        if (cash.priorShiftVoidCash > 0)
          _row('Pembatalan dari sesi kasir lain', -cash.priorShiftVoidCash),
        const Divider(height: 16),
        _row('Kas seharusnya', cash.expectedCash, bold: true),
        _row('Kas dihitung', cash.closingCash, bold: true),
        _row(
          'Selisih',
          cash.cashDifference,
          bold: true,
          color: cash.hasDifference ? AppColors.error : AppColors.success,
        ),
        if (cash.hasDifference && (cash.differenceReason ?? '').isNotEmpty)
          _note('Alasan selisih: ${cash.differenceReason}'),
        if ((cash.closingNotes ?? '').isNotEmpty)
          _note('Catatan: ${cash.closingNotes}'),
        SizedBox(height: gap),
        _sectionTitle('Pendapatan per metode'),
        for (final method in report.payments.methods)
          _row('${method.method} (${method.count}x)', method.gross),
        _row('Total pajak', report.payments.totalTax),
        if (showExpenses) ...[
          SizedBox(height: gap),
          _sectionTitle('Pengeluaran'),
          _row('Dana laci', report.expenses.drawerTotal),
          _row('Non-laci', report.expenses.nonDrawerTotal),
          for (final item in report.expenses.items)
            _subRow(
              '${item.category ?? 'Tanpa kategori'}'
              '${(item.description ?? '').isEmpty ? '' : ' · ${item.description}'}',
              item.amount,
            ),
          if (report.expenses.attributedOnly)
            _note(
              'Hanya pengeluaran yang dicatat pada sesi kasir ini yang dihitung.',
            ),
        ],
        SizedBox(height: gap),
        _sectionTitle('Kas masuk / keluar'),
        if (report.cashMovements.isEmpty)
          _note('Tidak ada kas masuk atau keluar pada sesi ini.')
        else
          for (final movement in report.cashMovements)
            _subRow(
              '${movement.isCashIn ? 'Masuk' : 'Keluar'}'
              '${(movement.reason ?? '').isEmpty ? '' : ' · ${movement.reason}'}'
              '${movement.fromExpense ? ' (pengeluaran)' : ''}',
              movement.isCashIn ? movement.amount : -movement.amount,
            ),
        if (showVoids) ...[
          SizedBox(height: gap),
          _sectionTitle('Pembatalan'),
          _row('Tunai dibatalkan', report.voids.voidedCashTotal),
          _row('Dari sesi kasir lain', report.voids.priorShiftVoidCash),
          if (report.voids.items.isEmpty)
            _note('Tidak ada pembatalan.')
          else
            for (final item in report.voids.items)
              _subRow(
                '${item.invoiceNumber}'
                '${item.carried ? ' (sesi kasir lain)' : ''}'
                '${(item.voidReason ?? '').isEmpty ? '' : ' · ${item.voidReason}'}',
                -item.totalAmount,
              ),
        ],
        if (showItemsSold) ...[
          SizedBox(height: gap),
          _sectionTitle('Barang & jasa terjual'),
          if (report.itemsSold.isEmpty)
            _note('Belum ada barang terjual pada sesi ini.')
          else ...[
            for (final line in report.itemsSold.lines)
              _subRow(
                '${line.productName}${line.isService ? ' (jasa)' : ''}',
                line.subtotal,
                trailing: '${line.quantity}x',
              ),
            const Divider(height: 16),
            _row(
              'Total ${report.itemsSold.totalQuantity} item',
              report.itemsSold.totalSubtotal,
              bold: true,
            ),
          ],
        ],
        SizedBox(height: gap),
        _row('Transaksi selesai', cash.transactionCount, isCount: true),
        if (showSavedOrders) ...[
          _row(
            'Pesanan tersimpan (${report.savedOrders.label})',
            report.savedOrders.syncedCount,
            isCount: true,
          ),
          if (report.savedOrders.hasOrders)
            _subRow('Nilai pesanan tersimpan', report.savedOrders.syncedTotal),
        ],
        if (report.notes.isNotEmpty) ...[
          SizedBox(height: gap),
          for (final note in report.notes) _note(note),
        ],
        if (postCloseCorrections != null && !postCloseCorrections!.isEmpty) ...[
          SizedBox(height: gap),
          const Divider(),
          _sectionTitle('Koreksi setelah tutup'),
          _note(
            'Terjadi setelah kasir ditutup. Angka laporan di atas tidak berubah.',
          ),
          for (final item in postCloseCorrections!.items)
            _subRow(
              '${item.typeLabel}'
              '${(item.reason ?? '').isEmpty ? '' : ' · ${item.reason}'}',
              item.cashImpact,
            ),
          _row(
            'Efek kas koreksi',
            postCloseCorrections!.cashEffect,
            bold: true,
          ),
        ],
      ],
    );
  }

  Widget _header(ShiftCloseHeader shift) {
    final storeName = (shift.storeName ?? '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (storeName.isNotEmpty)
          Text(
            storeName,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        if ((shift.storeAddress ?? '').isNotEmpty)
          Text(
            shift.storeAddress!,
            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
        if ((shift.storePhone ?? '').isNotEmpty)
          Text(
            'Telp: ${shift.storePhone}',
            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
        const SizedBox(height: 6),
        const Text(
          'Laporan tutup kasir',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        if ((shift.registerName ?? '').isNotEmpty)
          Text(
            'Laci: ${shift.registerName}'
            '${(shift.registerCode ?? '').isEmpty ? '' : ' (${shift.registerCode})'}',
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        Text('Dibuka oleh: ${shift.openedByName ?? 'Tidak tercatat'}'),
        Text('Ditutup oleh: ${shift.closedByName ?? 'Tidak tercatat'}'),
        if (shift.openedAt != null)
          Text(
            'Buka: ${AppDateFormat.dateTimeShortId.format(shift.openedAt!)}',
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        if (shift.closedAt != null)
          Text(
            'Tutup: ${AppDateFormat.dateTimeShortId.format(shift.closedAt!)}',
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
      ],
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _row(
    String label,
    int value, {
    bool bold = false,
    Color? color,
    bool isCount = false,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 1.5 : 2.5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                isCount ? '$value' : CurrencyFormatter.format(value),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                  color: color ?? AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _subRow(String label, int value, {String? trailing}) {
    return Padding(
      padding: EdgeInsets.only(
        left: 10,
        top: compact ? 1 : 2,
        bottom: compact ? 1 : 2,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          if (trailing != null) ...[
            Text(
              trailing,
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                CurrencyFormatter.format(value),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _note(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 2),
      child: Text(
        text,
        style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
      ),
    );
  }
}
