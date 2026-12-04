import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/adaptive_modal.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/app_badge.dart';
import '../../../widgets/app_kpi_strip.dart';
import '../../../widgets/app_page.dart';
import '../models/attendance_record.dart';
import '../models/employee.dart';
import '../providers/attendance_providers.dart';
import '../widgets/attendance_clock_sheet.dart';
import '../widgets/employee_grid_item.dart';

enum AttendanceFilterTab { all, notCheckedIn, working, checkedOut }

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  final Map<String, AttendanceRecord?> _todayRecords = {};
  bool _isLoadingRecords = false;
  AttendanceFilterTab _activeTab = AttendanceFilterTab.all;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadTodayRecords();
    });
  }

  Future<void> _loadTodayRecords() async {
    final employeesAsync = ref.read(activeEmployeesProvider);
    final employees = employeesAsync.value;
    if (employees == null) return;

    setState(() => _isLoadingRecords = true);

    try {
      final repository = ref.read(attendanceRepositoryProvider);
      for (final employee in employees) {
        final record = await repository.getTodayRecord(employee.id);
        if (mounted) {
          _todayRecords[employee.id] = record;
        }
      }
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error loading today records',
        tag: 'AttendanceScreen',
        error: e,
        stackTrace: stackTrace,
      );
    }

    if (mounted) {
      setState(() => _isLoadingRecords = false);
    }
  }

  Future<void> _refreshAll() async {
    _todayRecords.clear();
    ref.invalidate(activeEmployeesProvider);
    await ref.read(activeEmployeesProvider.future);
    await _loadTodayRecords();
  }

  @override
  Widget build(BuildContext context) {
    final employeesAsync = ref.watch(activeEmployeesProvider);
    final today = DateRange.nowJakarta();

    return AppPage(
      title: 'Absensi & Tim',
      embedded: widget.embedded,
      subtitle: AppDateFormat.dayDateLongId.format(today),
      backgroundColor: AppColors.bg,
      scrollable: false,
      actions: [
        if (canWidget(ref, Perm.attendanceReport))
          IconButton(
            onPressed: () => context.push('/absensi/rekap'),
            icon: const Icon(Icons.summarize_outlined, size: 21),
            tooltip: 'Rekap Absensi',
            color: AppColors.primary,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.surface,
              side: const BorderSide(color: AppColors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              ),
              minimumSize: const Size(48, 48),
            ),
          ),
        if (canWidget(ref, Perm.staffManage))
          IconButton(
            onPressed: () async {
              await context.push('/settings/karyawan');
              if (mounted) _refreshAll();
            },
            icon: const Icon(Icons.people_outline_rounded, size: 21),
            tooltip: 'Kelola Karyawan',
            color: AppColors.primary,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.surface,
              side: const BorderSide(color: AppColors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              ),
              minimumSize: const Size(48, 48),
            ),
          ),
      ],
      child: employeesAsync.when(
        data: (employees) {
          if (employees.isEmpty) {
            return _buildEmptyEmployeesState();
          }

          if (_todayRecords.isEmpty && !_isLoadingRecords) {
            Future.microtask(() => _loadTodayRecords());
          }

          return _buildEmployeeDashboard(employees);
        },
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
        error: (err, _) => _buildError(err),
      ),
    );
  }

  Widget _buildEmployeeDashboard(List<Employee> employees) {
    int workingCount = 0;
    int checkedOutCount = 0;
    int notCheckedInCount = 0;

    for (final e in employees) {
      final record = _todayRecords[e.id];
      if (record == null) {
        notCheckedInCount++;
      } else if (record.isCheckedOut) {
        checkedOutCount++;
      } else {
        workingCount++;
      }
    }

    final filteredEmployees = employees.where((e) {
      final record = _todayRecords[e.id];
      switch (_activeTab) {
        case AttendanceFilterTab.all:
          return true;
        case AttendanceFilterTab.notCheckedIn:
          return record == null;
        case AttendanceFilterTab.working:
          return record != null && !record.isCheckedOut;
        case AttendanceFilterTab.checkedOut:
          return record != null && record.isCheckedOut;
      }
    }).toList();

    final textTheme = Theme.of(context).textTheme;

    return RefreshIndicator(
      color: AppColors.primary,
      backgroundColor: AppColors.surface,
      onRefresh: _refreshAll,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildKpiOverview(
              total: employees.length,
              working: workingCount,
              notCheckedIn: notCheckedInCount,
              checkedOut: checkedOutCount,
            ),
            const SizedBox(height: 16),
            _buildFilterTabs(
              total: employees.length,
              working: workingCount,
              notCheckedIn: notCheckedInCount,
              checkedOut: checkedOutCount,
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Daftar Karyawan',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '${filteredEmployees.length} dari ${employees.length} staf',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: (textTheme.bodySmall ??
                              const TextStyle(fontSize: 12))
                          .copyWith(
                            fontWeight: FontWeight.w500,
                            color: AppColors.textSecondary,
                          )
                          .tnum,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (filteredEmployees.isEmpty)
              _buildEmptyFilteredState()
            else if (context.isTablet)
              _buildEmployeeGrid(filteredEmployees)
            else
              ...filteredEmployees.map((employee) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: EmployeeGridItem(
                    employee: employee,
                    todayRecord: _todayRecords[employee.id],
                    onTap: () => _showAttendanceSheet(employee),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  /// Grid kartu karyawan adaptif untuk tablet (2-3 kolom normal, menyusut saat skala
  /// teks besar supaya nama panjang dan tombol absen tetap utuh).
  Widget _buildEmployeeGrid(List<Employee> employees) {
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final extraScale = (textScale - 1.0).clamp(0.0, 2.0);
    final minCardWidth = 340.0 + (extraScale * 200.0);
    final rowExtent = 200.0 + (extraScale * 185.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = (constraints.maxWidth / minCardWidth).floor().clamp(1, 3);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: rowExtent,
          ),
          itemCount: employees.length,
          itemBuilder: (context, index) {
            final employee = employees[index];
            return EmployeeGridItem(
              employee: employee,
              todayRecord: _todayRecords[employee.id],
              onTap: () => _showAttendanceSheet(employee),
            );
          },
        );
      },
    );
  }

  Widget _buildKpiOverview({
    required int total,
    required int working,
    required int notCheckedIn,
    required int checkedOut,
  }) {
    final labelStyle = Theme.of(context).textTheme.labelSmall;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Text(
              'RINGKASAN KEHADIRAN HARI INI',
              style: (labelStyle ?? const TextStyle(fontSize: 12)).copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
                letterSpacing: 0.6,
              ),
            ),
            AppBadge(
              label: '$total Karyawan Aktif',
              tone: AppBadgeTone.info,
              compact: true,
            ),
          ],
        ),
        const SizedBox(height: 8),
        AppKpiStrip(
          useLargeValue: true,
          items: [
            AppKpiItem(
              label: 'Sedang Kerja',
              value: '$working',
              icon: Icons.work_outline_rounded,
              iconBackgroundColor: AppColors.successSurface,
              iconColor: AppColors.onSuccessSurface,
              valueColor: AppColors.onSuccessSurface,
            ),
            AppKpiItem(
              label: 'Belum Absen',
              value: '$notCheckedIn',
              icon: Icons.schedule_rounded,
              iconBackgroundColor: AppColors.warningSurface,
              iconColor: AppColors.onWarningSurface,
              valueColor: AppColors.onWarningSurface,
            ),
            AppKpiItem(
              label: 'Sudah Pulang',
              value: '$checkedOut',
              icon: Icons.done_all_rounded,
              iconBackgroundColor: AppColors.infoSurface,
              iconColor: AppColors.onInfoSurface,
              valueColor: AppColors.onInfoSurface,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFilterTabs({
    required int total,
    required int working,
    required int notCheckedIn,
    required int checkedOut,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _buildFilterChip(
          tab: AttendanceFilterTab.all,
          label: 'Semua ($total)',
        ),
        _buildFilterChip(
          tab: AttendanceFilterTab.notCheckedIn,
          label: 'Belum Absen ($notCheckedIn)',
        ),
        _buildFilterChip(
          tab: AttendanceFilterTab.working,
          label: 'Sedang Kerja ($working)',
        ),
        _buildFilterChip(
          tab: AttendanceFilterTab.checkedOut,
          label: 'Sudah Pulang ($checkedOut)',
        ),
      ],
    );
  }

  Widget _buildFilterChip({
    required AttendanceFilterTab tab,
    required String label,
  }) {
    final isSelected = _activeTab == tab;
    final chipTheme = Theme.of(context).chipTheme;
    final labelStyle = (isSelected
            ? chipTheme.secondaryLabelStyle
            : chipTheme.labelStyle)
        ?.tnum;

    return FilterChip(
      selected: isSelected,
      showCheckmark: false,
      label: Text(label, style: labelStyle),
      onSelected: (_) => setState(() => _activeTab = tab),
    );
  }

  Widget _buildEmptyFilteredState() {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Icon(
            Icons.done_all_rounded,
            size: 32,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: 8),
          Text(
            'Tidak ada karyawan dalam kategori ini',
            textAlign: TextAlign.center,
            style: textTheme.titleMedium,
          ),
          const SizedBox(height: 2),
          Text(
            'Semua data absensi untuk tab ini sudah diperbarui.',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  void _showAttendanceSheet(Employee employee) {
    if (!canWidget(ref, Perm.attendanceClock)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Anda tidak memiliki izin mencatat absensi.'),
        ),
      );
      return;
    }
    final record = _todayRecords[employee.id];

    showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      maxWidth: 400,
      builder: (sheetContext) {
        return AttendanceClockSheet(
          employee: employee,
          todayRecord: record,
          onSuccess: (updatedRecord) {
            setState(() {
              _todayRecords[employee.id] = updatedRecord;
            });
          },
        );
      },
    );
  }

  Widget _buildEmptyEmployeesState() {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                ),
                child: const Icon(
                  Icons.people_outline_rounded,
                  size: 30,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Belum Ada Karyawan Terdaftar',
                textAlign: TextAlign.center,
                style: textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Daftarkan karyawan atau staf kasir toko Anda untuk mulai mencatat jam masuk, jam pulang, dan rekap kehadiran.',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              if (canWidget(ref, Perm.staffManage))
                ElevatedButton.icon(
                  onPressed: () async {
                    await context.push('/settings/karyawan');
                    if (mounted) _refreshAll();
                  },
                  icon: const Icon(Icons.person_add_rounded, size: 18),
                  label: const Text('Tambah Karyawan Baru'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildError(Object error) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 44,
              color: AppColors.error,
            ),
            const SizedBox(height: 12),
            Text(
              'Gagal Memuat Data Staf',
              style: textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              userMessage(error),
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => ref.invalidate(activeEmployeesProvider),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }
}
