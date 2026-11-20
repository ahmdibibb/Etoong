import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../services/receipt/shift_close_report_printer.dart';
import '../../../services/shift_close_report_pdf_service.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/idempotency.dart';
import '../../../widgets/app_bar_navigation_lead.dart';
import '../../../utils/responsive.dart';
import '../models/cash_shift.dart';
import '../models/shift_close_report.dart';
import '../providers/cash_shift_providers.dart';
import '../widgets/open_shift_sheet.dart';
import '../../../models/register.dart';
import 'shift_close_flow_sheet.dart';

/// Layar shift kasir: buka shift, catat kas masuk/keluar, tutup & rekonsiliasi.
///
/// Semua angka dihitung server. Layar ini menampilkan hasil `get_cash_shift_summary_v2`
/// setelah setiap aksi supaya kasir melihat angka yang sama dengan laporan.
class CashShiftScreen extends ConsumerWidget {
  const CashShiftScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeAsync = ref.watch(activeShiftProvider);
    final historyAsync = ref.watch(shiftHistoryProvider);
    final registersAsync = ref.watch(authorizedRegistersProvider);
    final selectedAsync = ref.watch(selectedRegisterProvider);
    final selectedRegister = selectedAsync.asData?.value;
    final canOpen = canWidget(ref, Perm.shiftOpen);
    final canClose = canWidget(ref, Perm.shiftClose);
    final canManageShifts = canWidget(ref, Perm.shiftManage);
    final canMovement = canWidget(ref, Perm.shiftCashMovement);
    final currentUserId = ref.watch(currentUserIdProvider);

    return Scaffold(
      appBar: AppBar(
        leading: appBarNavigationLead(context),
        automaticallyImplyLeading: false,
        title: const Text('Shift Kasir'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.read(selectedRegisterProvider.notifier).refresh();
              ref.read(activeShiftProvider.notifier).refresh();
              ref.read(shiftHistoryProvider.notifier).refresh();
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: context.isTablet ? 900 : double.infinity,
            ),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                _RegisterContextCard(
                  registersAsync: registersAsync,
                  selectedAsync: selectedAsync,
                ),
                const SizedBox(height: 16),
                activeAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (error, _) => _ErrorBox(
                    message: userMessage(error),
                    onRetry: () =>
                        ref.read(activeShiftProvider.notifier).refresh(),
                  ),
                  data: (shift) => shift == null
                      ? _OpenShiftCard(
                          enabled: canOpen && selectedRegister != null,
                          missingRegister: selectedRegister == null,
                        )
                      : _ActiveShiftCard(
                          shift: shift,
                          canClose: canClose,
                          canForceClose: canManageShifts,
                          canMovement: canMovement,
                          currentUserId: currentUserId,
                        ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Riwayat shift',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                historyAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (error, _) => Text(userMessage(error)),
                  data: (shifts) {
                    if (shifts.isEmpty) {
                      return const Text(
                        'Belum ada shift tercatat',
                        style: TextStyle(color: AppColors.textMuted),
                      );
                    }
                    return Column(
                      children: [
                        for (final shift in shifts) _HistoryTile(shift: shift),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RegisterContextCard extends ConsumerWidget {
  const _RegisterContextCard({
    required this.registersAsync,
    required this.selectedAsync,
  });

  final AsyncValue<List<Register>> registersAsync;
  final AsyncValue<Register?> selectedAsync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: registersAsync.when(
        loading: () => const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Expanded(child: Text('Memuat register cabang...')),
          ],
        ),
        error: (error, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Register cabang gagal dimuat.'),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  ref.invalidate(authorizedRegistersProvider);
                  ref.read(selectedRegisterProvider.notifier).refresh();
                },
                child: const Text('Coba lagi'),
              ),
            ),
          ],
        ),
        data: (registers) {
          if (registers.isEmpty) {
            return const Text(
              'Tidak ada register aktif di cabang ini. Hubungi pemilik toko.',
              style: TextStyle(color: AppColors.textSecondary),
            );
          }
          final selected = selectedAsync.asData?.value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Register perangkat ini',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text(
                'Pilih laci kas yang dipakai pada perangkat ini. Pilihan tetap divalidasi server.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: registers.any((item) => item.id == selected?.id)
                    ? selected?.id
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Register',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final register in registers)
                    DropdownMenuItem(
                      value: register.id,
                      child: Text(register.label),
                    ),
                ],
                onChanged: selectedAsync.isLoading
                    ? null
                    : (id) async {
                        final chosen = registers
                            .where((item) => item.id == id)
                            .firstOrNull;
                        await ref
                            .read(selectedRegisterProvider.notifier)
                            .select(chosen);
                      },
              ),
              if (selected?.hasOpenShift == true &&
                  selected?.activeShiftOwnerId != null) ...[
                const SizedBox(height: 8),
                Text(
                  selected!.activeShiftOwnerId ==
                          ref.read(currentUserIdProvider)
                      ? 'Shift Anda sedang aktif pada register ini.'
                      : 'Register ini sedang dipakai kasir lain.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.unpaidSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(message, style: const TextStyle(color: AppColors.error)),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    );
  }
}

class _OpenShiftCard extends StatelessWidget {
  const _OpenShiftCard({required this.enabled, required this.missingRegister});

  final bool enabled;
  final bool missingRegister;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.warningSurface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.lock_clock_outlined,
                  size: 18,
                  color: AppColors.warningOn,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Belum ada shift terbuka',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Buka shift sebelum mulai transaksi agar uang laci dapat '
            'direkonsiliasi saat tutup.',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: 16),
          OpenShiftForm(enabled: enabled, missingRegister: missingRegister),
        ],
      ),
    );
  }
}

