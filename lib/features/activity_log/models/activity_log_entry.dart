import '../../../config/permissions.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';

/// Enam kelompok filter jenis aktivitas (K38).
enum ActivityFilterGroup {
  cashierAndDrawer('Kasir dan laci'),
  employeesAndPin('Karyawan, absensi, dan PIN'),
  devicesAndPairing('Perangkat dan kode pasang'),
  productsAndStock('Produk dan stok'),
  settingsAndBranches('Pengaturan dan cabang'),
  other('Lainnya');

  const ActivityFilterGroup(this.label);

  final String label;
}

const Map<String, ActivityFilterGroup> _actionGroupMap = {
  // Kasir dan laci
  'shift.opened': ActivityFilterGroup.cashierAndDrawer,
  'shift.closed': ActivityFilterGroup.cashierAndDrawer,
  'shift.cash_movement': ActivityFilterGroup.cashierAndDrawer,
  'employee.device_login': ActivityFilterGroup.cashierAndDrawer,
  'employee.cashier_exit': ActivityFilterGroup.cashierAndDrawer,
  'phase3.v2_rpc_used': ActivityFilterGroup.cashierAndDrawer,
  'transaction.void': ActivityFilterGroup.cashierAndDrawer,
  'expense.recorded': ActivityFilterGroup.cashierAndDrawer,
  'expense.deleted': ActivityFilterGroup.cashierAndDrawer,
  'expense_category.created': ActivityFilterGroup.cashierAndDrawer,
  'expense_category.deleted': ActivityFilterGroup.cashierAndDrawer,

  // Karyawan, absensi, dan PIN
  'attendance.clocked_in': ActivityFilterGroup.employeesAndPin,
  'attendance.clocked_out': ActivityFilterGroup.employeesAndPin,
  'employee.created': ActivityFilterGroup.employeesAndPin,
  'employee.activated': ActivityFilterGroup.employeesAndPin,
  'employee.deactivated': ActivityFilterGroup.employeesAndPin,
  'employee.linked': ActivityFilterGroup.employeesAndPin,
  'employee.access_updated': ActivityFilterGroup.employeesAndPin,
  'employee.profile_updated': ActivityFilterGroup.employeesAndPin,
  'employee.branch_assigned': ActivityFilterGroup.employeesAndPin,
  'employee.pin_set': ActivityFilterGroup.employeesAndPin,
  'member.role_set': ActivityFilterGroup.employeesAndPin,
  'member.deactivated': ActivityFilterGroup.employeesAndPin,
  'reset_user_pin': ActivityFilterGroup.employeesAndPin,
  'pin.default_used': ActivityFilterGroup.employeesAndPin,
  'pin.default_created': ActivityFilterGroup.employeesAndPin,

  // Perangkat dan kode pasang
  'device.registered': ActivityFilterGroup.devicesAndPairing,
  'pairing_code.created': ActivityFilterGroup.devicesAndPairing,
  'pairing_code.revoked': ActivityFilterGroup.devicesAndPairing,
  'pairing_code.consumed': ActivityFilterGroup.devicesAndPairing,

  // Produk dan stok
  'product.price_changed': ActivityFilterGroup.productsAndStock,
  'product.reactivated': ActivityFilterGroup.productsAndStock,
  'product.deactivated': ActivityFilterGroup.productsAndStock,
  'product.deleted': ActivityFilterGroup.productsAndStock,
  'product_category.created': ActivityFilterGroup.productsAndStock,
  'product_category.renamed': ActivityFilterGroup.productsAndStock,
  'product_category.reactivated': ActivityFilterGroup.productsAndStock,
  'product_category.deactivated': ActivityFilterGroup.productsAndStock,
  'goods_receipt.posted': ActivityFilterGroup.productsAndStock,
  'opname.approved': ActivityFilterGroup.productsAndStock,
  'opname.rejected': ActivityFilterGroup.productsAndStock,
  'opname.posted': ActivityFilterGroup.productsAndStock,
  'supplier.created': ActivityFilterGroup.productsAndStock,
  'supplier.updated': ActivityFilterGroup.productsAndStock,

  // Pengaturan dan cabang
  'store.settings_updated': ActivityFilterGroup.settingsAndBranches,
  'organization.profile_updated': ActivityFilterGroup.settingsAndBranches,
  'branch.created': ActivityFilterGroup.settingsAndBranches,
  'branch.switched': ActivityFilterGroup.settingsAndBranches,
  'branch.profile_updated': ActivityFilterGroup.settingsAndBranches,
  'branch.activated': ActivityFilterGroup.settingsAndBranches,
  'branch.deactivated': ActivityFilterGroup.settingsAndBranches,
  'catalog.copied': ActivityFilterGroup.settingsAndBranches,
  'register.created': ActivityFilterGroup.settingsAndBranches,
  'register.updated': ActivityFilterGroup.settingsAndBranches,
  'register.activated': ActivityFilterGroup.settingsAndBranches,
  'register.deactivated': ActivityFilterGroup.settingsAndBranches,
  'onboarding.business_info_saved': ActivityFilterGroup.settingsAndBranches,
};

