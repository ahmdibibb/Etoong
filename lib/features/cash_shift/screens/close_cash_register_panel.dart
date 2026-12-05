import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';
import '../../../utils/idempotency.dart';
import '../../pin/models/pin_models.dart';
import '../../pin/providers/pin_providers.dart';
import '../../pin/widgets/pin_pad.dart';
import '../models/cash_shift.dart';
import '../models/shift_close_report.dart';
import '../providers/cash_shift_providers.dart';
import '../widgets/close_report_view.dart';
import '../widgets/cash_register_closed_dialog.dart';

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
class CloseCashRegisterPanel extends ConsumerStatefulWidget {
  const CloseCashRegisterPanel({super.key, required this.shift});

  final CashShift shift;

  @override
  ConsumerState<CloseCashRegisterPanel> createState() =>
      _CloseCashRegisterPanelState();
}

enum _Step { pin, count, confirm, preview }

class _CloseCashRegisterPanelState
    extends ConsumerState<CloseCashRegisterPanel> {
  final _closingController = TextEditingController();
  final _reasonController = TextEditingController();
  final _notesController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  /// Percobaan ulang dalam satu panel memakai kunci yang sama.
  final String _idempotencyKey = Idempotency.newKey('shift-close');
  final _closingAt = DateRange.nowJakarta();
  bool _hasPinInput = false;
  bool _confirmingExit = false;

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
    super.dispose();
  }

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
    final name = ref.watch(profileProvider).value?.fullName.trim() ?? '';
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestClose();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Material(
                color: AppColors.surfaceMuted,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 16, 4),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Tutup panel',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: _submitting ? null : _requestClose,
                        icon: const Icon(Icons.close),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          name.isEmpty ? 'Tutup Kasir' : 'Tutup Kasir • $name',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _timeLabel(
                                  'Buka Kasir',
                                  DateRange.toJakarta(widget.shift.openedAt),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _timeLabel('Tutup Kasir', _closingAt),
                              ),
                            ],
                          ),
                          const Divider(height: 24),
                          _header(),
                          const SizedBox(height: 12),
                          if (!canWidget(ref, Perm.shiftClose))
                            _bannerBox('Anda tidak punya izin menutup kasir.')
                          else ...[
                            if (_banner != null) ...[
                              _bannerBox(_banner!),
                              const SizedBox(height: 8),
                            ],
                            _body(),
                          ],
                          const SizedBox(height: 8),
                          Align(
                            child: TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                              ),
                              onPressed: _submitting ? null : _requestClose,
                              child: const Text('Batal'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _timeLabel(String label, DateTime date) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      Text('${AppDateFormat.dateTimeShortId.format(date)} WIB'),
    ],
  );

  Future<void> _requestClose() async {
    if (_submitting || _confirmingExit) return;
    if (_hasPinInput ||
        _closingController.text.isNotEmpty ||
        _reasonController.text.isNotEmpty ||
        _notesController.text.isNotEmpty) {
      _confirmingExit = true;
      final discard = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: const Text('Batalkan Tutup Kasir?'),
          content: const Text('Isian yang sudah diketik tidak akan disimpan.'),
          actions: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Lanjutkan'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Buang isian'),
            ),
          ],
        ),
      );
      _confirmingExit = false;
      if (discard != true) return;
    }
    if (mounted) Navigator.of(context).pop();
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
        Text(
          'Langkah $stepIndex dari 4',
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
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
                        ? AppColors.primary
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
        const SizedBox(height: 8),
        const Text(
          'Masukkan PIN untuk verifikasi',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        PinPad(
          onHasInputChanged: (value) => _hasPinInput = value,
          submitOnComplete: true,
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
          .verify(pin, purpose: 'close_shift');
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
            _row('Pembatalan dari sesi kasir lain', -shift.priorShiftVoidCash),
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
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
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
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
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
        color: matches ? AppColors.successSurface : AppColors.errorSurface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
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
        const SizedBox(height: 8),
        const Text(
          'Kasir masih terbuka. Tutup Kasir di langkah pratinjau untuk menyimpan laporan.',
          style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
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
          CloseReportView(report: report, compact: true),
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
      builder: (dialogContext) => CashRegisterClosedDialog(
        shift: widget.shift,
        report: report,
        finalDiffersFromPreview: changed,
        preview: _preview,
        printReport: _printReport,
        printItems: _printItems,
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pop(true);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Kasir ditutup')));
  }

  Widget _bannerBox(String message) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.errorSurface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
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
