import '../../../config/supabase_config.dart';
import '../../../config/supabase_tables.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/date_range.dart';
import '../models/employee.dart';
import '../models/employee_branch.dart';
import '../models/attendance_record.dart';
import '../models/clock_result.dart';
import '../../pin/models/pin_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Explicit column list for employee queries.
/// Never select pin_hash or *.
const _employeeCols =
    'id, name, is_active, created_at, store_id, organization_id';

class AttendanceRepository {
  AttendanceRepository({SupabaseClient? client})
    : _supabase = client ?? SupabaseConfig.client;

  final SupabaseClient _supabase;

  // ============================================
  // EMPLOYEE QUERIES
  // ============================================

  /// Ambil karyawan aktif yang dapat absen di cabang aktif.
  Future<List<Employee>> getActiveEmployees() async {
    try {
      final response = await _supabase.rpc('list_employees_for_attendance');

      return (response as List)
          .map(
            (json) => Employee.fromJson({
              ...Map<String, dynamic>.from(json as Map),
              'id': json['employee_id'],
            }),
          )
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

      return (response as List).map((json) => Employee.fromJson(json)).toList();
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
  // ATTENDANCE RECORDS
  // ============================================

  /// Ambil record absensi hari ini untuk karyawan tertentu.
  /// Return null jika belum clock in hari ini.
  /// Memakai kolom `date` yang ditetapkan server dalam kalender Jakarta,
  /// bukan rentang `clock_in` lokal perangkat.
  Future<AttendanceRecord?> getTodayRecord(String employeeId) async {
    try {
      final today = DateRange.toDateString(DateRange.nowJakarta());

      final response = await _supabase
          .from(SupaTables.attendanceRecords)
          .select('*, ${SupaTables.employees}(name)')
          .eq('employee_id', employeeId)
          .eq('date', today)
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

  /// Clock in via server RPC. PIN diverifikasi dan dihitung server.
  Future<ClockResult> clockIn(String employeeId, String pin) async {
    try {
      final result = await _supabase.rpc(
        'employee_clock_in',
        params: {'p_employee_id': employeeId, 'p_pin': pin},
      );

      final json = Map<String, dynamic>.from(result as Map);
      final check = PinCheckResult.fromJson(json);
      if (!check.ok) {
        return ClockResult(check: check);
      }

      AppLogger.info(
        'Employee $employeeId clocked in',
        tag: 'AttendanceRepository',
      );

      return ClockResult(
        check: check,
        record: AttendanceRecord.fromJson(json),
        mustChangePin: json['must_change_pin'] == true,
      );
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

  /// Clock out via server RPC. PIN diverifikasi dan dihitung server.
  Future<ClockResult> clockOut(String employeeId, String pin) async {
    try {
      final result = await _supabase.rpc(
        'employee_clock_out',
        params: {'p_employee_id': employeeId, 'p_pin': pin},
      );

      final json = Map<String, dynamic>.from(result as Map);
      final check = PinCheckResult.fromJson(json);
      if (!check.ok) {
        return ClockResult(check: check);
      }

      AppLogger.info(
        'Employee $employeeId clocked out',
        tag: 'AttendanceRepository',
      );

      return ClockResult(
        check: check,
        record: AttendanceRecord.fromJson(json),
        mustChangePin: json['must_change_pin'] == true,
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error clocking out employee $employeeId',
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
      final dateString = DateRange.toDateString(date);

      final response = await _supabase
          .from(SupaTables.attendanceRecords)
          .select('*, ${SupaTables.employees}(name)')
          .eq('date', dateString)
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
        params: {'p_name': name, 'p_pin': pin},
      );

      AppLogger.info('Employee added: $name', tag: 'AttendanceRepository');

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

  /// Set/reset PIN karyawan via RPC (hashed server-side).
  ///
  /// [actorPin] diverifikasi lebih dulu dengan tujuan 'reset_pin'; bukti
  /// sekali pakai 60 detik dikonsumsi server.
  Future<void> setPin(
    String employeeId,
    String newPin, {
    required String actorPin,
  }) async {
    try {
      final proofResult = await _supabase.rpc(
        'verify_my_pin',
        params: {'p_pin': actorPin, 'p_purpose': 'reset_pin'},
      );
      final check = PinCheckResult.fromJson(
        Map<String, dynamic>.from(proofResult as Map),
      );
      if (!check.ok) {
        throw PinVerificationException(check);
      }

      await _supabase.rpc(
        'set_employee_pin',
        params: {'p_employee_id': employeeId, 'p_pin': newPin},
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

  // ============================================
  // BRANCH ASSIGNMENT (via RPC)
  // ============================================

  /// Daftar cabang tempat karyawan boleh absen.
  Future<List<EmployeeBranch>> getEmployeeBranches(String employeeId) async {
    try {
      final result = await _supabase.rpc(
        'list_employee_branches',
        params: {'p_employee_id': employeeId},
      );

      return (result as List)
          .map((json) => EmployeeBranch.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error listing branches for employee $employeeId',
        tag: 'AttendanceRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Aktifkan atau nonaktifkan assignment cabang.
  ///
  /// Home branch karyawan ditolak server; nonaktifkan karyawan bila ingin
  /// menghentikan seluruh akses absensi.
  Future<EmployeeBranch> setEmployeeBranch({
    required String employeeId,
    required String storeId,
    required bool isActive,
  }) async {
    try {
      final result = await _supabase.rpc(
        'assign_employee_branch',
        params: {
          'p_employee_id': employeeId,
          'p_store_id': storeId,
          'p_is_active': isActive,
        },
      );

      final json = Map<String, dynamic>.from(result as Map);
      return EmployeeBranch(
        id: json['id'] as String,
        storeId: json['store_id'] as String,
        storeName: '',
        isActive: json['is_active'] as bool? ?? isActive,
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error assigning employee $employeeId to store $storeId',
        tag: 'AttendanceRepository',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}
