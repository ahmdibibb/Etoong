import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/register.dart';

class RegisterService {
  RegisterService({SupabaseClient? client}) : _providedClient = client;

  final SupabaseClient? _providedClient;

  SupabaseClient get _client => _providedClient ?? SupabaseConfig.client;

  Future<List<Register>> fetchRegisters({bool includeInactive = false}) async {
    final response = await _client.rpc(
      'list_authorized_registers',
      params: {'p_include_inactive': includeInactive},
    );
    return (response as List)
        .map((row) => Register.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList(growable: false);
  }

  Future<Register> createRegister({
    required String code,
    required String name,
  }) async {
    final response = await _client.rpc(
      'create_register',
      params: {'p_code': code, 'p_name': name},
    );
    return Register.fromJson(Map<String, dynamic>.from(response as Map));
  }

  Future<Register> updateRegister({
    required String registerId,
    required String code,
    required String name,
  }) async {
    final response = await _client.rpc(
      'update_register',
      params: {'p_register_id': registerId, 'p_code': code, 'p_name': name},
    );
    return Register.fromJson(Map<String, dynamic>.from(response as Map));
  }

  Future<void> setRegisterActive({
    required String registerId,
    required bool isActive,
    String? reason,
  }) async {
    await _client.rpc(
      'set_register_active',
      params: {
        'p_register_id': registerId,
        'p_is_active': isActive,
        'p_reason': reason,
      },
    );
  }
}
