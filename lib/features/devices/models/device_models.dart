/// Data perangkat terdaftar dan karyawan pada layar masuk.
///
/// Email sintetis karyawan tidak pernah dikirim server dan tidak dimodelkan.
class DeviceEmployee {
  const DeviceEmployee({
    required this.employeeId,
    required this.name,
    required this.locked,
    this.lockedUntil,
    this.pinIsDefault = false,
  });

  final String employeeId;
  final String name;
  final bool locked;
  final DateTime? lockedUntil;
  final bool pinIsDefault;

  factory DeviceEmployee.fromJson(Map<String, dynamic> json) => DeviceEmployee(
    employeeId: json['employee_id'] as String,
    name: json['name'] as String? ?? '',
    locked: json['locked'] == true,
    lockedUntil: DateTime.tryParse(json['locked_until'] as String? ?? ''),
    pinIsDefault: json['pin_is_default'] == true,
  );
}

typedef DeviceRoster = ({String? storeId, List<DeviceEmployee> employees});

class RegisteredDevice {
  const RegisteredDevice({
    required this.id,
    required this.name,
    this.createdAt,
    this.lastUsedAt,
    this.storeId,
    this.storeName,
  });

  final String id;
  final String name;
  final DateTime? createdAt;
  final DateTime? lastUsedAt;
  final String? storeId;
  final String? storeName;

  factory RegisteredDevice.fromJson(Map<String, dynamic> json) =>
      RegisteredDevice(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        createdAt: DateTime.tryParse(
          json['created_at'] as String? ?? '',
        )?.toLocal(),
        lastUsedAt: DateTime.tryParse(
          json['last_used_at'] as String? ?? '',
        )?.toLocal(),
        storeId: json['store_id'] as String?,
        storeName: json['store_name'] as String?,
      );
}

const pairingCodeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

String normalizePairingCode(String value) =>
    value.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

class PairingCode {
  const PairingCode({
    required this.id,
    required this.createdAt,
    required this.expiresAt,
  });

  final String id;
  final DateTime createdAt;
  final DateTime expiresAt;

  factory PairingCode.fromJson(Map<String, dynamic> json) => PairingCode(
    id: json['id'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
    expiresAt: DateTime.parse(json['expires_at'] as String),
  );
}

typedef CreatedPairingCode = ({
  String id,
  String code,
  DateTime expiresAt,
  String storeId,
});

/// Kegagalan Edge Function dengan status HTTP; `retryAfter` hanya untuk 429.
class DeviceApiException implements Exception {
  const DeviceApiException(this.status, {this.retryAfter});

  final int status;
  final int? retryAfter;

  bool get unauthorized => status == 401;
  bool get throttled => status == 429;

  String get message {
    if (throttled) {
      final seconds = retrySeconds;
      final minutes = (seconds / 60).ceil();
      return 'Terlalu banyak percobaan. Coba lagi dalam $minutes menit.';
    }
    if (unauthorized) return 'Perangkat tidak dikenali. Masuk dengan email.';
    return 'Tidak dapat menghubungi server. Periksa koneksi.';
  }

  int get retrySeconds => retryAfter ?? 60;

  @override
  String toString() => message;
}

class DevicePairingException extends DeviceApiException {
  const DevicePairingException(super.status, {super.retryAfter});

  @override
  String get message => switch (status) {
    0 => 'Tidak ada koneksi. Periksa jaringan lalu coba lagi.',
    400 => 'Kode pasang tidak valid atau sudah tidak berlaku.',
    429 => super.message,
    _ => 'Perangkat belum bisa dipasang. Coba lagi.',
  };
}
