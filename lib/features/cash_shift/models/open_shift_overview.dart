class OpenShiftOverview {
  OpenShiftOverview.fromJson(Map<String, dynamic> row)
    : storeId = row['store_id'] as String,
      storeName = row['store_name'] as String,
      registerName = row['register_name'] as String,
      shiftId = row['shift_id'] as String,
      openerName = row['opener_name'] as String?,
      openedAt = DateTime.parse(row['opened_at'] as String),
      isStale = row['is_stale'] as bool;

  final String storeId;
  final String storeName;
  final String registerName;
  final String shiftId;
  final String? openerName;
  final DateTime openedAt;
  final bool isStale;
}
