import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/idempotency.dart';
import '../../../utils/responsive.dart';
import '../../pin/models/pin_models.dart';
import '../../pin/providers/pin_providers.dart';
import '../../pin/widgets/pin_pad.dart';
import '../../../services/receipt/shift_close_report_printer.dart';
import '../../../services/shift_close_report_pdf_service.dart';
import '../models/cash_shift.dart';
import '../models/shift_close_report.dart';
import '../providers/cash_shift_providers.dart';
import '../widgets/shift_close_report_view.dart';

/// Alur tutup shift 4 langkah: **PIN → Hitung uang → Konfirmasi → Pratinjau**.
///
/// Aturan yang dijaga di sini:
/// - langkah 1–3 tidak menulis apa pun ke server; shift baru tertutup pada
///   tombol final di langkah 4;
/// - cetak memakai **respons final** (`close_report` dari v3), bukan pratinjau;
/// - bila angka final berbeda dari pratinjau, pengguna diberi tahu;
/// - bila server minta alasan selisih yang tadinya tidak perlu, alur kembali
///   ke langkah hitung uang;
/// - bila bukti PIN ditolak (`42501`), alur kembali ke langkah PIN **tanpa
///   menghapus** angka, alasan, atau catatan yang sudah diisi.
class ShiftCloseFlowSheet extends ConsumerStatefulWidget {
  const ShiftCloseFlowSheet({super.key, required this.shift});

  final CashShift shift;

  @override
  ConsumerState<ShiftCloseFlowSheet> createState() =>
      _ShiftCloseFlowSheetState();
}

enum _Step { pin, count, confirm, preview }

class _ShiftCloseFlowSheetState extends ConsumerState<ShiftCloseFlowSheet> {
  final _closingController = TextEditingController();
  final _reasonController = TextEditingController();
  final _notesController = TextEditingController();
  final _overrideController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  /// Dibuat sekali saat sheet dibuka supaya retry memakai kunci yang sama.
  final String _idempotencyKey = Idempotency.newKey('shift-close');

  _Step _step = _Step.pin;
  bool _verifyingPin = false;
  bool _submitting = false;
  bool _loadingPreview = false;
  String? _pinError;
  String? _banner;
  ShiftClosePreview? _preview;
  bool _printReport = true;
  bool _printItems = true;

  @override
  void dispose() {
    _closingController.dispose();
    _reasonController.dispose();
    _notesController.dispose();
    _overrideController.dispose();
    super.dispose();
  }

  /// Shift tanpa pemilik tercatat juga penutupan paksa: server memakai
  /// `opened_by IS NOT DISTINCT FROM actor`, sehingga `NULL` tidak pernah
  /// dianggap milik sendiri dan wajib `shift.manage`.
  bool get _isForcedClose {
    final openedBy = widget.shift.openedBy;
    return openedBy == null || openedBy != ref.read(currentUserIdProvider);
  }

  String get _pinPurpose =>
      _isForcedClose ? 'force_close_shift' : 'close_shift';

  int? get _closing => int.tryParse(_closingController.text.trim());

  CashShift get _summary =>
      ref.read(shiftSummaryProvider(widget.shift.id)).asData?.value ??
      widget.shift;

