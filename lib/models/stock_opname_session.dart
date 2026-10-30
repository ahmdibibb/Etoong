class StockOpnameSession {
  final String id;
  final String storeId;
  final DateTime sessionDate;
  final String status;
  final String? notes;
  final String createdBy;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  const StockOpnameSession({
    required this.id,
    required this.storeId,
    required this.sessionDate,
    required this.status,
    this.notes,
    required this.createdBy,
    this.startedAt,
    this.completedAt,
    this.cancelledAt,
    required this.createdAt,
    required this.updatedAt,
  });

  factory StockOpnameSession.fromJson(Map<String, dynamic> json) {
    return StockOpnameSession(
      id: json['id'] as String,
      storeId: json['store_id'] as String,
      sessionDate: DateTime.parse(json['session_date'] as String),
      status: json['status'] as String,
      notes: json['notes'] as String?,
      createdBy: json['created_by'] as String,
      startedAt: json['started_at'] != null
          ? DateTime.parse(json['started_at'] as String)
          : null,
      completedAt: json['completed_at'] != null
          ? DateTime.parse(json['completed_at'] as String)
          : null,
      cancelledAt: json['cancelled_at'] != null
          ? DateTime.parse(json['cancelled_at'] as String)
          : null,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() => {'notes': notes};

  StockOpnameSession copyWith({
    String? id,
    String? storeId,
    DateTime? sessionDate,
    String? status,
    String? notes,
    String? createdBy,
    DateTime? startedAt,
    DateTime? completedAt,
    DateTime? cancelledAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return StockOpnameSession(
      id: id ?? this.id,
      storeId: storeId ?? this.storeId,
      sessionDate: sessionDate ?? this.sessionDate,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      createdBy: createdBy ?? this.createdBy,
      startedAt: startedAt ?? this.startedAt,
      completedAt: completedAt ?? this.completedAt,
      cancelledAt: cancelledAt ?? this.cancelledAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Status badges untuk UI
  String get statusLabel {
    switch (status) {
      case 'draft':
        return 'Draft';
      case 'in_progress':
        return 'Berlangsung';
      case 'completed':
        return 'Selesai';
      case 'cancelled':
        return 'Dibatalkan';
      default:
        return status;
    }
  }

  /// Warna badge status
  String get statusColor {
    switch (status) {
      case 'draft':
        return '#95A5A6'; // Abu-abu
      case 'in_progress':
        return '#3498DB'; // Biru
      case 'completed':
        return '#27AE60'; // Hijau
      case 'cancelled':
        return '#E74C3C'; // Merah
      default:
        return '#95A5A6';
    }
  }

  bool get canStart => status == 'draft';
  bool get canFinalize => status == 'in_progress';
  bool get canCancel => status == 'draft' || status == 'in_progress';
  bool get isEditable => status == 'in_progress';
}
