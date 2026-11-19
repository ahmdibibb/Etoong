import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../utils/app_logger.dart';
import '../../../utils/date_range.dart';
import '../../../providers/auth_provider.dart';
import '../models/employee.dart';
import '../models/attendance_record.dart';
import '../repositories/attendance_repository.dart';
import '../../../providers/auth_epoch_provider.dart';

// ============================================
// REPOSITORY PROVIDER
// ============================================

final attendanceRepositoryProvider = Provider<AttendanceRepository>((ref) {
  return AttendanceRepository();
});

// ============================================
// ACTIVE EMPLOYEES PROVIDER (Screen C — Clock In/Out)
// ============================================

class ActiveEmployeesNotifier extends AsyncNotifier<List<Employee>> {
  @override
  Future<List<Employee>> build() async {
    ref.watch(currentUserIdProvider);
    ref.watch(authEpochProvider);
    return _fetch();
  }

  Future<List<Employee>> _fetch() async {
    try {
      final repository = ref.read(attendanceRepositoryProvider);
      return await repository.getActiveEmployees();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error in ActiveEmployeesNotifier',
        tag: 'AttendanceProviders',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Refresh daftar karyawan aktif
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _fetch());
  }
}

final activeEmployeesProvider =
    AsyncNotifierProvider<ActiveEmployeesNotifier, List<Employee>>(
      ActiveEmployeesNotifier.new,
    );

// ============================================
// ALL EMPLOYEES PROVIDER (Screen E — Kelola Karyawan)
// ============================================

class AllEmployeesNotifier extends AsyncNotifier<List<Employee>> {
  @override
  Future<List<Employee>> build() async {
    ref.watch(currentUserIdProvider);
    ref.watch(authEpochProvider);
    return _fetch();
  }

  Future<List<Employee>> _fetch() async {
    try {
      final repository = ref.read(attendanceRepositoryProvider);
      return await repository.getAllEmployees();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error in AllEmployeesNotifier',
        tag: 'AttendanceProviders',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Refresh daftar semua karyawan
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _fetch());
  }
}

final allEmployeesProvider =
    AsyncNotifierProvider<AllEmployeesNotifier, List<Employee>>(
      AllEmployeesNotifier.new,
    );

// ============================================
// DAILY ATTENDANCE PROVIDER (Screen D — Rekap Harian)
// Menggunakan FutureProvider.family (konsisten dgn project)
// ============================================

final dailyAttendanceProvider =
    FutureProvider.family<List<AttendanceRecord>, DateTime>((ref, date) async {
      ref.watch(authEpochProvider);
      ref.watch(currentUserIdProvider);
      try {
        final repository = ref.read(attendanceRepositoryProvider);
        return await repository.getDailyAttendance(date);
      } catch (e, stackTrace) {
        AppLogger.error(
          'Error in dailyAttendanceProvider',
          tag: 'AttendanceProviders',
          error: e,
          stackTrace: stackTrace,
        );
        rethrow;
      }
    });

// ============================================
// REKAP DATE PROVIDER (navigasi tanggal di Screen D)
// ============================================

class RekapDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    ref.watch(authEpochProvider);
    return DateRange.nowJakarta();
  }

  void select(DateTime date) => state = date;

  void previousDay() => state = state.subtract(const Duration(days: 1));

  void nextDay() {
    final tomorrow = state.add(const Duration(days: 1));
    // Jangan izinkan navigasi ke masa depan
    final now = DateRange.nowJakarta();
    if (tomorrow.isBefore(now) ||
        (tomorrow.year == now.year &&
            tomorrow.month == now.month &&
            tomorrow.day == now.day)) {
      state = tomorrow;
    }
  }

  void goToToday() => state = DateRange.nowJakarta();
}

final rekapDateProvider = NotifierProvider<RekapDateNotifier, DateTime>(
  RekapDateNotifier.new,
);