const Map<String, String> _actionLabels = {
  'shift.opened': 'Buka kasir',
  'shift.closed': 'Tutup kasir',
  'shift.cash_movement': 'Kas masuk/keluar',
  'employee.device_login': 'Masuk di perangkat',
  'employee.cashier_exit': 'Keluar kasir',
  'phase3.v2_rpc_used': 'Gunakan fitur kasir versi baru',
  'attendance.clocked_in': 'Absen masuk',
  'attendance.clocked_out': 'Absen pulang',
  'transaction.void': 'Batalkan transaksi',
  'expense.recorded': 'Catat pengeluaran',
  'expense.deleted': 'Hapus pengeluaran',
  'expense_category.created': 'Buat kategori pengeluaran',
  'expense_category.deleted': 'Hapus kategori pengeluaran',
  'employee.created': 'Tambah karyawan',
  'employee.activated': 'Aktifkan karyawan',
  'employee.deactivated': 'Nonaktifkan karyawan',
  'employee.linked': 'Hubungkan akun karyawan',
  'employee.access_updated': 'Ubah akses cabang karyawan',
  'employee.profile_updated': 'Ubah profil karyawan',
  'employee.branch_assigned': 'Atur penugasan cabang',
  'employee.pin_set': 'Atur PIN karyawan',
  'member.role_set': 'Ubah peran anggota',
  'member.deactivated': 'Nonaktifkan anggota',
  'reset_user_pin': 'Reset PIN',
  'pin.default_used': 'Gunakan PIN bawaan',
  'pin.default_created': 'Siapkan PIN bawaan',
  'device.registered': 'Pasang perangkat',
  'pairing_code.created': 'Buat kode pasang',
  'pairing_code.revoked': 'Cabut kode pasang',
  'pairing_code.consumed': 'Pakai kode pasang',
  'product.price_changed': 'Ubah harga produk',
  'product.reactivated': 'Aktifkan produk',
  'product.deactivated': 'Nonaktifkan produk',
  'product.deleted': 'Hapus produk',
  'product_category.created': 'Buat kategori produk',
  'product_category.renamed': 'Ubah nama kategori produk',
  'product_category.reactivated': 'Aktifkan kategori produk',
  'product_category.deactivated': 'Nonaktifkan kategori produk',
  'goods_receipt.posted': 'Terima barang pembelian',
  'opname.approved': 'Setujui stok opname',
  'opname.rejected': 'Tolak stok opname',
  'opname.posted': 'Posting hasil stok opname',
  'supplier.created': 'Tambah pemasok',
  'supplier.updated': 'Ubah pemasok',
  'store.settings_updated': 'Ubah pengaturan cabang',
  'organization.profile_updated': 'Ubah profil usaha',
  'branch.created': 'Buat cabang',
  'branch.switched': 'Pindah cabang aktif',
  'branch.profile_updated': 'Ubah profil cabang',
  'branch.activated': 'Aktifkan cabang',
  'branch.deactivated': 'Nonaktifkan cabang',
  'catalog.copied': 'Salin katalog cabang',
  'register.created': 'Tambah laci kasir',
  'register.updated': 'Ubah laci kasir',
  'register.activated': 'Aktifkan laci kasir',
  'register.deactivated': 'Nonaktifkan laci kasir',
  'onboarding.business_info_saved': 'Simpan profil usaha awal',
};

ActivityFilterGroup filterGroupForAction(String action) {
  return _actionGroupMap[action] ?? ActivityFilterGroup.other;
}

/// Mengembalikan filter aksi server `(actions, excludeActions)` untuk
/// kelompok filter [groups] (L4.T5):
/// - kosong -> `(null, null)` (tanpa filter jenis)
/// - `Lainnya` tidak terpilih -> `actions = semua aksi terpetakan milik kelompok terpilih`, `excludeActions = null`
/// - `Lainnya` terpilih -> `actions = null`, `excludeActions = semua aksi terpetakan di luar kelompok terpilih`
({List<String>? actions, List<String>? excludeActions}) actionFilterForGroups(
  Set<ActivityFilterGroup> groups,
) {
  if (groups.isEmpty) {
    return (actions: null, excludeActions: null);
  }
  if (!groups.contains(ActivityFilterGroup.other)) {
    return (
      actions: [
        for (final entry in _actionGroupMap.entries)
          if (groups.contains(entry.value)) entry.key,
      ],
      excludeActions: null,
    );
  }
  return (
    actions: null,
    excludeActions: [
      for (final entry in _actionGroupMap.entries)
        if (!groups.contains(entry.value)) entry.key,
    ],
  );
}

