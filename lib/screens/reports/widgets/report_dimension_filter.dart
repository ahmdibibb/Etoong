import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_constants.dart';
import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../features/cash_shift/models/cash_shift.dart';
import '../../../features/cash_shift/providers/cash_shift_providers.dart';
import '../../../models/branch.dart';
import '../../../models/financial_report.dart';
import '../../../models/register.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../providers/report_provider.dart';
import '../../../utils/adaptive_modal.dart';
import '../../../utils/date_format.dart';
import 'report_filter_sheet.dart';

List<ReportFilterOption> _outletOptions(AsyncValue<List<Branch>> branches) {
  final outlets = branches.asData?.value ?? const <Branch>[];
  final current = outlets.where((outlet) => outlet.isCurrent).firstOrNull;
  if (current == null) return const [];
  return [
    for (final outlet in outlets)
      if (outlet.isActive &&
          outlet.organizationId == current.organizationId &&
          (Perm.rolePermissions[outlet.role]?.contains(Perm.reportsView) ??
              false))
        ReportFilterOption(id: outlet.id, label: outlet.name),
  ];
}

class ReportOutletFilter extends ConsumerWidget {
  const ReportOutletFilter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(reportFilterProvider);
    final branches = ref.watch(branchesProvider);
    final unlocked = filter.scope == ReportScope.organization;
    final name = ref.watch(activeBranchNameProvider);
    return ReportOutletField(
      key: const ValueKey('report-outlet-filter'),
      storeId: filter.storeId,
      outlets: unlocked ? _outletOptions(branches) : const [],
      activeName: unlocked
          ? 'Semua outlet'
          : (name.isEmpty ? 'Outlet aktif' : name),
      onChanged: unlocked && branches.hasValue
          ? (value) => ref
                .read(reportFilterProvider.notifier)
                .update(
                  filter.copyWith(
                    storeId: value,
                    clearStoreId: value == null,
                    clearRegisterId: true,
                    clearShiftId: true,
                  ),
                )
          : null,
    );
  }
}

/// Filter dimensi laporan: cakupan cabang, cabang, register, shift, dan
/// metode bayar.
///
/// Semua pilihan hanya mengubah parameter RPC; tidak ada angka yang dihitung
/// ulang di perangkat. Filter register/shift dinonaktifkan pada cakupan
/// organisasi karena register dan shift selalu milik satu cabang — server juga
/// menolak kombinasi yang tidak masuk akal lewat validasi tenant.
class ReportDimensionFilter extends ConsumerWidget {
  const ReportDimensionFilter({super.key});

  static const Color border = Color(0xFFE2E8F0);
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textMuted = Color(0xFF64748B);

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
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: textPrimary,
                    side: const BorderSide(color: border),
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
                  height: 48,
                  child: TextButton(
                    onPressed: () => ref
                        .read(reportFilterProvider.notifier)
                        .resetDimensions(),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.accent,
                      minimumSize: const Size(48, 48),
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
    if (filter.storeId != null) {
      final branches = ref.watch(branchesProvider).asData?.value ?? const [];
      final name = _firstWhere<String>(
        branches
            .where((branch) => branch.id == filter.storeId)
            .map((branch) => branch.name),
      );
      chips.add('Outlet: ${name ?? 'terpilih'}');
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
            .map(
              (shift) => AppDateFormat.dateTimeShortId.format(
                shift.openedAt.toLocal(),
              ),
            ),
      );
      chips.add('Sesi kasir: ${name ?? 'terpilih'}');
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
    final branches = _outletOptions(ref.read(branchesProvider));
    final registers =
        ref.read(authorizedRegistersProvider).asData?.value ??
        const <Register>[];
    final shifts =
        ref.read(shiftHistoryProvider).asData?.value ?? const <CashShift>[];

    await showAdaptiveSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useRootNavigator: true,
      barrierColor: Colors.black54,
      builder: (ctx) => ReportFilterSheet(
        initial: filter,
        branches: branches,
        activeOutletName: ref.read(activeBranchNameProvider),
        registers: registers
            .map(
              (register) => ReportFilterOption(
                id: register.id,
                label: register.label,
                subtitle: register.hasOpenShift ? 'Kasir terbuka' : null,
              ),
            )
            .toList(growable: false),
        shifts: shifts
            .map(
              (shift) => ReportFilterOption(
                id: shift.id,
                label: AppDateFormat.dateTimeShortId.format(
                  shift.openedAt.toLocal(),
                ),
                subtitle: shift.status == 'closed' ? 'Ditutup' : 'Terbuka',
              ),
            )
            .toList(growable: false),
        onApply: (updated) {
          final current = ref.read(reportFilterProvider);
          if (current.scope != filter.scope) return;
          ref
              .read(reportFilterProvider.notifier)
              .update(
                updated.copyWith(
                  period: current.period,
                  startDate: current.startDate,
                  endDate: current.endDate,
                ),
              );
        },
      ),
    );
  }
}
