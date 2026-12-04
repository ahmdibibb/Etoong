import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../providers/settings_provider.dart';
import '../../../services/receipt/shift_close_report_printer.dart';
import '../../../services/shift_close_report_pdf_service.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';
import '../../../features/cash_shift/models/cash_shift.dart';
import '../../../features/cash_shift/models/shift_close_report.dart';
import '../../../features/cash_shift/providers/cash_shift_providers.dart';
import '../../../features/cash_shift/widgets/close_report_view.dart';

/// Detail shift dari ringkasan server, termasuk koreksi setelah tutup.
/// Snapshot shift tertutup tidak berubah; koreksi tampil sebagai blok terpisah.
class CloseReportDetailSheet extends ConsumerWidget {
  const CloseReportDetailSheet({super.key, required this.shiftId});

  final String shiftId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(shiftSummaryProvider(shiftId));
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Detail buka & tutup kasir',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: summaryAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, _) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    errorCode(error) == '42501'
                        ? 'Anda tidak punya izin melihat ringkasan kasir ini.'
                        : userMessage(error),
                    style: const TextStyle(color: AppColors.error),
                  ),
                ),
                data: (summary) => ListView(
                  shrinkWrap: true,
                  children: [
                    Text(
                      '${summary.shiftNumber} · ${summary.statusLabel} · '
                      '${AppDateFormat.dateTimeShortId.format(DateRange.toJakarta(summary.openedAt))} WIB',
                    ),
                    const SizedBox(height: 12),
                    _shiftNumbers(summary),
                    _corrections(summary),
                    if (!summary.isOpen) _reprintSection(context, ref),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Cetak ulang memakai `get_shift_close_report`: laporan beku apa adanya,
  /// ditambah blok koreksi setelah tutup yang terpisah. Shift yang ditutup
  /// sebelum PK-02 tidak punya laporan; tombolnya jujur menyatakan itu.
  Widget _reprintSection(BuildContext context, WidgetRef ref) {
    final reportAsync = ref.watch(shiftCloseReportProvider(shiftId));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        const Divider(),
        const Text(
          'Laporan tutup kasir',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        reportAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: LinearProgressIndicator(),
          ),
          error: (error, _) => Text(
            errorCode(error) == '42501'
                ? 'Anda tidak punya izin mencetak laporan ini.'
                : userMessage(error),
            style: const TextStyle(fontSize: 11, color: AppColors.error),
          ),
          data: (envelope) {
            if (!envelope.reportAvailable || envelope.report == null) {
              return const Text(
                'Laporan belum tersedia saat kasir ini ditutup. Tidak bisa dicetak ulang.',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              );
            }
            final report = envelope.report!;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CloseReportView(report: report, compact: true),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => _printThermal(context, ref, envelope),
                      icon: const Icon(Icons.print_outlined, size: 16),
                      label: const Text('Cetak ulang laporan'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => ShiftCloseReportPdfService.export(
                        report,
                        corrections: envelope.postCloseCorrections,
                      ),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                      label: const Text('PDF laporan'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () =>
                          ShiftCloseReportPdfService.exportItemsSold(report),
                      icon: const Icon(Icons.list_alt_outlined, size: 16),
                      label: const Text('PDF barang terjual'),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _printThermal(
    BuildContext context,
    WidgetRef ref,
    ShiftCloseReportEnvelope envelope,
  ) async {
    final settings = ref.read(settingsProvider);
    final ok = await ShiftCloseReportPrinter.printBluetooth(
      envelope.report!,
      settings,
      corrections: envelope.postCloseCorrections,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Laporan dikirim ke printer.'
              : 'Cetak gagal. Periksa printer lalu coba lagi.',
        ),
      ),
    );
  }

  Widget _shiftNumbers(CashShift summary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CashShiftDetailRow('Modal awal', summary.openingCash),
        CashShiftDetailRow('Penjualan tunai', summary.cashSales),
        CashShiftDetailRow('Penjualan non-tunai', summary.nonCashSales),
        CashShiftDetailRow('Kas masuk', summary.cashInTotal),
        CashShiftDetailRow('Kas keluar', -summary.cashOutTotal),
        if (summary.priorShiftVoidCash > 0)
          CashShiftDetailRow(
            'Pembatalan dari sesi kasir lain',
            -summary.priorShiftVoidCash,
          ),
        const Divider(),
        if (summary.expectedCash case final amount?)
          CashShiftDetailRow('Uang seharusnya', amount, bold: true),
        if (summary.closingCash case final amount?)
          CashShiftDetailRow('Uang dihitung', amount),
        if (summary.cashDifference case final amount?)
          CashShiftDetailRow('Selisih', amount, bold: true),
        if (summary.expectedCash == null)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Rincian kasir tidak tersedia.',
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
          ),
      ],
    );
  }

  Widget _corrections(CashShift summary) {
    final corrections = summary.postCloseCorrections;
    if (corrections == null || corrections.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        const Divider(),
        const SizedBox(height: 4),
        const Text(
          'Koreksi setelah tutup',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(
          '${corrections.count} koreksi · efek kas '
          '${CurrencyFormatter.format(corrections.cashEffect)}',
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 6),
        for (final item in corrections.items)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.typeLabel,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        AppDateFormat.dateTimeShortId.format(item.occurredAt),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      if (item.reason != null && item.reason!.isNotEmpty)
                        Text(
                          item.reason!,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      CurrencyFormatter.format(item.amount),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class CashShiftDetailRow extends StatelessWidget {
  const CashShiftDetailRow(
    this.label,
    this.value, {
    super.key,
    this.bold = false,
  });

  final String label;
  final int value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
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
                CurrencyFormatter.format(value),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