/// Label Indonesia aman untuk aksi log aktivitas (K37).
String activityActionLabel(String action) {
  return _actionLabels[action] ?? 'Aktivitas sistem';
}

({String sentence, String? detail}) describeActivity(ActivityLogEntry entry) {
  final name = _nonEmpty(entry.actorName);
  final actor = name != null && !name.contains('@') ? name : 'Pengguna';
  final label = entry.actionLabel;
  final action = _actionLabels.containsKey(entry.action)
      ? '${label[0].toLowerCase()}${label.substring(1)}'
      : label;
  final time = AppDateFormat.dateTimeShortId.format(
    DateRange.toJakarta(entry.createdAt),
  );
  final code = switch (entry.action) {
    'shift.opened' ||
    'shift.closed' ||
    'shift.cash_movement' ||
    'register.activated' ||
    'register.deactivated' => _nonEmpty(entry.detail?['register_code']),
    'register.created' ||
    'register.updated' => _nonEmpty(entry.detail?['code']),
    _ => null,
  };
  final details = [
    if (code != null) 'Laci $code',
    if (code == null || !entry.action.startsWith('register.'))
      ?entry.summaryDetail,
  ];
  return (
    sentence: '$actor $action di ${entry.storeName} · $time WIB',
    detail: details.isEmpty ? null : details.join(' · '),
  );
}

/// Satu entri log aktivitas yang dikembalikan RPC `list_activity_log`.
class ActivityLogEntry {
  const ActivityLogEntry({
    required this.id,
    required this.storeId,
    required this.storeName,
    this.actorId,
    this.actorName,
    required this.action,
    this.targetType,
    this.targetId,
    this.detail,
    required this.createdAt,
  });

