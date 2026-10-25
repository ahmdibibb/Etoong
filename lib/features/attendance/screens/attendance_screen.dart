import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../config/app_theme.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/date_range.dart';
import '../../../widgets/hamburger_button.dart';
import '../models/employee.dart';
import '../models/attendance_record.dart';
import '../providers/attendance_providers.dart';
import '../widgets/employee_grid_item.dart';
import '../widgets/pin_keypad.dart';

class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key});

  @override
  ConsumerState<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  /// Cache status absensi hari ini per karyawan
  final Map<String, AttendanceRecord?> _todayRecords = {};
  bool _isLoadingRecords = false;

  @override
  void initState() {
    super.initState();
    // Load today records setelah frame pertama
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
    // Tunggu data employees dimuat ulang
    await ref.read(activeEmployeesProvider.future);
    await _loadTodayRecords();
  }

  @override
  Widget build(BuildContext context) {
    final employeesAsync = ref.watch(activeEmployeesProvider);
    final today = DateRange.nowJakarta();

    return Scaffold(
      appBar: AppBar(
        leading: const AppHamburgerButton(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Absensi',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            Text(
              DateFormat('EEEE, dd MMMM yyyy', 'id_ID').format(today),
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.summarize_outlined, size: 22),
            tooltip: 'Rekap Harian',
            onPressed: () => context.push('/absensi/rekap'),
          ),
          IconButton(
            icon: const Icon(Icons.people_outline, size: 22),
            tooltip: 'Kelola Karyawan',
            onPressed: () async {
              await context.push('/absensi/karyawan');
              // Refresh setelah kembali dari kelola karyawan
              _refreshAll();
            },
          ),
        ],
      ),
      body: employeesAsync.when(
        data: (employees) {
          if (employees.isEmpty) {
            return _buildEmptyState();
          }

          // Load today records saat data employees sudah ready
          if (_todayRecords.isEmpty && !_isLoadingRecords) {
            Future.microtask(() => _loadTodayRecords());
          }

          return RefreshIndicator(
            onRefresh: _refreshAll,
            child: ListView.separated(
              padding: const EdgeInsets.all(AppTheme.spacingMd),
              itemCount: employees.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: AppTheme.spacingSm),
              itemBuilder: (context, index) {
                final employee = employees[index];
                return EmployeeGridItem(
                  employee: employee,
                  todayRecord: _todayRecords[employee.id],
                  onTap: () => _showAttendanceSheet(employee),
                );
              },
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => _buildError(err),
      ),
    );
  }

  // ══════════════════════════════════════════════
  // BOTTOM SHEET — PIN Input & Clock In/Out
  // ══════════════════════════════════════════════

  void _showAttendanceSheet(Employee employee) {
    final record = _todayRecords[employee.id];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return _AttendanceBottomSheet(
          employee: employee,
          todayRecord: record,
          onSuccess: (updatedRecord) {
            // Update cache dan refresh UI
            setState(() {
              _todayRecords[employee.id] = updatedRecord;
            });
          },
        );
      },
    );
  }

  // ══════════════════════════════════════════════
  // STATES
  // ══════════════════════════════════════════════

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.people_outline, size: 64, color: AppColors.textMuted),
            const SizedBox(height: 16),
            const Text(
              'Belum ada karyawan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Tambahkan karyawan terlebih dahulu untuk mulai absensi',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () async {
                await context.push('/absensi/karyawan');
                _refreshAll();
              },
              icon: const Icon(Icons.person_add),
              label: const Text('Tambah Karyawan'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError(Object error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: AppColors.error),
            const SizedBox(height: 12),
            const Text(
              'Gagal memuat data karyawan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$error',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => ref.invalidate(activeEmployeesProvider),
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════
// BOTTOM SHEET WIDGET (StatefulWidget terpisah)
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

  // PIN rate limiting: lock 30s after 5 wrong attempts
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

  /// Apakah sudah selesai hari ini (clock in + clock out)
  bool get _isCompleted =>
      widget.todayRecord != null && widget.todayRecord!.isCheckedOut;

  /// Apakah sudah clock in tapi belum clock out
  bool get _isClockedIn =>
      widget.todayRecord != null && !widget.todayRecord!.isCheckedOut;

  /// Label aksi: MASUK atau PULANG
  String get _actionLabel => _isClockedIn ? 'Pulang' : 'Masuk';

  /// Warna aksi
  Color get _actionColor => _isClockedIn ? AppColors.info : AppColors.success;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.radiusXl),
        ),
      ),
      padding: EdgeInsets.only(
        bottom:
            MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            AppTheme.spacingMd,
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ─── Handle bar ───
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              const SizedBox(height: 20),

              // ─── Nama karyawan + status ───
              _buildHeader(),

              const SizedBox(height: 24),

              // ─── Konten: PIN keypad atau info read-only ───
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
        CircleAvatar(
          radius: 24,
          backgroundColor: avatarColor.withValues(alpha: 0.15),
          child: Text(
            initials,
            style: TextStyle(
              fontSize: 18,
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
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _isCompleted
                    ? 'Absensi selesai hari ini'
                    : (_isClockedIn
                          ? 'Masukkan PIN untuk absen pulang'
                          : 'Masukkan PIN untuk absen masuk'),
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        // Badge aksi
        if (!_isCompleted)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _actionColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              _actionLabel.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _actionColor,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPinSection() {
    if (_isLockedOut) {
      return Container(
        padding: const EdgeInsets.all(AppTheme.spacingLg),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            const Icon(Icons.lock_clock, color: AppColors.error, size: 40),
            const SizedBox(height: 12),
            const Text(
              'Terlalu banyak percobaan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.error,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Coba lagi dalam $_lockoutSecondsLeft detik',
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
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
    final jamMasuk = DateFormat('HH:mm').format(record.clockIn);
    final jamPulang = DateFormat('HH:mm').format(record.clockOut!);
    final duration = record.workDuration!;
    final hours = duration.inHours;
    final minutes = duration.inMinutes % 60;

    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingLg),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusMd),
      child: Column(
        children: [
          const Icon(
            Icons.check_circle_rounded,
            color: AppColors.success,
            size: 48,
          ),
          const SizedBox(height: 12),
          const Text(
            'Absensi Lengkap',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _infoTile(
                  icon: Icons.login_rounded,
                  label: 'Masuk',
                  value: jamMasuk,
                  color: AppColors.success,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _infoTile(
                  icon: Icons.logout_rounded,
                  label: 'Pulang',
                  value: jamPulang,
                  color: AppColors.info,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _infoTile(
                  icon: Icons.timer_outlined,
                  label: 'Durasi',
                  value: '${hours}j ${minutes}m',
                  color: AppColors.goldBase,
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
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Column(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════
  // ACTION HANDLER
  // ══════════════════════════════════════════════

  Future<void> _handlePinSubmit(String pin) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final repository = ref.read(attendanceRepositoryProvider);

      // 1. Verifikasi PIN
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

      // Reset counter on success
      _failedAttempts = 0;

      // 2. Clock In atau Clock Out
      AttendanceRecord result;
      String successMsg;

      if (_isClockedIn) {
        // Clock Out
        result = await repository.clockOut(widget.todayRecord!.id);
        successMsg = '${widget.employee.name} berhasil absen pulang';
      } else {
        // Clock In
        result = await repository.clockIn(widget.employee.id);
        successMsg = '${widget.employee.name} berhasil absen masuk';
      }

      AppLogger.info(successMsg, tag: 'AttendanceScreen');

      if (mounted) {
        // Callback ke parent untuk update cache
        widget.onSuccess(result);

        // Tutup bottom sheet
        Navigator.of(context).pop();

        // SnackBar sukses
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(successMsg)),
              ],
            ),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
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

  // ── Helpers (sama dengan EmployeeGridItem) ──

  Color _getAvatarColor(String name) {
    const colors = [
      Color(0xFF3B82F6),
      Color(0xFF22C55E),
      Color(0xFFF59E0B),
      Color(0xFFEF4444),
      Color(0xFF8B5CF6),
      Color(0xFFEC4899),
      Color(0xFF14B8A6),
      Color(0xFFF97316),
      Color(0xFF6366F1),
      Color(0xFF06B6D4),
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