class _ActiveShiftCard extends ConsumerWidget {
  const _ActiveShiftCard({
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
      builder: (context) => _MovementSheet(shift: shift, type: type),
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

class _MovementSheet extends ConsumerStatefulWidget {
  const _MovementSheet({required this.shift, required this.type});

  final CashShift shift;
  final String type;

  @override
  ConsumerState<_MovementSheet> createState() => _MovementSheetState();
}

class _MovementSheetState extends ConsumerState<_MovementSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _reasonController = TextEditingController();
  final String _idempotencyKey = Idempotency.newKey('cash-movement');
  bool _saving = false;

  bool get _isCashIn => widget.type == 'cash_in';

  @override
  void dispose() {
    _amountController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isCashIn ? 'Kas Masuk' : 'Kas Keluar',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Jumlah (Rp)',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final parsed = int.tryParse(value ?? '');
                if (parsed == null || parsed <= 0) {
                  return 'Jumlah harus lebih dari 0';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _reasonController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: _isCashIn ? 'Sumber dana' : 'Alasan penggunaan',
                border: const OutlineInputBorder(),
              ),
              validator: (value) => (value == null || value.trim().length < 3)
                  ? 'Alasan wajib diisi'
                  : null,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Menyimpan...' : 'Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final error = await ref
        .read(cashShiftActionsProvider.notifier)
        .recordMovement(
          shiftId: widget.shift.id,
          type: widget.type,
          amount: int.parse(_amountController.text.trim()),
          reason: _reasonController.text.trim(),
          idempotencyKey: _idempotencyKey,
        );

    if (!mounted) return;
    setState(() => _saving = false);

    if (error == null) {
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    }
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.shift});

  final CashShift shift;

  @override
  Widget build(BuildContext context) {
    final difference = shift.cashDifference;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => _ShiftDetailSheet(shift: shift),
        ),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shift.shiftNumber,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppDateFormat.dateTimeShortId.format(shift.openedAt),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        shift.isOpen
                            ? 'Berjalan'
                            : CurrencyFormatter.format(shift.closingCash ?? 0),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (!shift.isOpen && difference != null)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          difference == 0
                              ? 'Sesuai'
                              : 'Selisih ${CurrencyFormatter.format(difference)}',
                          style: TextStyle(
                            fontSize: 11,
                            color: difference == 0
                                ? AppColors.success
                                : AppColors.error,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Detail shift dari ringkasan server, termasuk koreksi setelah tutup.
/// Snapshot shift tertutup tidak berubah; koreksi tampil sebagai blok terpisah.
class _ShiftDetailSheet extends ConsumerWidget {
  const _ShiftDetailSheet({required this.shift});

  final CashShift shift;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(shiftSummaryProvider(shift.id));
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
              shift.shiftNumber,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              '${shift.statusLabel} · ${AppDateFormat.dateTimeShortId.format(shift.openedAt)}',
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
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
                        ? 'Anda tidak punya izin melihat ringkasan shift ini'
                        : userMessage(error),
                    style: const TextStyle(color: AppColors.error),
                  ),
                ),
                data: (summary) => ListView(
                  shrinkWrap: true,
                  children: [
                    _shiftNumbers(summary),
                    _corrections(summary),
                    if (!shift.isOpen) _reprintSection(context, ref),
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
    final reportAsync = ref.watch(shiftCloseReportProvider(shift.id));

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
                ? 'Anda tidak punya izin mencetak laporan shift ini'
                : userMessage(error),
            style: const TextStyle(fontSize: 11, color: AppColors.error),
          ),
          data: (envelope) {
            if (!envelope.reportAvailable || envelope.report == null) {
              return const Text(
                'Shift ini ditutup sebelum laporan tutup kasir tersedia, jadi '
                'laporan tidak dapat dicetak ulang.',
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              );
            }
            final report = envelope.report!;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _printThermal(context, ref, envelope),
                  icon: const Icon(Icons.print_outlined, size: 16),
                  label: const Text('Cetak ulang laporan'),
                ),
                OutlinedButton.icon(
                  onPressed: () => ShiftCloseReportPdfService.export(
                    report,
                    corrections: envelope.postCloseCorrections,
                  ),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                  label: const Text('PDF laporan'),
                ),
                OutlinedButton.icon(
                  onPressed: () =>
                      ShiftCloseReportPdfService.exportItemsSold(report),
                  icon: const Icon(Icons.list_alt_outlined, size: 16),
                  label: const Text('PDF barang terjual'),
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
        _DetailRow('Modal awal', summary.openingCash),
        _DetailRow('Penjualan tunai', summary.cashSales),
        _DetailRow('Penjualan non-tunai', summary.nonCashSales),
        _DetailRow('Kas masuk', summary.cashInTotal),
        _DetailRow('Kas keluar', -summary.cashOutTotal),
        if (summary.priorShiftVoidCash > 0)
          _DetailRow('Pembatalan dari shift lain', -summary.priorShiftVoidCash),
        const Divider(),
        _DetailRow('Uang seharusnya', summary.computedExpectedCash, bold: true),
        _DetailRow('Uang dihitung', summary.closingCash ?? 0),
        _DetailRow('Selisih', summary.cashDifference ?? 0, bold: true),
        if (summary.expectedCash == null)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Rincian shift tidak tersedia dari server.',
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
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
          style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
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
                          color: AppColors.textMuted,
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

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value, {this.bold = false});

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