  factory ActivityLogEntry.fromJson(Map<String, dynamic> row) {
    final rawDetail = row['detail'];
    return ActivityLogEntry(
      id: row['id'] as String,
      storeId: row['store_id'] as String,
      storeName: row['store_name'] as String,
      actorId: row['actor_id'] as String?,
      actorName: row['actor_name'] as String?,
      action: row['action'] as String,
      targetType: row['target_type'] as String?,
      targetId: row['target_id'] as String?,
      detail: rawDetail is Map ? Map<String, dynamic>.from(rawDetail) : null,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }

  final String id;
  final String storeId;
  final String storeName;
  final String? actorId;
  final String? actorName;
  final String action;
  final String? targetType;
  final String? targetId;
  final Map<String, dynamic>? detail;
  final DateTime createdAt;

  ActivityFilterGroup get group => filterGroupForAction(action);

  String get actionLabel => activityActionLabel(action);

  /// `true` bila log menandai penggunaan PIN bawaan (D19c).
  bool get usesDefaultPin {
    if (!_actionLabels.containsKey(action)) return false;
    if (action == 'pin.default_used') return true;
    final d = detail;
    if (d == null) return false;
    if (d['used_default_pin'] == true) return true;
    if ((action == 'reset_user_pin' || action == 'employee.pin_set') &&
        d['is_default'] == true) {
      return true;
    }
    return false;
  }

  /// Ringkasan ter-whitelist tanpa JSON mentah (K37).
  /// Mengembalikan `null` untuk aksi tak dikenal atau jika tidak ada detail aman.
  String? get summaryDetail {
    if (!_actionLabels.containsKey(action)) return null;
    final d = detail;
    if (d == null || d.isEmpty) return null;

    switch (action) {
      case 'shift.opened':
        final cash = _asInt(d['opening_cash']);
        return cash == null
            ? null
            : 'Modal awal ${CurrencyFormatter.format(cash)}';

      case 'shift.closed':
        final parts = <String>[];
        final closing = _asInt(d['closing_cash']);
        if (closing != null) {
          parts.add('Kas akhir ${CurrencyFormatter.format(closing)}');
        }
        final diff = _asInt(d['difference']);
        if (diff != null && diff != 0) {
          final sign = diff > 0 ? '+' : '-';
          parts.add('Selisih $sign${CurrencyFormatter.format(diff.abs())}');
        }
        final override = _nonEmpty(d['manager_override_reason']);
        if (override != null) parts.add('Alasan: $override');
        return parts.isEmpty ? null : parts.join(' · ');

      case 'shift.cash_movement':
        final type = d['type'] == 'in'
            ? 'Kas masuk'
            : d['type'] == 'out'
            ? 'Kas keluar'
            : null;
        final amount = _asInt(d['amount']);
        final reason = _nonEmpty(d['reason']);
        final parts = [
          ?type,
          if (amount != null) CurrencyFormatter.format(amount),
          ?reason,
        ];
        return parts.isEmpty ? null : parts.join(' · ');

      case 'transaction.void':
      case 'opname.rejected':
      case 'register.activated':
      case 'register.deactivated':
        final reason = _nonEmpty(d['reason']);
        return reason == null ? null : 'Alasan: $reason';

      case 'expense.recorded':
      case 'expense.deleted':
        final category = _nonEmpty(d['category']);
        final amount = _asInt(d['amount']);
        final parts = [
          ?category,
          if (amount != null) CurrencyFormatter.format(amount),
        ];
        return parts.isEmpty ? null : parts.join(' · ');

      case 'employee.created':
        final name = _nonEmpty(d['name']);
        final role = _roleText(d['role']);
        final parts = [?name, ?role];
        return parts.isEmpty ? null : parts.join(' · ');

      case 'employee.access_updated':
      case 'member.role_set':
        final role = _roleText(d['role']);
        return role == null ? null : 'Peran: $role';

      case 'employee.profile_updated':
        final raw = d['changed_fields'];
        if (raw is! List || raw.isEmpty) return null;
        final labels = raw
            .whereType<String>()
            .map(_profileFieldLabel)
            .whereType<String>()
            .toList();
        return labels.isEmpty ? null : 'Data diubah: ${labels.join(', ')}';

      case 'reset_user_pin':
      case 'employee.pin_set':
        return d['is_default'] == true
            ? 'Memakai PIN bawaan 123456'
            : 'PIN baru diterapkan';

      case 'pin.default_used':
        final purpose = switch (d['purpose']) {
          'void_transaction' => 'Batalkan transaksi',
          'close_shift' || 'force_close_shift' => 'Tutup kasir',
          _ => null,
        };
        return purpose == null ? null : 'Untuk: $purpose';

      case 'employee.device_login':
        return _nonEmpty(d['device_name']);

      case 'device.registered':
      case 'product.reactivated':
      case 'product.deactivated':
      case 'product.deleted':
      case 'product_category.created':
      case 'product_category.reactivated':
      case 'product_category.deactivated':
      case 'supplier.created':
      case 'supplier.updated':
      case 'branch.profile_updated':
      case 'branch.activated':
      case 'branch.deactivated':
      case 'organization.profile_updated':
        return _nonEmpty(d['name']);

      case 'product_category.renamed':
        final oldName = _nonEmpty(d['old_name']);
        final newName = _nonEmpty(d['name']);
        if (oldName != null && newName != null) return '$oldName → $newName';
        return newName;

      case 'product.price_changed':
        final name = _nonEmpty(d['product_name']);
        final oldPrice = _asInt(d['old_price']);
        final newPrice = _asInt(d['new_price']);
        if (oldPrice != null && newPrice != null) {
          final priceRange =
              '${CurrencyFormatter.format(oldPrice)} → ${CurrencyFormatter.format(newPrice)}';
          return name == null ? priceRange : '$name: $priceRange';
        }
        return name;

      case 'goods_receipt.posted':
        final received = _asInt(d['received']);
        return received == null ? null : '$received item diterima';

      case 'opname.posted':
        final adjusted = _asInt(d['adjusted']);
        return adjusted == null ? null : '$adjusted produk disesuaikan';

      case 'catalog.copied':
        final count = _asInt(d['count']);
        return count == null ? null : '$count produk disalin';

      case 'register.created':
      case 'register.updated':
        final name = _nonEmpty(d['name']);
        final code = _nonEmpty(d['code']);
        if (name != null && code != null) return '$name ($code)';
        return name ?? code;

      case 'store.settings_updated':
        final changed = d['changed'];
        if (changed is! List || changed.isEmpty) return null;
        final newMap = d['new'] is Map ? d['new'] as Map : const {};
        if (changed.contains('auto_lock_minutes')) {
          final mins = _asInt(newMap['auto_lock_minutes']);
          if (mins != null) {
            return mins == 0
                ? 'Kunci otomatis dimatikan'
                : 'Kunci otomatis: $mins menit';
          }
        }
        return null;

      default:
        return null;
    }
  }
}

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.round();
  return null;
}

String? _nonEmpty(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String? _roleText(Object? value) {
  final role = _nonEmpty(value);
  if (role == null || !StoreRole.all.contains(role)) return null;
  return StoreRole.labelOf(role);
}

String? _profileFieldLabel(String field) {
  return switch (field) {
    'name' => 'Nama',
    'position' => 'Jabatan',
    'phone' => 'No. ponsel',
    'employee_number' => 'NIP',
    'contact_email' => 'Email kontak',
    'role' => 'Peran',
    _ => null,
  };
}
