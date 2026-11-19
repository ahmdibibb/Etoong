/// Data perangkat terdaftar dan karyawan pada layar masuk.
///
/// Email sintetis karyawan tidak pernah dikirim server dan tidak dimodelkan.
class DeviceEmployee {
  const DeviceEmployee({
    required this.employeeId,
    required this.name,
    required this.locked,
  });

  final String employeeId;
  final String name;
  final bool locked;

  factory DeviceEmployee.fromJson(Map<String, dynamic> json) => DeviceEmployee(
    employeeId: json['employee_id'] as String,
    name: json['name'] as String? ?? '',
    locked: json['locked'] == true,
  );
}

class RegisteredDevice {
  const RegisteredDevice({
    required this.id,
    required this.name,
    this.createdAt,
    this.lastUsedAt,
  });

  final String id;
  final String name;
  final DateTime? createdAt;
  final DateTime? lastUsedAt;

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
      );
}

class DeviceLoginResult {
  const DeviceLoginResult({
    required this.tokenHash,
    required this.storeId,
    required this.mustChangePin,
  });

  final String tokenHash;
  final String storeId;
  final bool mustChangePin;
}

/// Kegagalan Edge Function dengan status HTTP; `retryAfter` hanya untuk 429.
class DeviceApiException implements Exception {
  const DeviceApiException(this.status, {this.retryAfter});

  final int status;
  final int? retryAfter;

  bool get unauthorized => status == 401;
  bool get throttled => status == 429;

  String get message {
    if (throttled) {
      final seconds = retryAfter ?? 60;
      final minutes = (seconds / 60).ceil();
      return 'Terlalu banyak percobaan. Coba lagi dalam $minutes menit.';
    }
    if (unauthorized) return 'Perangkat tidak dikenali. Masuk dengan email.';
    return 'Tidak dapat menghubungi server. Periksa koneksi.';
  }

  @override
  String toString() => message;
}