  /// Selisih menurut angka server (bukan rumus lokal).
  int? get _difference {
    final closing = _closing;
    if (closing == null) return null;
    return closing - _summary.computedExpectedCash;
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    // Penutupan paksa shift orang lain hanya untuk `shift.manage`. Layar
    // pemanggil sudah menyembunyikan tombolnya; guard ini menjaga sheet agar
    // tidak bisa dibuka lewat jalur lain.
    final forceCloseDenied =
        _isForcedClose && !canWidget(ref, Perm.shiftManage);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
          maxWidth: context.isTablet ? 560 : double.infinity,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(),
              const SizedBox(height: 8),
              if (forceCloseDenied)
                _bannerBox(
                  'Menutup shift milik kasir lain memerlukan izin mengelola '
                  'semua shift. Minta manajer menutup shift ini.',
                )
              else ...[
                if (_banner != null) ...[
                  _bannerBox(_banner!),
                  const SizedBox(height: 8),
                ],
                _body(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final stepIndex = _step.index + 1;
    final titles = const [
      'Verifikasi PIN',
      'Hitung uang laci',
      'Konfirmasi',
      'Pratinjau laporan',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Tutup Shift · ${widget.shift.shiftNumber}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Fleksibel: pada skala teks 2.0 label ini bisa lebih lebar dari
            // sisa ruang dan dulu menjepit judul sampai beberapa baris.
            Flexible(
              child: Text(
                'Langkah $stepIndex dari 4',
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          titles[_step.index],
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < 4; i++)
              Expanded(
                child: Container(
                  height: 3,
                  margin: EdgeInsets.only(right: i == 3 ? 0 : 4),
                  decoration: BoxDecoration(
                    color: i <= _step.index
                        ? AppColors.goldBase
                        : AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _body() {
    switch (_step) {
      case _Step.pin:
        return _pinStep();
      case _Step.count:
        return _countStep();
      case _Step.confirm:
        return _confirmStep();
      case _Step.preview:
        return _previewStep();
    }
  }

  // ── Langkah 1: PIN ────────────────────────────────────────────────────────

  Widget _pinStep() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isForcedClose) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.warningSurface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              'Shift ini dibuka oleh kasir lain. Penutupan paksa memerlukan '
              'PIN Anda dan alasan manager.',
              style: TextStyle(fontSize: 11, color: AppColors.warningOn),
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _overrideController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Alasan manager menutup shift kasir',
              border: OutlineInputBorder(),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          _isForcedClose
              ? 'Masukkan PIN Anda untuk menutup paksa shift ini.'
              : 'Masukkan PIN Anda untuk menutup shift.',
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
        const SizedBox(height: 12),
        PinPad(
          isLoading: _verifyingPin,
          statusMessage: _pinError,
          onStatusShown: () => setState(() => _pinError = null),
          onPinSubmitted: _verifyPin,
        ),
      ],
    );
  }

  Future<void> _verifyPin(String pin) async {
    setState(() {
      _verifyingPin = true;
      _pinError = null;
    });

    PinCheckResult result;
    try {
      result = await ref
          .read(pinRepositoryProvider)
          .verify(pin, purpose: _pinPurpose);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _verifyingPin = false;
        _pinError = 'Gagal memverifikasi PIN. Periksa koneksi lalu coba lagi.';
      });
      return;
    }

    if (!mounted) return;
    setState(() {
      _verifyingPin = false;
      if (result.ok) {
        _step = _Step.count;
        _pinError = null;
        _banner = null;
      } else {
        _pinError = result.message;
      }
    });
  }

  // ── Langkah 2: hitung uang ────────────────────────────────────────────────

  Widget _countStep() {
    final summaryAsync = ref.watch(shiftSummaryProvider(widget.shift.id));
    final shift = summaryAsync.asData?.value ?? widget.shift;
    final difference = _difference;

    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (summaryAsync.isLoading) const LinearProgressIndicator(),
          _row('Modal awal', shift.openingCash),
          _row('Penjualan tunai', shift.cashSales),
          _row('Kas masuk', shift.cashInTotal),
          _row('Kas keluar', -shift.cashOutTotal),
          if (shift.priorShiftVoidCash > 0)
            _row('Pembatalan dari shift lain', -shift.priorShiftVoidCash),
          const Divider(),
          _row('Kas seharusnya', shift.computedExpectedCash, bold: true),
          const SizedBox(height: 12),
          TextFormField(
            controller: _closingController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Uang fisik dihitung (Rp)',
              border: OutlineInputBorder(),
            ),
            validator: (value) {
              final parsed = int.tryParse(value ?? '');
              if (parsed == null) return 'Masukkan hasil hitung laci';
              if (parsed < 0) return 'Tidak boleh negatif';
              return null;
            },
          ),
          if (difference != null) ...[
            const SizedBox(height: 8),
            _differenceBox(difference),
            if (difference != 0) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _reasonController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Alasan selisih',
                  border: OutlineInputBorder(),
                ),
                validator: (value) => (value == null || value.trim().length < 3)
                    ? 'Alasan selisih wajib diisi'
                    : null,
              ),
            ],
          ],
          const SizedBox(height: 12),
          TextFormField(
            controller: _notesController,
            decoration: const InputDecoration(
              labelText: 'Catatan penutupan (opsional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() {
                    _step = _Step.pin;
                    _banner = null;
                  }),
                  child: const Text('Kembali'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: _toConfirm,
                  child: const Text('Lanjut ke konfirmasi'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _differenceBox(int difference) {
    final matches = difference == 0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: matches ? AppColors.successDim : AppColors.unpaidSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            matches ? Icons.check_circle_outline : Icons.error_outline,
            size: 18,
            color: matches ? AppColors.success : AppColors.error,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              matches
                  ? 'Uang sesuai perhitungan sistem'
                  : 'Selisih ${CurrencyFormatter.format(difference)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: matches ? AppColors.success : AppColors.error,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _toConfirm() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _step = _Step.confirm;
      _banner = null;
    });
  }

  // ── Langkah 3: konfirmasi ─────────────────────────────────────────────────

  Widget _confirmStep() {
    final difference = _difference ?? 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _row('Kas seharusnya', _summary.computedExpectedCash),
        _row('Kas dihitung', _closing ?? 0, bold: true),
        _row(
          'Selisih',
          difference,
          bold: true,
          color: difference == 0 ? AppColors.success : AppColors.error,
        ),
        if (difference != 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Alasan: ${_reasonController.text.trim()}',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        if (_notesController.text.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'Catatan: ${_notesController.text.trim()}',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        if (_isForcedClose)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'Penutupan paksa: ${_overrideController.text.trim()}',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        const SizedBox(height: 8),
        const Text(
          'Belum ada yang ditulis ke server. Shift baru tertutup setelah '
          'Anda menekan Tutup Kasir di langkah pratinjau.',
          style: TextStyle(fontSize: 11, color: AppColors.textMuted),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() {
                  _step = _Step.count;
                  _banner = null;
                }),
                child: const Text('Kembali'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                onPressed: _loadingPreview ? null : _loadPreview,
                icon: _loadingPreview
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text('Lihat pratinjau laporan'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _loadPreview() async {
    final closing = _closing;
    if (closing == null) return;
    setState(() {
      _loadingPreview = true;
      _banner = null;
    });

    final result = await ref
        .read(cashShiftActionsProvider.notifier)
        .previewClose(shiftId: widget.shift.id, closingCash: closing);

    if (!mounted) return;
    setState(() {
      _loadingPreview = false;
      if (result.preview == null) {
        _banner = result.error;
      } else {
        _preview = result.preview;
        _step = _Step.preview;
      }
    });
  }

  // ── Langkah 4: pratinjau + tutup ──────────────────────────────────────────

  Widget _previewStep() {
    final preview = _preview;
    final report = preview?.report;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (report == null)
          const Text(
            'Pratinjau tidak tersedia. Kembali ke langkah hitung uang lalu coba '
            'lagi.',
            style: TextStyle(fontSize: 12, color: AppColors.error),
          )
        else
          ShiftCloseReportView(report: report, compact: true),
        const SizedBox(height: 12),
        CheckboxListTile(
          value: _printReport,
          onChanged: _submitting
              ? null
              : (value) => setState(() => _printReport = value ?? false),
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text(
            'Cetak laporan tutup kasir',
            style: TextStyle(fontSize: 12),
          ),
        ),
        CheckboxListTile(
          value: _printItems,
          onChanged: (value) => setState(() => _printItems = value ?? false),
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text(
            'Cetak daftar barang/jasa terjual',
            style: TextStyle(fontSize: 12),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _submitting
                    ? null
                    : () => setState(() {
                        _step = _Step.confirm;
                        _banner = null;
                      }),
                child: const Text('Kembali'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                onPressed: _submitting ? null : _submitClose,
                icon: _submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.lock_outline, size: 18),
                label: Text(_submitting ? 'Menutup...' : 'Tutup Kasir'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _submitClose() async {
    final closing = _closing;
    if (closing == null) return;

    final difference = _difference ?? 0;
    setState(() {
      _submitting = true;
      _banner = null;
    });

    final outcome = await ref
        .read(cashShiftActionsProvider.notifier)
        .closeShiftDetailed(
          shiftId: widget.shift.id,
          closingCash: closing,
          differenceReason: difference == 0
              ? null
              : _reasonController.text.trim(),
          closingNotes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
          idempotencyKey: _idempotencyKey,
          managerOverrideReason: _overrideController.text.trim().isEmpty
              ? null
              : _overrideController.text.trim(),
        );

    if (!mounted) return;
    setState(() => _submitting = false);

    if (outcome.ok) {
      final report = outcome.report;
      final changed = _finalDiffersFromPreview(report, _preview);
      await _showClosedDialog(report: report, changed: changed);
      return;
    }

    // Kegagalan: arahkan kembali ke langkah yang tepat TANPA menghapus isian.
    switch (outcome.failure) {
      case ShiftCloseFailureKind.pinRejected:
        setState(() {
          _step = _Step.pin;
          _pinError = outcome.message;
          _banner = null;
        });
      case ShiftCloseFailureKind.differenceReasonRequired:
        setState(() {
          _step = _Step.count;
          _banner =
              'Server meminta alasan selisih untuk angka ini. Angka dan '
              'catatan Anda masih tersimpan — isi alasan lalu lanjutkan lagi.';
        });
      case ShiftCloseFailureKind.offline:
      case ShiftCloseFailureKind.conflict:
      case ShiftCloseFailureKind.permissionDenied:
      case ShiftCloseFailureKind.unknown:
        setState(() => _banner = outcome.message);
      case null:
        setState(() => _banner = 'Tutup kasir gagal. Coba lagi.');
    }
  }

  /// `true` bila angka final berbeda dari pratinjau (mis. ada transaksi baru
  /// di antara pratinjau dan final).
  bool _finalDiffersFromPreview(
    ShiftCloseReport? report,
    ShiftClosePreview? preview,
  ) {
    if (report == null || preview == null) return false;
    return report.cash.expectedCash != preview.expectedCash ||
        report.cash.cashDifference != preview.cashDifference;
  }

  Future<void> _showClosedDialog({
    required ShiftCloseReport? report,
    required bool changed,
  }) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _ShiftClosedDialog(
        shift: widget.shift,
        report: report,
        finalDiffersFromPreview: changed,
        preview: _preview,
        printReport: _printReport,
        printItems: _printItems,
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Shift ditutup')));
  }

  Widget _bannerBox(String message) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.unpaidSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 16, color: AppColors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, int value, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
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
                CurrencyFormatter.format(value),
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
}

/// Dialog hasil akhir. Semua angka & cetakan berasal dari `close_report` yang
/// dikembalikan server pada respons final.
class _ShiftClosedDialog extends ConsumerWidget {
  const _ShiftClosedDialog({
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
