import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/date_range.dart';
import '../../../utils/responsive.dart';
import '../../../utils/adaptive_modal.dart';
import '../../../widgets/app_drawer.dart';
import '../../../widgets/hamburger_button.dart';
import '../models/attendance_record.dart';
import '../models/employee.dart';
import '../providers/attendance_providers.dart';
import '../widgets/employee_grid_item.dart';
import '../widgets/pin_keypad.dart';
import '../../../utils/date_format.dart';

enum AttendanceFilterTab { all, notCheckedIn, working, checkedOut }

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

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

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      // Di tablet navigasi sudah ada di rail, drawer tidak dipakai.
      drawer: context.isTablet ? null : const AppDrawer(),
      body: SafeArea(
        child: Column(
          children: [
            // ─── Header Top Bar ───
            _buildTopBar(today),

            // ─── Main Content ───
            Expanded(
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
                  child: CircularProgressIndicator(color: Color(0xFF0F172A)),
                ),
                error: (err, _) => _buildError(err),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Header Top Bar ───
  Widget _buildTopBar(DateTime today) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: Row(
        children: [
          const AppHamburgerButton(),
          const SizedBox(width: 10),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.badge_outlined,
              color: Colors.white,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Absensi & Tim',
                  style: GoogleFonts.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  AppDateFormat.dayDateLongId.format(today),
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          // Tombol Rekap Harian
          if (canWidget(ref, Perm.attendanceReport))
            IconButton(
              onPressed: () => context.push('/absensi/rekap'),
              icon: const Icon(Icons.summarize_outlined, size: 21),
              tooltip: 'Rekap Absensi',
              color: const Color(0xFF334155),
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(8),
                minimumSize: const Size(38, 38),
              ),
            ),
          const SizedBox(width: 6),
          // Tombol Kelola Karyawan
          if (canWidget(ref, Perm.attendanceManage))
            IconButton(
              onPressed: () async {
                await context.push('/absensi/karyawan');
                _refreshAll();
              },
              icon: const Icon(Icons.people_outline_rounded, size: 21),
              tooltip: 'Kelola Karyawan',
              color: const Color(0xFF334155),
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(8),
                minimumSize: const Size(38, 38),
              ),
            ),
        ],
      ),
    );
  }

  // ─── Dashboard Body with Overview Banner & List ───
  Widget _buildEmployeeDashboard(List<Employee> employees) {
    // Hitung status absensi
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

    // Filter daftar sesuai tab aktif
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

    return RefreshIndicator(
      color: const Color(0xFF0F172A),
      backgroundColor: Colors.white,
      onRefresh: _refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          // ── KPI Overview Pulse Banner ──
          _buildKpiOverview(
            total: employees.length,
            working: workingCount,
            notCheckedIn: notCheckedInCount,
            checkedOut: checkedOutCount,
          ),

          const SizedBox(height: 16),

          // ── Filter Segment Tabs ──
          _buildFilterTabs(
            total: employees.length,
            working: workingCount,
            notCheckedIn: notCheckedInCount,
            checkedOut: checkedOutCount,
          ),

          const SizedBox(height: 14),

          // ── Subheader ──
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
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Jumlah staf boleh menyusut agar tidak meluber di ponsel
                // sempit atau saat text scale diperbesar.
                Flexible(
                  child: Text(
                    '${filteredEmployees.length} dari ${employees.length} staf',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // ── Filtered Employee List ──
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
    );
  }

  /// Grid kartu karyawan untuk tablet: 3 kolom di portrait, 4 kolom di
  /// landscape supaya semua staf muat dalam satu layar.
  Widget _buildEmployeeGrid(List<Employee> employees) {
    final columns = context.isTabletLandscape && context.screenWidth >= 1100
        ? 4
        : 3;
    // Tinggi sel tetap, tetapi harus ikut membesar saat pengguna memperbesar
    // ukuran teks; kalau tidak, nama + status + tombol aksi meluber ke bawah.
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final rowExtent = 96 + ((textScale - 1).clamp(0.0, 2.0) * 32);

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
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
  }

  // ─── Operational KPI Card ───
  Widget _buildKpiOverview({
    required int total,
    required int working,
    required int notCheckedIn,
    required int checkedOut,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'RINGKASAN KEHADIRAN HARI INI',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF94A3B8),
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '$total Karyawan Aktif',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              // Working
              Expanded(
                child: _buildKpiTile(
                  title: 'Sedang Kerja',
                  count: working,
                  color: const Color(0xFF34D399),
                  icon: Icons.work_outline_rounded,
                ),
              ),
              const SizedBox(width: 8),
              // Not yet clocked in
              Expanded(
                child: _buildKpiTile(
                  title: 'Belum Absen',
                  count: notCheckedIn,
                  color: const Color(0xFFFBBF24),
                  icon: Icons.schedule_rounded,
                ),
              ),
              const SizedBox(width: 8),
              // Checked out
              Expanded(
                child: _buildKpiTile(
                  title: 'Sudah Pulang',
                  count: checkedOut,
                  color: const Color(0xFF38BDF8),
                  icon: Icons.done_all_rounded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKpiTile({
    required String title,
    required int count,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF94A3B8),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '$count',
            style: GoogleFonts.inter(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Filter Tabs ───
  Widget _buildFilterTabs({
    required int total,
    required int working,
    required int notCheckedIn,
    required int checkedOut,
  }) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _buildFilterChip(
            tab: AttendanceFilterTab.all,
            label: 'Semua ($total)',
          ),
          const SizedBox(width: 6),
          _buildFilterChip(
            tab: AttendanceFilterTab.notCheckedIn,
            label: 'Belum Absen ($notCheckedIn)',
          ),
          const SizedBox(width: 6),
          _buildFilterChip(
            tab: AttendanceFilterTab.working,
            label: 'Sedang Kerja ($working)',
          ),
          const SizedBox(width: 6),
          _buildFilterChip(
            tab: AttendanceFilterTab.checkedOut,
            label: 'Sudah Pulang ($checkedOut)',
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required AttendanceFilterTab tab,
    required String label,
  }) {
    final isSelected = _activeTab == tab;

    return InkWell(
      onTap: () => setState(() => _activeTab = tab),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF0F172A) : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF0F172A)
                : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyFilteredState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Icon(
            Icons.done_all_rounded,
            size: 32,
            color: Color(0xFF94A3B8),
          ),
          const SizedBox(height: 8),
          Text(
            'Tidak ada karyawan dalam kategori ini',
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Semua data absensi untuk tab ini sudah diperbarui.',
            style: GoogleFonts.inter(
              fontSize: 12,
              color: const Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Modal Bottom Sheet: PIN Input ───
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
        return _AttendanceBottomSheet(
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

  // ─── Empty State (No Employees in DB) ───
  Widget _buildEmptyEmployeesState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.people_outline_rounded,
                  size: 30,
                  color: Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Belum Ada Karyawan Terdaftar',
                style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Daftarkan karyawan atau staf kasir toko Anda untuk mulai mencatat jam masuk, jam pulang, dan rekap kehadiran.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: const Color(0xFF64748B),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () async {
                  await context.push('/absensi/karyawan');
                  _refreshAll();
                },
                icon: const Icon(Icons.person_add_rounded, size: 18),
                label: Text(
                  'Tambah Karyawan Baru',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Error State ───
  Widget _buildError(Object error) {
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
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$error',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                color: const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => ref.invalidate(activeEmployeesProvider),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(
                'Coba Lagi',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════
// BOTTOM SHEET WIDGET: PIN AUTH & CLOCK IN/OUT
// ══════════════════════════════════════════════════════

class _AttendanceBottomSheet extends ConsumerStatefulWidget {
  final Employee employee;
  final AttendanceRecord? todayRecord;
  final ValueChanged<AttendanceRecord> onSuccess;

  const _AttendanceBottomSheet({
    required this.employee,
    this.todayRecord,
    required this.onSuccess,
  });

  @override
  ConsumerState<_AttendanceBottomSheet> createState() =>
      _AttendanceBottomSheetState();
}

class _AttendanceBottomSheetState
    extends ConsumerState<_AttendanceBottomSheet> {
  bool _isLoading = false;
  String? _errorMessage;

  int _failedAttempts = 0;
  DateTime? _lockoutUntil;
  Timer? _lockoutTimer;

  bool get _isLockedOut =>
      _lockoutUntil != null && DateTime.now().isBefore(_lockoutUntil!);

  int get _lockoutSecondsLeft => _isLockedOut
      ? _lockoutUntil!.difference(DateTime.now()).inSeconds + 1
      : 0;

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    super.dispose();
  }

  bool get _isCompleted =>
      widget.todayRecord != null && widget.todayRecord!.isCheckedOut;

  bool get _isClockedIn =>
      widget.todayRecord != null && !widget.todayRecord!.isCheckedOut;

  String get _actionLabel => _isClockedIn ? 'Absen Pulang' : 'Absen Masuk';

  Color get _actionColor =>
      _isClockedIn ? const Color(0xFF0284C7) : const Color(0xFF16A34A);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(20),
        ),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            16,
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle pill
              const SizedBox(height: 12),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              const SizedBox(height: 18),

              // Employee Identity & Action Header
              _buildHeader(),

              const SizedBox(height: 20),

              // PIN Keypad or Completed Summary
              if (_isCompleted) _buildCompletedInfo() else _buildPinSection(),

              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final avatarColor = _getAvatarColor(widget.employee.name);
    final initials = _getInitials(widget.employee.name);

    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: avatarColor.withValues(alpha: 0.12),
            shape: BoxShape.circle,
            border: Border.all(
              color: avatarColor.withValues(alpha: 0.25),
              width: 1.5,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            initials,
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: avatarColor,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.employee.name,
                style: GoogleFonts.inter(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _isCompleted
                    ? 'Absensi hari ini sudah selesai'
                    : (_isClockedIn
                        ? 'Ketik PIN untuk konfirmasi jam pulang'
                        : 'Ketik PIN untuk konfirmasi jam masuk'),
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
        if (!_isCompleted)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _actionColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _actionColor.withValues(alpha: 0.25),
              ),
            ),
            child: Text(
              _actionLabel.toUpperCase(),
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _actionColor,
                letterSpacing: 0.4,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPinSection() {
    if (_isLockedOut) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Column(
          children: [
            const Icon(Icons.lock_clock, color: Color(0xFFEF4444), size: 38),
            const SizedBox(height: 10),
            Text(
              'Terlalu Banyak Percobaan',
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: const Color(0xFFEF4444),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Mohon tunggu $_lockoutSecondsLeft detik sebelum mencoba lagi.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      );
    }

    return PinKeypad(
      onPinSubmitted: _handlePinSubmit,
      isLoading: _isLoading,
      errorMessage: _errorMessage,
      onErrorShown: () {
        if (mounted) {
          setState(() => _errorMessage = null);
        }
      },
    );
  }

  Widget _buildCompletedInfo() {
    final record = widget.todayRecord!;
    final jamMasuk = AppDateFormat.timeHm.format(record.clockIn);
    final jamPulang = AppDateFormat.timeHm.format(record.clockOut!);
    final duration = record.workDuration!;
    final hours = duration.inHours;
    final minutes = duration.inMinutes % 60;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.check_circle_rounded,
            color: Color(0xFF16A34A),
            size: 42,
          ),
          const SizedBox(height: 10),
          Text(
            'Absensi Hari Ini Lengkap',
            style: GoogleFonts.inter(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _infoTile(
                  icon: Icons.login_rounded,
                  label: 'Jam Masuk',
                  value: '$jamMasuk WIB',
                  color: const Color(0xFF16A34A),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _infoTile(
                  icon: Icons.logout_rounded,
                  label: 'Jam Pulang',
                  value: '$jamPulang WIB',
                  color: const Color(0xFF0284C7),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _infoTile(
                  icon: Icons.timer_outlined,
                  label: 'Total Kerja',
                  value: '${hours}j ${minutes}m',
                  color: const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoTile({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 6),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 11,
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  // ── Action Handler ──
  Future<void> _handlePinSubmit(String pin) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final repository = ref.read(attendanceRepositoryProvider);
      final isValid = await repository.verifyPin(widget.employee.id, pin);

      if (!isValid) {
        _failedAttempts++;
        if (_failedAttempts >= 5) {
          _lockoutUntil = DateTime.now().add(const Duration(seconds: 30));
          _lockoutTimer?.cancel();
          _lockoutTimer = Timer.periodic(
            const Duration(seconds: 1),
            (_) {
              if (mounted) {
                if (!_isLockedOut) {
                  _lockoutTimer?.cancel();
                  _failedAttempts = 0;
                  _lockoutUntil = null;
                }
                setState(() {});
              }
            },
          );
        }
        setState(() {
          _isLoading = false;
          _errorMessage = _isLockedOut
              ? 'Terkunci selama 30 detik'
              : 'PIN salah ($_failedAttempts/5)';
        });
        return;
      }

      _failedAttempts = 0;

      AttendanceRecord result;
      String successMsg;

      if (_isClockedIn) {
        result = await repository.clockOut(widget.todayRecord!.id);
        successMsg = '${widget.employee.name} berhasil absen pulang';
      } else {
        result = await repository.clockIn(widget.employee.id);
        successMsg = '${widget.employee.name} berhasil absen masuk';
      }

      AppLogger.info(successMsg, tag: 'AttendanceScreen');

      if (mounted) {
        widget.onSuccess(result);
        Navigator.of(context).pop();

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(successMsg)),
              ],
            ),
            backgroundColor: const Color(0xFF16A34A),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      }
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error processing attendance',
        tag: 'AttendanceScreen',
        error: e,
        stackTrace: stackTrace,
      );
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Terjadi kesalahan: $e';
        });
      }
    }
  }

  Color _getAvatarColor(String name) {
    const colors = [
      Color(0xFF0284C7),
      Color(0xFF16A34A),
      Color(0xFFD97706),
      Color(0xFF7C3AED),
      Color(0xFF0F766E),
      Color(0xFFEA580C),
      Color(0xFF4338CA),
      Color(0xFF0891B2),
    ];
    final hash = name.codeUnits.fold<int>(0, (sum, c) => sum + c);
    return colors[hash % colors.length];
  }

  String _getInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();
  }
}
