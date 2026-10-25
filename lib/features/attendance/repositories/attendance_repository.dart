import '../../../config/supabase_config.dart';
import '../../../config/supabase_tables.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/date_range.dart';
import '../models/employee.dart';
import '../models/attendance_record.dart';

/// Explicit column list for employee queries.
/// Never select pin_hash or *.
const _employeeCols = 'id, name, is_active, created_at';

class AttendanceRepository {
  final _supabase = SupabaseConfig.client;

  // ============================================
  // EMPLOYEE QUERIES
  // ============================================

  /// Ambil semua karyawan aktif
  Future<List<Employee>> getActiveEmployees() async {
    try {
      final response = await _supabase
          .from(SupaTables.employees)
          .select(_employeeCols)
          .eq('is_active', true)
          .order('name');

      return (response as List)
          .map((json) => Employee.fromJson(json))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error getting active employees',
        tag: 'AttendanceRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Ambil semua karyawan (aktif + nonaktif)
  Future<List<Employee>> getAllEmployees() async {
    try {
      final response = await _supabase
          .from(SupaTables.employees)
          .select(_employeeCols)
          .order('is_active', ascending: false)
          .order('name');

      return (response as List)
          .map((json) => Employee.fromJson(json))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error getting all employees',
        tag: 'AttendanceRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // ============================================
  // PIN VERIFICATION (via RPC)
  // ============================================

  /// Verifikasi PIN karyawan via server-side bcrypt
  Future<bool> verifyPin(String employeeId, String inputPin) async {
    try {
      final result = await _supabase.rpc(
        'verify_employee_pin',
        params: {
          'p_employee_id': employeeId,
          'p_pin': inputPin,
        },
      );

      return result as bool? ?? false;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error verifying PIN for employee $employeeId',
        tag: 'AttendanceRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // ============================================
  // ATTENDANCE RECORDS
  // ============================================

  /// Ambil record absensi hari ini untuk karyawan tertentu.
  /// Return null jika belum clock in hari ini.
  /// Menggunakan limit(1) + order desc untuk menghindari error jika
  /// ada lebih dari satu baris (defensive).
  Future<AttendanceRecord?> getTodayRecord(String employeeId) async {
    try {
      final now = DateRange.nowJakarta();
      final startOfDay = DateRange.startOfDay(now);
      final endOfDay = DateRange.startOfNextDay(now);

      final response = await _supabase
          .from(SupaTables.attendanceRecords)
          .select('*, ${SupaTables.employees}(name)')
          .eq('employee_id', employeeId)
          .gte('clock_in', startOfDay.toUtc().toIso8601String())
          .lt('clock_in', endOfDay.toUtc().toIso8601String())
          .order('clock_in', ascending: false)
          .limit(1);

      final list = response as List;
      if (list.isEmpty) return null;

      return AttendanceRecord.fromJson(list.first);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error getting today record for employee $employeeId',
        tag: 'AttendanceRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Clock in via server RPC (uses server now(), idempotent)
  Future<AttendanceRecord> clockIn(String employeeId) async {
    try {
      final result = await _supabase.rpc(
        'employee_clock_in',
        params: {'p_employee_id': employeeId},
      );

      AppLogger.info(
        'Employee $employeeId clocked in',
        tag: 'AttendanceRepository',
      );

      return AttendanceRecord.fromJson(result as Map<String, dynamic>);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error clocking in employee $employeeId',
        tag: 'AttendanceRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Clock out via server RPC (uses server now())
  Future<AttendanceRecord> clockOut(String recordId) async {
    try {
      final result = await _supabase.rpc(
        'employee_clock_out',
        params: {'p_record_id': recordId},
      );

      AppLogger.info(
        'Record $recordId clocked out',
        tag: 'AttendanceRepository',
      );

      return AttendanceRecord.fromJson(result as Map<String, dynamic>);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error clocking out record $recordId',
        tag: 'AttendanceRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Ambil semua attendance records untuk tanggal tertentu (dengan nama karyawan)
  Future<List<AttendanceRecord>> getDailyAttendance(DateTime date) async {
    try {
      final startOfDay = DateRange.startOfDay(date);
      final endOfDay = DateRange.startOfNextDay(date);

      final response = await _supabase
          .from(SupaTables.attendanceRecords)
          .select('*, ${SupaTables.employees}(name)')
          .gte('clock_in', startOfDay.toUtc().toIso8601String())
          .lt('clock_in', endOfDay.toUtc().toIso8601String())
          .order('clock_in');

      return (response as List)
          .map((json) => AttendanceRecord.fromJson(json))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error getting daily attendance for $date',
        tag: 'AttendanceRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Ambil riwayat absensi karyawan (default 30 hari terakhir)
  Future<List<AttendanceRecord>> getEmployeeHistory(
    String employeeId, {
    int limitDays = 30,
  }) async {
    try {
      final now = DateRange.nowJakarta();
      final startDate = DateRange.startOfDay(
        now.subtract(Duration(days: limitDays)),
      );

      final response = await _supabase
          .from(SupaTables.attendanceRecords)
          .select('*, ${SupaTables.employees}(name)')
          .eq('employee_id', employeeId)
          .gte('clock_in', startDate.toUtc().toIso8601String())
          .order('clock_in', ascending: false);

      return (response as List)
          .map((json) => AttendanceRecord.fromJson(json))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error getting history for employee $employeeId',
        tag: 'AttendanceRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // ============================================
  // EMPLOYEE MANAGEMENT (via RPC)
  // ============================================

  /// Tambah karyawan baru via RPC (PIN hashed server-side)
  Future<Employee> addEmployee({
    required String name,
    required String pin,
  }) async {
    try {
      final result = await _supabase.rpc(
        'create_employee',
        params: {
          'p_name': name,
          'p_pin': pin,
        },
      );

      AppLogger.info(
        'Employee added: $name',
        tag: 'AttendanceRepository',
      );

      return Employee.fromJson(result as Map<String, dynamic>);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error adding employee $name',
        tag: 'AttendanceRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Update nama atau status aktif karyawan.
  /// Untuk PIN, gunakan [setPin] (RPC terpisah).
  Future<Employee> updateEmployee(
    String id, {
    String? name,
    bool? isActive,
  }) async {
    try {
      final updateData = <String, dynamic>{};
      if (name != null) updateData['name'] = name;
      if (isActive != null) updateData['is_active'] = isActive;

      if (updateData.isEmpty) {
        throw Exception('Tidak ada data yang diupdate');
      }

      final response = await _supabase
          .from(SupaTables.employees)
          .update(updateData)
          .eq('id', id)
          .select(_employeeCols)
          .single();

      AppLogger.info(
        'Employee $id updated: ${updateData.keys.join(', ')}',
        tag: 'AttendanceRepository',
      );

      return Employee.fromJson(response);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error updating employee $id',
        tag: 'AttendanceRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Set/reset PIN karyawan via RPC (hashed server-side)
  Future<void> setPin(String employeeId, String newPin) async {
    try {
      await _supabase.rpc(
        'set_employee_pin',
        params: {
          'p_employee_id': employeeId,
          'p_pin': newPin,
        },
      );

      AppLogger.info(
        'PIN reset for employee $employeeId',
        tag: 'AttendanceRepository',
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error setting PIN for employee $employeeId',
        tag: 'AttendanceRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}
