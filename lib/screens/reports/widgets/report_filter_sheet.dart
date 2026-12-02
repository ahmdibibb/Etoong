import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../config/app_constants.dart';
import '../../../config/app_theme.dart';
import '../../../models/financial_report.dart';
import '../../../providers/report_provider.dart';
import 'report_dimension_filter.dart';

class ReportFilterOption {
  const ReportFilterOption({
    required this.id,
    required this.label,
    this.subtitle,
  });

  final String id;
  final String label;
  final String? subtitle;
}

class ReportOutletField extends StatelessWidget {
  const ReportOutletField({
    super.key,
    required this.storeId,
    required this.activeName,
    required this.outlets,
    this.allLabel = 'Semua outlet',
    this.onChanged,
  });

  final String? storeId;
  final String activeName;
  final List<ReportFilterOption> outlets;
  final String allLabel;
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = outlets.any((outlet) => outlet.id == storeId)
        ? storeId!
        : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Outlet', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        Container(
          constraints: const BoxConstraints(minHeight: 48),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Semantics(
              label: 'Outlet',
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  isExpanded: true,
                  itemHeight: null,
                  value: onChanged == null ? null : selected,
                  disabledHint: Text(
                    activeName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  items: [
                    for (final option in [
                      ReportFilterOption(id: '', label: allLabel),
                      ...outlets,
                    ])
                      DropdownMenuItem(
                        value: option.id,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              option.label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                  ],
                  onChanged: onChanged == null
                      ? null
                      : (value) => onChanged!(value == '' ? null : value),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class ReportFilterSheet extends StatefulWidget {
  const ReportFilterSheet({
    super.key,
    required this.initial,
    required this.branches,
    required this.activeOutletName,
    required this.registers,
    required this.shifts,
    required this.onApply,
  });

  final ReportFilterState initial;
  final List<ReportFilterOption> branches;
  final String activeOutletName;
  final List<ReportFilterOption> registers;
  final List<ReportFilterOption> shifts;
  final ValueChanged<ReportFilterState> onApply;

  @override
  State<ReportFilterSheet> createState() => _ReportFilterSheetState();
}

class _ReportFilterSheetState extends State<ReportFilterSheet> {
  late String? _storeId = widget.initial.storeId;
  late String? _registerId = widget.initial.registerId;
  late String? _shiftId = widget.initial.shiftId;
  late String? _paymentMethod = widget.initial.paymentMethod;

  bool get _isOrganization => widget.initial.scope == ReportScope.organization;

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
              ReportOutletField(
                activeName: widget.activeOutletName,
                storeId: _storeId,
                outlets: _isOrganization ? widget.branches : const [],
                onChanged: _isOrganization
                    ? (value) => setState(() => _storeId = value)
                    : null,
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
                label: 'Sesi kasir',
                hint: 'Semua sesi kasir',
                value: _shiftId,
                options: _isOrganization ? const [] : widget.shifts,
                enabled: !_isOrganization,
                disabledNote: _isOrganization
                    ? 'Sesi kasir hanya berlaku untuk satu cabang.'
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
                          _storeId = null;
                          _registerId = null;
                          _shiftId = null;
                          _paymentMethod = null;
                        });
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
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
                        minimumSize: const Size.fromHeight(48),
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
    color: ReportDimensionFilter.textSecondary,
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
  final List<ReportFilterOption> options;
  final ValueChanged<String?> onChanged;
  final bool enabled;
  final String? disabledNote;

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null && options.any((o) => o.id == value);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: _ReportFilterSheetState._labelStyle),
        const SizedBox(height: 6),
        DropdownButtonFormField<String?>(
          initialValue: hasValue ? value : null,
          isExpanded: true,
          itemHeight: null,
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
              borderSide: const BorderSide(color: ReportDimensionFilter.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: ReportDimensionFilter.border),
            ),
          ),
          hint: Text(
            hint,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: ReportDimensionFilter.textMuted,
            ),
          ),
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: ReportDimensionFilter.textPrimary,
          ),
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(
                hint,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: ReportDimensionFilter.textMuted,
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
                          color: ReportDimensionFilter.textMuted,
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
              color: ReportDimensionFilter.textMuted,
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
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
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
