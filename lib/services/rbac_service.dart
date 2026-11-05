import '../config/permissions.dart';
import '../config/supabase_config.dart';
import '../config/supabase_tables.dart';
import '../models/store_member.dart';
import '../utils/app_logger.dart';

/// Akses server untuk RBAC Phase 2.
///
/// Peran & izin SELALU dibaca dari server (`current_store_role()` +
/// `store_role_permissions`); client tidak pernah menebak hak aksesnya sendiri.
class RbacService {
  final _client = SupabaseConfig.client;

  /// Peran efektif + seluruh izin yang dimilikinya pada toko aktif.
  Future<StoreAccess> fetchAccess() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return StoreAccess.empty;

      final roleResponse = await _client.rpc('current_store_role');
      final role = (roleResponse as String?)?.trim() ?? '';
      if (role.isEmpty) return StoreAccess.empty;

      final permissionRows = await _client
          .from(SupaTables.storeRolePermissions)
          .select('permission')
          .eq('role', role);

      final permissions = (permissionRows as List)
          .map((row) => row['permission'] as String)
          .toSet();

      return StoreAccess(role: role, permissions: permissions);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching store access',
        tag: 'RbacService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Daftar anggota toko aktif (termasuk yang nonaktif) + profilnya.
  Future<List<StoreMember>> fetchMembers() async {
    try {
      final rows = await _client
          .from(SupaTables.storeMembers)
          .select('store_id, user_id, role, is_active, created_at')
          .order('created_at');

      final members = (rows as List)
          .map((json) => StoreMember.fromJson(json as Map<String, dynamic>))
          .toList();

      if (members.isEmpty) return members;

      final profileRows = await _client
          .from(SupaTables.profiles)
          .select('id, full_name, email')
          .inFilter('id', members.map((m) => m.userId).toList());

      final profiles = <String, Map<String, dynamic>>{
        for (final row in profileRows as List)
          (row as Map<String, dynamic>)['id'] as String: row,
      };

      return members.map((member) {
        final profile = profiles[member.userId];
        if (profile == null) return member;
        return member.copyWith(
          fullName: profile['full_name'] as String?,
          email: profile['email'] as String?,
        );
      }).toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error fetching store members',
        tag: 'RbacService',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Tetapkan peran anggota berdasarkan email (server yang memvalidasi
  /// kepemilikan toko, peran yang sah, serta larangan mengubah pemilik).
  Future<Map<String, dynamic>> upsertMember({
    required String email,
    required String role,
  }) async {
    final response = await _client.rpc(
      'upsert_store_member',
      params: {'p_email': email, 'p_role': role},
    );
    return Map<String, dynamic>.from(response as Map);
  }

  /// Nonaktifkan akses anggota (tidak menghapus data historis).
  Future<void> deactivateMember(String userId) async {
    await _client.rpc('deactivate_store_member', params: {'p_user_id': userId});
  }

  /// Daftar peran yang dikenal (untuk dropdown kelola akses).
  List<String> get assignableRoles => StoreRole.assignable;

  /// Label peran.
  String roleLabel(String role) => StoreRole.labelOf(role);

  /// Semua kunci izin yang dikenal client.
  List<String> get allPermissions => Perm.labels.keys.toList();
}
