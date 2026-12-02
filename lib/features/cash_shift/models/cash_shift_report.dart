class CashShiftReport {
  CashShiftReport.fromJson(Map<String, dynamic> row)
    : id = row['shift_id'] as String,
      storeId = row['store_id'] as String,
      storeName = row['store_name'] as String,
      registerId = row['register_id'] as String,
      registerCode = row['register_code'] as String,
      openedByName = row['opened_by_name'] as String?,
      openedAt = DateTime.parse(row['opened_at'] as String),
      closedByName = row['closed_by_name'] as String?,
      closedAt = DateTime.tryParse(row['closed_at'] as String? ?? ''),
      isOpen = row['status'] == 'open',
      isStale = row['is_stale'] == true,
      openingCash = (row['opening_cash'] as num).toInt(),
      closingCash = (row['closing_cash'] as num?)?.toInt(),
      expectedCash = (row['expected_cash'] as num?)?.toInt(),
      cashDifference = (row['cash_difference'] as num?)?.toInt();

  final String id;
  final String storeId;
  final String storeName;
  final String registerId;
  final String registerCode;
  final String? openedByName;
  final DateTime openedAt;
  final String? closedByName;
  final DateTime? closedAt;
  final bool isOpen;
  final bool isStale;
  final int openingCash;
  final int? closingCash;
  final int? expectedCash;
  final int? cashDifference;
}
