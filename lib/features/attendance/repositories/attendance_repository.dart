import '../../../config/supabase_config.dart';
import '../../../config/supabase_tables.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/date_range.dart';
import '../models/employee.dart';
import '../models/attendance_record.dart';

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
          .select()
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
          .select()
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
  // PIN VERIFICATION
  // ============================================

  /// Verifikasi PIN karyawan (di Dart, bukan di SQL)
  Future<bool> verifyPin(String employeeId, String inputPin) async {
    try {
      final employee = await _supabase
          .from(SupaTables.employees)
          .select('pin')
          .eq('id', employeeId)
          .eq('is_active', true)
          .single();

      return employee['pin'] == inputPin;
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

  /// Ambil record absensi hari ini untuk karyawan tertentu
  /// Return null jika belum clock in hari ini
  Future<AttendanceRecord?> getTodayRecord(String employeeId) async {
    try {
      final now = DateTime.now();
      final startOfDay = DateRange.startOfDay(now);
      final endOfDay = DateRange.startOfNextDay(now);

      final response = await _supabase
          .from(SupaTables.attendanceRecords)
          .select('*, ${SupaTables.employees}(name)')
          .eq('employee_id', employeeId)
          .gte('clock_in', startOfDay.toUtc().toIso8601String())
          .lt('clock_in', endOfDay.toUtc().toIso8601String())
          .maybeSingle();

      if (response == null) return null;

      return AttendanceRecord.fromJson(response);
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

  /// Clock in — simpan clock_in = now()
  Future<AttendanceRecord> clockIn(String employeeId) async {
    try {
      final now = DateTime.now();

      final response = await _supabase
          .from(SupaTables.attendanceRecords)
          .insert({
            'employee_id': employeeId,
            'clock_in': now.toUtc().toIso8601String(),
          })
          .select('*, ${SupaTables.employees}(name)')
          .single();

      AppLogger.info(
        'Employee $employeeId clocked in',
        tag: 'AttendanceRepository',
      );

      return AttendanceRecord.fromJson(response);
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

  /// Clock out — simpan clock_out = now()
  Future<AttendanceRecord> clockOut(String recordId) async {
    try {
      final now = DateTime.now();

      final response = await _supabase
          .from(SupaTables.attendanceRecords)
          .update({
            'clock_out': now.toUtc().toIso8601String(),
          })
          .eq('id', recordId)
          .select('*, ${SupaTables.employees}(name)')
          .single();

      AppLogger.info(
        'Record $recordId clocked out',
        tag: 'AttendanceRepository',
      );

      return AttendanceRecord.fromJson(response);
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
      final now = DateTime.now();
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
  // EMPLOYEE MANAGEMENT
  // ============================================

  /// Tambah karyawan baru
  Future<Employee> addEmployee({
    required String name,
    required String pin,
  }) async {
    try {
      final response = await _supabase
          .from(SupaTables.employees)
          .insert({
            'name': name,
            'pin': pin,
            'is_active': true,
          })
          .select()
          .single();

      AppLogger.info(
        'Employee added: $name',
        tag: 'AttendanceRepository',
      );

      return Employee.fromJson(response);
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

  /// Update karyawan (nama, PIN, atau status aktif)
  Future<Employee> updateEmployee(
    String id, {
    String? name,
    String? pin,
    bool? isActive,
  }) async {
    try {
      final updateData = <String, dynamic>{};
      if (name != null) updateData['name'] = name;
      if (pin != null) updateData['pin'] = pin;
      if (isActive != null) updateData['is_active'] = isActive;

      if (updateData.isEmpty) {
        throw Exception('Tidak ada data yang diupdate');
      }

      final response = await _supabase
          .from(SupaTables.employees)
          .update(updateData)
          .eq('id', id)
          .select()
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
}
