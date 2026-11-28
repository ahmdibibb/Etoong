import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/supabase_config.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/app_logger.dart';
import '../../pin/repositories/pin_repository.dart';
import '../models/team_member.dart';

class EmployeeBranchAccessException implements Exception {
  const EmployeeBranchAccessException(this.message);

  final String message;

  @override
  String toString() => message;
}

final employeeServiceProvider = Provider<EmployeeService>((ref) {
  return EmployeeService(pinRepository: PinRepository());
});

/// Akses karyawan: daftar lewat RPC, mutasi lewat RPC/Edge Function.
///
/// Akun Auth tidak pernah dibuat dari client; Edge Function memakai service role
/// dan RPC server memeriksa izin `staff.manage` serta batas peran.
class EmployeeService {
  EmployeeService({
    required PinRepository pinRepository,
    SupabaseClient? client,
  }) : _pinRepository = pinRepository,
       _client = client ?? SupabaseConfig.client;

  final SupabaseClient _client;
  final PinRepository _pinRepository;

  Future<List<TeamMember>> listTeam(String storeId) async {
    try {
      final result = await _client.rpc(
        'list_team_members',
        params: {'p_store_id': storeId},
      );
      return (result as List)
          .map(
            (row) => TeamMember.fromJson(Map<String, dynamic>.from(row as Map)),
          )
          .toList();
    } catch (error, stackTrace) {
      AppLogger.error(
        'Error list_team_members',
        tag: 'EmployeeService',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// [employeeId] dibuat klien sekali per isian dan menjadi kunci idempotensi.
  Future<void> createEmployee({
    required String storeId,
    required String employeeId,
    required String fullName,
    required String role,
    required String? initialPin,
    required String actorPin,
    required List<String> branchIds,
    String? position,
    String? phone,
    String? employeeNumber,
    String? contactEmail,
  }) async {
    await _verifyActor(actorPin);
    await _invoke('create-employee', {
      'store_id': storeId,
      'employee_id': employeeId,
      'full_name': fullName,
      'role': role,
      'position': position,
      'phone': phone,
      'employee_number': employeeNumber,
      'contact_email': contactEmail,
      if (initialPin != null && initialPin.isNotEmpty)
        'initial_pin': initialPin,
    });
    if (branchIds.any((id) => id != storeId)) {
      try {
        await updateAccess(
          storeId: storeId,
          employeeId: employeeId,
          role: role,
          branchIds: branchIds,
        );
      } catch (error) {
        final message = errorCode(error) == '42501'
            ? 'Karyawan dibuat di cabang ini, tetapi Anda tidak berizin '
                  'mengatur cabang tambahan.'
            : isNetworkError(error)
            ? 'Karyawan dibuat di cabang ini, tetapi akses cabang lain gagal '
                  'karena koneksi terputus. Simpan lagi untuk mengulang.'
            : 'Karyawan dibuat di cabang ini, tetapi akses cabang lain gagal '
                  'disimpan. Simpan lagi untuk mengulang.';
        throw EmployeeBranchAccessException(message);
      }
    }
  }

  Future<void> updateProfile({
    required String storeId,
    required String employeeId,
    required String? position,
    required String? phone,
    required String? employeeNumber,
    required String? contactEmail,
  }) async {
    await _client.rpc(
      'update_employee_profile',
      params: {
        'p_store_id': storeId,
        'p_employee_id': employeeId,
        'p_position': position,
        'p_phone': phone,
        'p_employee_number': employeeNumber,
        'p_contact_email': contactEmail,
      },
    );
  }

  Future<void> linkEmployee({
    required String storeId,
    required String employeeId,
    required String? initialPin,
    required String actorPin,
  }) async {
    await _verifyActor(actorPin);
    await _invoke('migrate-employee', {
      'store_id': storeId,
      'employee_id': employeeId,
      if (initialPin != null && initialPin.isNotEmpty)
        'initial_pin': initialPin,
    });
  }

  Future<void> updateAccess({
    required String storeId,
    required String employeeId,
    required String? role,
    required List<String> branchIds,
  }) async {
    try {
      await _client.rpc(
        'update_employee_access',
        params: {
          'p_employee_id': employeeId,
          'p_store_id': storeId,
          'p_role': role,
          'p_branch_ids': branchIds,
        },
      );
    } catch (error, stackTrace) {
      AppLogger.error(
        'Error update_employee_access',
        tag: 'EmployeeService',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Reset PIN: akun memakai `reset_user_pin`, karyawan belum tertaut memakai
  /// `set_employee_pin`. Keduanya mengonsumsi bukti `reset_pin` dari aktor.
  Future<void> resetPin({
    required String employeeId,
    required String? userId,
    required String? newPin,
    required String actorPin,
  }) async {
    await _verifyActor(actorPin);
    final name = userId == null ? 'set_employee_pin' : 'reset_user_pin';
    await _client.rpc(
      name,
      params: userId == null
          ? {'p_employee_id': employeeId, 'p_pin': newPin}
          : {'p_user_id': userId, 'p_new_pin': newPin},
    );
  }

  /// Nonaktifkan/aktifkan tidak meminta PIN aktor; server memakai sesi pemanggil.
  Future<void> deactivate({
    required String storeId,
    required String employeeId,
  }) {
    return _invoke('deactivate-employee', {
      'store_id': storeId,
      'employee_id': employeeId,
    });
  }

  Future<void> activate({required String storeId, required String employeeId}) {
    return _invoke('activate-employee', {
      'store_id': storeId,
      'employee_id': employeeId,
    });
  }

  Future<void> _verifyActor(String actorPin) async {
    final result = await _pinRepository.verify(actorPin, purpose: 'reset_pin');
    if (!result.ok) throw Exception(result.message);
  }

  Future<void> _invoke(String name, Map<String, dynamic> body) async {
    try {
      final response = await _client.functions.invoke(name, body: body);
      final data = response.data;
      if (data is Map && data['error'] != null) {
        throw Exception(data['error'].toString());
      }
    } catch (error, stackTrace) {
      AppLogger.error(
        'Error Edge Function $name',
        tag: 'EmployeeService',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}
