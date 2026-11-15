import '../../pin/models/pin_models.dart';
import 'attendance_record.dart';

/// Hasil absensi dari server: PIN salah/terkunci dikembalikan sebagai hasil
/// biasa tanpa mencatat absensi.
class ClockResult {
  const ClockResult({required this.check, this.record});

  final PinCheckResult check;
  final AttendanceRecord? record;

  bool get ok => check.ok;
  String get message => check.message;
}
