import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_constants.dart';
import '../../../config/app_theme.dart';
import '../../../features/cash_shift/models/cash_shift.dart';
import '../../../features/cash_shift/providers/cash_shift_providers.dart';
import '../../../models/financial_report.dart';
import '../../../models/register.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../providers/report_provider.dart';
import '../../../utils/adaptive_modal.dart';
import '../../../utils/date_format.dart';

/// Filter dimensi laporan: cakupan cabang, cabang, register, shift, dan
/// metode bayar.
///
/// Semua pilihan hanya mengubah parameter RPC; tidak ada angka yang dihitung
/// ulang di perangkat. Filter register/shift dinonaktifkan pada cakupan
/// organisasi karena register dan shift selalu milik satu cabang — server juga
/// menolak kombinasi yang tidak masuk akal lewat validasi tenant.
class ReportDimensionFilter extends ConsumerWidget {
  const ReportDimensionFilter({super.key});

  static const Color _border = Color(0xFFE2E8F0);
  static const Color _textPrimary = Color(0xFF0F172A);
  static const Color _textSecondary = Color(0xFF475569);
  static const Color _textMuted = Color(0xFF64748B);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(reportFilterProvider);
    final chips = _activeChips(ref, filter);

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openSheet(context, ref),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    foregroundColor: _textPrimary,
                    side: const BorderSide(color: _border),
                    backgroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: Text(
                    chips.isEmpty
                        ? 'Filter laporan'
                        : 'Filter laporan (${chips.length})',
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (chips.isNotEmpty) ...[
                const SizedBox(width: 8),
                SizedBox(
                  height: 44,
                  child: TextButton(
                    onPressed: () =>
                        ref.read(reportFilterProvider.notifier).resetDimensions(),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.accent,
                      minimumSize: const Size(44, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: Text(
                      'Reset',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (chips.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final chip in chips)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accentContainer,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppColors.border.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Text(
                      chip,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Ringkasan filter aktif, dipakai untuk chip dan jumlah di tombol.
  List<String> _activeChips(WidgetRef ref, ReportFilterState filter) {
    final chips = <String>[];
    if (filter.scope == ReportScope.organization) {
      chips.add('Semua cabang');
    }
    if (filter.storeId != null) {
      final branches = ref.watch(branchesProvider).asData?.value ?? const [];
      final name = _firstWhere<String>(
        branches
            .where((branch) => branch.id == filter.storeId)
            .map((branch) => branch.name),
      );
      chips.add('Cabang: ${name ?? 'terpilih'}');
    }
    if (filter.registerId != null) {
      final registers =
          ref.watch(authorizedRegistersProvider).asData?.value ?? const [];
      final name = _firstWhere<String>(
        registers
            .where((register) => register.id == filter.registerId)
            .map((register) => register.label),
      );
      chips.add('Register: ${name ?? 'terpilih'}');
    }
    if (filter.shiftId != null) {
      final shifts = ref.watch(shiftHistoryProvider).asData?.value ?? const [];
      final name = _firstWhere<String>(
        shifts
            .where((shift) => shift.id == filter.shiftId)
            .map((shift) => shift.shiftNumber),
      );
      chips.add('Shift: ${name ?? 'terpilih'}');
    }
    if (filter.paymentMethod != null) {
      chips.add('Metode: ${PaymentMethods.toUiLabel(filter.paymentMethod!)}');
    }
    return chips;
  }

  static T? _firstWhere<T>(Iterable<T> values) {
    for (final value in values) {
      return value;
    }
    return null;
  }

  Future<void> _openSheet(BuildContext context, WidgetRef ref) async {
    final filter = ref.read(reportFilterProvider);
    final branches = ref.read(branchesProvider).asData?.value ?? const [];
    final registers =
        ref.read(authorizedRegistersProvider).asData?.value ?? const <Register>[];
    final shifts =
        ref.read(shiftHistoryProvider).asData?.value ?? const <CashShift>[];

    await showAdaptiveSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useRootNavigator: true,
      barrierColor: Colors.black54,
      builder: (ctx) => _FilterSheet(
        initial: filter,
        branches: branches
            .map((branch) => _Option(id: branch.id, label: branch.name))
            .toList(growable: false),
        registers: registers
            .map(
              (register) => _Option(
                id: register.id,
                label: register.label,
                subtitle: register.hasOpenShift ? 'Shift terbuka' : null,
              ),
            )
            .toList(growable: false),
        shifts: shifts
            .map(
              (shift) => _Option(
                id: shift.id,
                label: shift.shiftNumber,
                subtitle:
                    '${AppDateFormat.dateShortId.format(shift.openedAt.toLocal())} · ${shift.status == 'closed' ? 'Tutup' : 'Terbuka'}',
              ),
            )
            .toList(growable: false),
        onApply: (updated) {
          ref.read(reportFilterProvider.notifier).update(updated);
        },
      ),
    );
  }
}

class _Option {
  const _Option({required this.id, required this.label, this.subtitle});

  final String id;
  final String label;
  final String? subtitle;
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.initial,
    required this.branches,
    required this.registers,
    required this.shifts,
    required this.onApply,
  });

  final ReportFilterState initial;
  final List<_Option> branches;
  final List<_Option> registers;
  final List<_Option> shifts;
  final ValueChanged<ReportFilterState> onApply;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late ReportScope _scope = widget.initial.scope;
  late String? _storeId = widget.initial.storeId;
  late String? _registerId = widget.initial.registerId;
  late String? _shiftId = widget.initial.shiftId;
  late String? _paymentMethod = widget.initial.paymentMethod;

  bool get _isOrganization => _scope == ReportScope.organization;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Filter laporan',
                      style: GoogleFonts.inter(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Cakupan',
                style: _labelStyle,
              ),
              const SizedBox(height: 6),
              SegmentedButton<ReportScope>(
                segments: const [
                  ButtonSegment(
                    value: ReportScope.store,
                    label: Text('Cabang ini'),
                    icon: Icon(Icons.storefront_outlined, size: 16),
                  ),
                  ButtonSegment(
                    value: ReportScope.organization,
                    label: Text('Semua cabang'),
                    icon: Icon(Icons.apartment_rounded, size: 16),
                  ),
                ],
                selected: {_scope},
                onSelectionChanged: (selection) {
                  setState(() {
                    _scope = selection.first;
                    // Register/shift milik satu cabang; keduanya tidak bisa
                    // dipakai saat agregasi lintas cabang.
                    if (_isOrganization) {
                      _registerId = null;
                      _shiftId = null;
                    }
                  });
                },
                style: SegmentedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  textStyle: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (_isOrganization) ...[
                const SizedBox(height: 8),
                Text(
                  'Agregasi semua cabang yang boleh Anda lihat. Daftar transaksi '
                  'per nota tidak ditampilkan pada cakupan ini.',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: const Color(0xFF64748B),
                    height: 1.35,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              _DropdownField(
                label: 'Cabang',
                hint: _isOrganization ? 'Semua cabang' : 'Cabang aktif',
                value: _storeId,
                options: widget.branches,
                onChanged: (value) => setState(() => _storeId = value),
              ),
              const SizedBox(height: 14),
              _DropdownField(
                label: 'Register',
                hint: 'Semua register',
                value: _registerId,
                options: _isOrganization ? const [] : widget.registers,
                enabled: !_isOrganization,
                disabledNote: _isOrganization
                    ? 'Register hanya berlaku untuk satu cabang.'
                    : null,
                onChanged: (value) => setState(() => _registerId = value),
              ),
              const SizedBox(height: 14),
              _DropdownField(
                label: 'Shift',
                hint: 'Semua shift',
                value: _shiftId,
                options: _isOrganization ? const [] : widget.shifts,
                enabled: !_isOrganization,
                disabledNote: _isOrganization
                    ? 'Shift hanya berlaku untuk satu cabang.'
                    : null,
                onChanged: (value) => setState(() => _shiftId = value),
              ),
              const SizedBox(height: 14),
              Text('Metode bayar', style: _labelStyle),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _MethodChip(
                    label: 'Semua',
                    selected: _paymentMethod == null,
                    onTap: () => setState(() => _paymentMethod = null),
                  ),
                  for (final method in const [
                    PaymentMethods.cashDb,
                    PaymentMethods.edcDb,
                    PaymentMethods.transferDb,
                  ])
                    _MethodChip(
                      label: PaymentMethods.toUiLabel(method),
                      selected: _paymentMethod == method,
                      onTap: () => setState(() => _paymentMethod = method),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Filter metode bayar hanya memengaruhi penjualan; pengeluaran '
                'tidak menyimpan metode bayar.',
                style: GoogleFonts.inter(
                  fontSize: 10.5,
                  color: const Color(0xFF64748B),
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        setState(() {
                          _scope = ReportScope.store;
                          _storeId = null;
                          _registerId = null;
                          _shiftId = null;
                          _paymentMethod = null;
                        });
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        foregroundColor: const Color(0xFF0F172A),
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'Bersihkan',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: () {
                        widget.onApply(
                          widget.initial.copyWith(
                            scope: _scope,
                            storeId: _storeId,
                            registerId: _registerId,
                            shiftId: _shiftId,
                            paymentMethod: _paymentMethod,
                            clearStoreId: _storeId == null,
                            clearRegisterId: _registerId == null,
                            clearShiftId: _shiftId == null,
                            clearPaymentMethod: _paymentMethod == null,
                          ),
                        );
                        Navigator.pop(context);
                      },
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        backgroundColor: const Color(0xFF0F172A),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'Terapkan filter',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static final TextStyle _labelStyle = GoogleFonts.inter(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: ReportDimensionFilter._textSecondary,
  );
}

class _DropdownField extends StatelessWidget {
  const _DropdownField({
    required this.label,
    required this.hint,
    required this.value,
    required this.options,
    required this.onChanged,
    this.enabled = true,
    this.disabledNote,
  });

  final String label;
  final String hint;
  final String? value;
  final List<_Option> options;
  final ValueChanged<String?> onChanged;
  final bool enabled;
  final String? disabledNote;

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null && options.any((o) => o.id == value);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: _FilterSheetState._labelStyle),
        const SizedBox(height: 6),
        DropdownButtonFormField<String?>(
          initialValue: hasValue ? value : null,
          isExpanded: true,
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: enabled ? Colors.white : const Color(0xFFF8FAFC),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: ReportDimensionFilter._border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: ReportDimensionFilter._border),
            ),
          ),
          hint: Text(
            hint,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: ReportDimensionFilter._textMuted,
            ),
          ),
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: ReportDimensionFilter._textPrimary,
          ),
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(
                hint,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: ReportDimensionFilter._textMuted,
                ),
              ),
            ),
            for (final option in options)
              DropdownMenuItem<String?>(
                value: option.id,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (option.subtitle != null)
                      Text(
                        option.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 10.5,
                          color: ReportDimensionFilter._textMuted,
                        ),
                      ),
                  ],
                ),
              ),
          ],
          onChanged: enabled ? onChanged : null,
        ),
        if (disabledNote != null) ...[
          const SizedBox(height: 4),
          Text(
            disabledNote!,
            style: GoogleFonts.inter(
              fontSize: 10.5,
              color: ReportDimensionFilter._textMuted,
            ),
          ),
        ],
      ],
    );
  }
}

class _MethodChip extends StatelessWidget {
  const _MethodChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Metode bayar $label',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.accent : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? AppColors.accent : const Color(0xFFE2E8F0),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(Icons.check_rounded, size: 14, color: Colors.white),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : const Color(0xFF475569),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
