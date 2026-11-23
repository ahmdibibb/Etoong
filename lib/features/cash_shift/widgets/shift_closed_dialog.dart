import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/app_theme.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../services/receipt/shift_close_report_printer.dart';
import '../../../services/shift_close_report_pdf_service.dart';
import '../models/cash_shift.dart';
import '../models/shift_close_report.dart';
import 'shift_close_report_view.dart';

/// Dialog hasil akhir. Semua angka & cetakan berasal dari `close_report` yang
/// dikembalikan server pada respons final.
class ShiftClosedDialog extends ConsumerWidget {
  const ShiftClosedDialog({
    super.key,
    required this.shift,
    required this.report,
    required this.finalDiffersFromPreview,
    required this.preview,
    required this.printReport,
    required this.printItems,
  });

  final CashShift shift;
  final ShiftCloseReport? report;
  final bool finalDiffersFromPreview;
  final ShiftClosePreview? preview;
  final bool printReport;
  final bool printItems;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final printable = report != null;

    return AlertDialog(
      title: const Text('Shift ditutup'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (finalDiffersFromPreview)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.warningSurface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Angka final berbeda dari pratinjau: kas seharusnya '
                    '${CurrencyFormatter.format(preview?.expectedCash ?? 0)} → '
                    '${CurrencyFormatter.format(report?.cash.expectedCash ?? 0)}, '
                    'selisih '
                    '${CurrencyFormatter.format(preview?.cashDifference ?? 0)} → '
                    '${CurrencyFormatter.format(report?.cash.cashDifference ?? 0)}. '
                    'Laporan dan cetakan memakai angka final ini.',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.warningOn,
                    ),
                  ),
                ),
              if (report == null)
                const Text(
                  'Server tidak mengembalikan laporan. Gunakan "Cetak ulang" '
                  'dari riwayat shift setelah aplikasi dimuat ulang.',
                  style: TextStyle(fontSize: 12),
                )
              else
                ShiftCloseReportView(report: report!, compact: true),
              if (!printable) const SizedBox.shrink(),
            ],
          ),
        ),
      ),
      actions: [
        if (printable) ...[
          TextButton(
            onPressed: () async {
              final ok = await ShiftCloseReportPrinter.printBluetooth(
                report!,
                settings,
              );
              if (context.mounted && !ok) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Cetak gagal. Shift tetap tertutup — cetak ulang dari '
                      'riwayat shift.',
                    ),
                  ),
                );
              }
            },
            child: const Text('Cetak thermal'),
          ),
          TextButton(
            onPressed: () => ShiftCloseReportPdfService.export(report!),
            child: const Text('PDF'),
          ),
          if (printItems)
            TextButton(
              onPressed: () =>
                  ShiftCloseReportPdfService.exportItemsSold(report!),
              child: const Text('PDF barang terjual'),
            ),
        ],
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Selesai'),
        ),
      ],
    );
  }
}
