import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/idempotency.dart';
import '../../../utils/responsive.dart';
import '../models/cash_shift.dart';
import '../providers/cash_shift_providers.dart';
import '../../../models/register.dart';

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
    final canMovement = canWidget(ref, Perm.shiftCashMovement);

    return Scaffold(
      appBar: AppBar(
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
                    message: 'Gagal memuat shift: $error',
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
                          canMovement: canMovement,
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
                  error: (error, _) => Text('Gagal memuat riwayat: $error'),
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

class _OpenShiftCard extends ConsumerStatefulWidget {
  const _OpenShiftCard({required this.enabled, required this.missingRegister});

  final bool enabled;
  final bool missingRegister;

  @override
  ConsumerState<_OpenShiftCard> createState() => _OpenShiftCardState();
}

class _OpenShiftCardState extends ConsumerState<_OpenShiftCard> {
  final _formKey = GlobalKey<FormState>();
  final _openingController = TextEditingController(text: '0');
  final _notesController = TextEditingController();
  final String _idempotencyKey = Idempotency.newKey('shift-open');
  bool _saving = false;

  @override
  void dispose() {
    _openingController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
            TextFormField(
              controller: _openingController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Modal awal (Rp)',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final parsed = int.tryParse(value ?? '');
                if (parsed == null) return 'Masukkan angka';
                if (parsed < 0) return 'Tidak boleh negatif';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesController,
              decoration: const InputDecoration(
                labelText: 'Catatan (opsional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: widget.enabled && !_saving ? _submit : null,
                icon: const Icon(Icons.play_arrow),
                label: Text(_saving ? 'Membuka...' : 'Buka Shift'),
              ),
            ),
            if (!widget.enabled)
              Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  widget.missingRegister
                      ? 'Pilih register terlebih dahulu.'
                      : 'Peran Anda tidak memiliki izin membuka shift.',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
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
        .openShift(
          openingCash: int.parse(_openingController.text.trim()),
          notes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
          idempotencyKey: _idempotencyKey,
        );

    if (!mounted) return;
    setState(() => _saving = false);

    if (error == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Shift dibuka')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    }
  }
}

class _ActiveShiftCard extends ConsumerWidget {
  const _ActiveShiftCard({
    required this.shift,
    required this.canClose,
    required this.canMovement,
  });

  final CashShift shift;
  final bool canClose;
  final bool canMovement;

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

              if (constraints.maxWidth < 440) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (canMovement) movementRow,
                    if (canMovement && canClose) const SizedBox(height: 8),
                    if (canClose) closeButton,
                  ],
                );
              }

              return Row(
                children: [
                  if (canMovement) Expanded(flex: 2, child: movementRow),
                  if (canMovement && canClose) const SizedBox(width: 8),
                  if (canClose) Expanded(child: closeButton),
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
      label: const Text('Tutup shift'),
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
      builder: (context) => _CloseShiftSheet(shift: shift),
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

/// Panel tutup shift: menampilkan uang yang diharapkan server, meminta
/// hitungan fisik, dan mewajibkan alasan bila ada selisih.
class _CloseShiftSheet extends ConsumerStatefulWidget {
  const _CloseShiftSheet({required this.shift});

  final CashShift shift;

  @override
  ConsumerState<_CloseShiftSheet> createState() => _CloseShiftSheetState();
}

class _CloseShiftSheetState extends ConsumerState<_CloseShiftSheet> {
  final _formKey = GlobalKey<FormState>();
  final _closingController = TextEditingController();
  final _reasonController = TextEditingController();
  final _notesController = TextEditingController();
  final _overrideReasonController = TextEditingController();
  final String _idempotencyKey = Idempotency.newKey('shift-close');
  bool _saving = false;

  @override
  void dispose() {
    _closingController.dispose();
    _reasonController.dispose();
    _notesController.dispose();
    _overrideReasonController.dispose();
    super.dispose();
  }

  int? get _closing => int.tryParse(_closingController.text.trim());

  CashShift get _summary =>
      ref.read(shiftSummaryProvider(widget.shift.id)).asData?.value ??
      widget.shift;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final summaryAsync = ref.watch(shiftSummaryProvider(widget.shift.id));
    // Angka dari server; `widget.shift` hanya cadangan saat ringkasan belum
    // siap atau gagal dimuat.
    final shift = summaryAsync.asData?.value ?? widget.shift;
    final expected = shift.expectedCash;
    final difference = _closing == null
        ? null
        : _closing! - shift.computedExpectedCash;
    final currentUserId = ref.watch(currentUserIdProvider);
    final isForcedClose =
        widget.shift.openedBy != null && widget.shift.openedBy != currentUserId;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Form(
          key: _formKey,
          child: ListView(
            shrinkWrap: true,
            children: [
              const Text(
                'Tutup Shift',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              if (summaryAsync.isLoading) const LinearProgressIndicator(),
              _row('Modal awal', shift.openingCash),
              _row('Penjualan tunai', shift.cashSales),
              _row('Kas masuk', shift.cashInTotal),
              _row('Kas keluar', -shift.cashOutTotal),
              if (shift.priorShiftVoidCash > 0)
                _row('Pembatalan dari shift lain', -shift.priorShiftVoidCash),
              const Divider(),
              _row('Uang seharusnya', shift.computedExpectedCash, bold: true),
              if (expected == null)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'Rincian shift belum tersedia dari server.',
                    style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                  ),
                ),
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
              if (isForcedClose) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _overrideReasonController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Alasan manager menutup shift kasir',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      (value == null || value.trim().length < 3)
                      ? 'Alasan manager override wajib diisi'
                      : null,
                ),
              ],
              if (difference != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: difference == 0
                        ? AppColors.successDim
                        : AppColors.unpaidSurface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        difference == 0
                            ? Icons.check_circle_outline
                            : Icons.error_outline,
                        size: 18,
                        color: difference == 0
                            ? AppColors.success
                            : AppColors.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          difference == 0
                              ? 'Uang sesuai perhitungan sistem'
                              : 'Selisih ${CurrencyFormatter.format(difference)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: difference == 0
                                ? AppColors.success
                                : AppColors.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (difference != 0) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _reasonController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Alasan selisih',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) =>
                        (value == null || value.trim().length < 3)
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
              FilledButton.icon(
                onPressed: _saving ? null : _submit,
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.lock_outline),
                label: Text(_saving ? 'Menutup...' : 'Tutup Shift'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(String label, int value, {bool bold = false}) {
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

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final closing = _closing;
    if (closing == null) return;

    setState(() => _saving = true);
    final difference = closing - _summary.computedExpectedCash;

    final error = await ref
        .read(cashShiftActionsProvider.notifier)
        .closeShift(
          shiftId: widget.shift.id,
          closingCash: closing,
          differenceReason: difference == 0
              ? null
              : _reasonController.text.trim(),
          closingNotes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
          idempotencyKey: _idempotencyKey,
          managerOverrideReason: _overrideReasonController.text.trim().isEmpty
              ? null
              : _overrideReasonController.text.trim(),
        );

    if (!mounted) return;
    setState(() => _saving = false);

    if (error == null) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Shift ditutup')));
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
                    error.toString().contains('42501')
                        ? 'Anda tidak punya izin melihat ringkasan shift ini'
                        : 'Gagal memuat ringkasan shift: $error',
                    style: const TextStyle(color: AppColors.error),
                  ),
                ),
                data: (summary) => ListView(
                  shrinkWrap: true,
                  children: [_shiftNumbers(summary), _corrections(summary)],
                ),
              ),
            ),
          ],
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
