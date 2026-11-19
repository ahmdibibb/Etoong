import '../../pin/models/pin_models.dart';
import 'attendance_record.dart';

/// Hasil absensi dari server: PIN salah/terkunci dikembalikan sebagai hasil
/// biasa tanpa mencatat absensi.
class ClockResult {
  const ClockResult({
    required this.check,
    this.record,
    this.mustChangePin = false,
  });

  final PinCheckResult check;
  final AttendanceRecord? record;
  final bool mustChangePin;

  bool get ok => check.ok;
  String get message {
    if (!ok) return check.message;
    if (mustChangePin) {
      return 'Absensi berhasil. Ganti PIN awal setelah ini.';
    }
    return '';
  }
}
