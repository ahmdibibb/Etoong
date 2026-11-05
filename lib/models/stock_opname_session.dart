/// Sesi stok opname (`public.stock_opname_sessions`).
///
/// Alur status Phase 2:
/// `draft` → `counting` → (`recount`) → `awaiting_approval` → `posted`,
/// atau `cancelled`. Nilai `in_progress`/`review`/`completed` tetap dikenali
/// demi kompatibilitas data lama.
class StockOpnameSession {
  final String id;
  final String storeId;
  final DateTime sessionDate;
  final String status;
  final String? notes;
  final String? referenceNumber;
  final String? scopeCategory;
  final String createdBy;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;
  final DateTime? approvedAt;
  final DateTime? postedAt;
  final String? rejectionReason;
  final String? cancelReason;
  final bool requiresRecount;
  final String? recountReason;
  final int varianceSurplus;
  final int varianceDeficit;
  final int varianceValue;
  final DateTime createdAt;
  final DateTime updatedAt;

  const StockOpnameSession({
    required this.id,
    required this.storeId,
    required this.sessionDate,
    required this.status,
    this.notes,
    this.referenceNumber,
    this.scopeCategory,
    required this.createdBy,
    this.startedAt,
    this.completedAt,
    this.cancelledAt,
    this.approvedAt,
    this.postedAt,
    this.rejectionReason,
    this.cancelReason,
    this.requiresRecount = false,
    this.recountReason,
    this.varianceSurplus = 0,
    this.varianceDeficit = 0,
    this.varianceValue = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  factory StockOpnameSession.fromJson(Map<String, dynamic> json) {
    DateTime? parse(dynamic value) =>
        value == null ? null : DateTime.tryParse(value.toString());

    return StockOpnameSession(
      id: json['id'] as String,
      storeId: json['store_id'] as String,
      sessionDate:
          DateTime.tryParse(json['session_date'] as String? ?? '') ??
          DateTime.now(),
      status: json['status'] as String,
      notes: json['notes'] as String?,
      referenceNumber: json['reference_number'] as String?,
      scopeCategory: json['scope_category'] as String?,
      createdBy: json['created_by'] as String? ?? '',
      startedAt: parse(json['started_at']),
      completedAt: parse(json['completed_at']),
      cancelledAt: parse(json['cancelled_at']),
      approvedAt: parse(json['approved_at']),
      postedAt: parse(json['posted_at']),
      rejectionReason: json['rejection_reason'] as String?,
      cancelReason: json['cancel_reason'] as String?,
      requiresRecount: json['requires_recount'] as bool? ?? false,
      recountReason: json['recount_reason'] as String?,
      varianceSurplus: (json['variance_surplus'] as num?)?.toInt() ?? 0,
      varianceDeficit: (json['variance_deficit'] as num?)?.toInt() ?? 0,
      varianceValue: (json['variance_value'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updated_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  String get statusLabel {
    switch (status) {
      case 'draft':
        return 'Draft';
      case 'counting':
      case 'in_progress':
        return 'Menghitung';
      case 'review':
        return 'Review';
      case 'recount':
        return 'Hitung ulang';
      case 'awaiting_approval':
        return 'Menunggu persetujuan';
      case 'posted':
      case 'completed':
        return 'Selesai';
      case 'cancelled':
        return 'Dibatalkan';
      default:
        return status;
    }
  }

  String get statusColor {
    switch (status) {
      case 'draft':
        return '#95A5A6';
      case 'counting':
      case 'in_progress':
      case 'review':
        return '#3498DB';
      case 'recount':
        return '#F39C12';
      case 'awaiting_approval':
        return '#8E44AD';
      case 'posted':
      case 'completed':
        return '#27AE60';
      case 'cancelled':
        return '#E74C3C';
      default:
        return '#95A5A6';
    }
  }

  bool get canStart => status == 'draft';

  /// Sesi menerima input hitungan fisik.
  bool get canCount =>
      status == 'counting' || status == 'in_progress' || status == 'recount';

  /// Sesi sudah dihitung dan siap diajukan untuk persetujuan.
  bool get canSubmit =>
      status == 'counting' || status == 'in_progress' || status == 'review';

  bool get canApprove => status == 'awaiting_approval';

  bool get canPost =>
      status == 'awaiting_approval' ||
      ((status == 'review' || status == 'counting' || status == 'in_progress')
          ? false
          : false);

  bool get canCancel =>
      status != 'posted' && status != 'completed' && status != 'cancelled';

  bool get isFinal => status == 'posted' || status == 'completed';

  bool get isCancelled => status == 'cancelled';

  /// Kompatibilitas nama lama di layar Phase 1.
  bool get isEditable => canCount;

  bool get hasVariance => varianceSurplus > 0 || varianceDeficit > 0;

  StockOpnameSession copyWith({
    String? status,
    String? notes,
    bool? requiresRecount,
  }) {
    return StockOpnameSession(
      id: id,
      storeId: storeId,
      sessionDate: sessionDate,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      referenceNumber: referenceNumber,
      scopeCategory: scopeCategory,
      createdBy: createdBy,
      startedAt: startedAt,
      completedAt: completedAt,
      cancelledAt: cancelledAt,
      approvedAt: approvedAt,
      postedAt: postedAt,
      rejectionReason: rejectionReason,
      cancelReason: cancelReason,
      requiresRecount: requiresRecount ?? this.requiresRecount,
      recountReason: recountReason,
      varianceSurplus: varianceSurplus,
      varianceDeficit: varianceDeficit,
      varianceValue: varianceValue,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}
