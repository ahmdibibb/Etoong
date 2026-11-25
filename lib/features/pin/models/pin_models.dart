/// Hasil verifikasi PIN dari server. Server mengembalikan hasil biasa
/// (bukan exception) untuk PIN salah, terkunci, atau belum punya PIN.
class PinCheckResult {
  const PinCheckResult({
    required this.ok,
    this.reason,
    this.remainingAttempts = 0,
    this.lockedUntil,
    this.proofId,
  });

  final bool ok;
  final String? reason;
  final int remainingAttempts;
  final DateTime? lockedUntil;
  final String? proofId;

  factory PinCheckResult.fromJson(Map<String, dynamic> json) {
    final locked = json['locked_until'];
    return PinCheckResult(
      ok: json['ok'] == true,
      reason: json['reason'] as String?,
      remainingAttempts: (json['remaining_attempts'] as num?)?.toInt() ?? 0,
      lockedUntil: locked is String
          ? DateTime.tryParse(locked)?.toLocal()
          : null,
      proofId: json['proof_id'] as String?,
    );
  }

  /// Pesan Indonesia polos untuk layar. Kosong bila [ok].
  String get message {
    if (ok) return '';
    switch (reason) {
      case 'locked':
        final minutes = lockedUntil == null
            ? 15
            : (lockedUntil!.difference(DateTime.now()).inMinutes + 1).clamp(
                1,
                15,
              );
        return 'PIN terkunci. Coba lagi dalam $minutes menit.';
      case 'no_pin':
        return 'PIN belum dibuat untuk akun atau karyawan ini.';
      default:
        return 'PIN salah. Sisa $remainingAttempts percobaan.';
    }
  }
}

/// Hasil verifikasi PIN yang gagal tetapi bukan exception server.
class PinVerificationException implements Exception {
  const PinVerificationException(this.result);

  final PinCheckResult result;

  @override
  String toString() => result.message;
}

/// Status PIN akun yang sedang masuk.
class MyPinStatus {
  const MyPinStatus({
    required this.hasPin,
    required this.mustChange,
    this.isDefault = false,
    this.lockedUntil,
  });

  final bool hasPin;
  final bool mustChange;
  final bool isDefault;
  final DateTime? lockedUntil;

  factory MyPinStatus.fromJson(Map<String, dynamic> json) {
    final locked = json['locked_until'];
    return MyPinStatus(
      hasPin: json['has_pin'] == true,
      mustChange: json['must_change'] == true,
      isDefault: json['is_default'] == true,
      lockedUntil: locked is String
          ? DateTime.tryParse(locked)?.toLocal()
          : null,
    );
  }
}
