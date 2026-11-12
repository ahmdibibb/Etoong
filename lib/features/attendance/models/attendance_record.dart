class AttendanceRecord {
  final String id;
  final String employeeId;
  final String? employeeName; // joined dari employees
  final DateTime clockIn;
  final DateTime? clockOut; // null = belum clock out
  final String? notes;
  final DateTime createdAt;

  /// Tanggal absensi menurut zona waktu Asia/Jakarta (ditetapkan server).
  final DateTime? date;

  /// Status kehadiran; default server `Hadir`.
  final String? status;

  const AttendanceRecord({
    required this.id,
    required this.employeeId,
    this.employeeName,
    required this.clockIn,
    this.clockOut,
    this.notes,
    required this.createdAt,
    this.date,
    this.status,
  });

  /// Helper: apakah sudah clock out
  bool get isCheckedOut => clockOut != null;

  /// Helper: durasi kerja (null jika belum clock out)
  Duration? get workDuration => clockOut?.difference(clockIn);

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) {
    // Handle joined employee data
    final employeeData = json['employees'] as Map<String, dynamic>?;
    final rawDate = json['date'] as String?;

    return AttendanceRecord(
      id: json['id'] as String,
      employeeId: json['employee_id'] as String,
      employeeName: employeeData?['name'] as String?,
      clockIn: DateTime.parse(json['clock_in'] as String).toLocal(),
      clockOut: json['clock_out'] != null
          ? DateTime.parse(json['clock_out'] as String).toLocal()
          : null,
      notes: json['notes'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      date: rawDate == null ? null : DateTime.parse(rawDate),
      status: json['status'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'employee_id': employeeId,
    'clock_in': clockIn.toUtc().toIso8601String(),
    'clock_out': clockOut?.toUtc().toIso8601String(),
    'notes': notes,
  };

  AttendanceRecord copyWith({
    String? id,
    String? employeeId,
    String? employeeName,
    DateTime? clockIn,
    DateTime? clockOut,
    String? notes,
    DateTime? createdAt,
    DateTime? date,
    String? status,
  }) {
    return AttendanceRecord(
      id: id ?? this.id,
      employeeId: employeeId ?? this.employeeId,
      employeeName: employeeName ?? this.employeeName,
      clockIn: clockIn ?? this.clockIn,
      clockOut: clockOut ?? this.clockOut,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      date: date ?? this.date,
      status: status ?? this.status,
    );
  }
}
