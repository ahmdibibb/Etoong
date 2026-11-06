import '../models/cart_item.dart';

enum SavedOrderSyncStatus {
  queued,
  syncing,
  acknowledged,
  retry,
  conflict,
  blocked;

  static SavedOrderSyncStatus parse(String value) {
    if (value == 'pending') return SavedOrderSyncStatus.queued;
    if (value == 'failed') return SavedOrderSyncStatus.retry;
    return SavedOrderSyncStatus.values.firstWhere(
      (status) => status.name == value,
      orElse: () => SavedOrderSyncStatus.queued,
    );
  }
}

class SavedOrder {
  final String id;
  final String? serverId;
  final String tableName;
  final List<CartItem> items;
  final int totalAmount;
  final String status;
  final int version;
  final SavedOrderSyncStatus syncStatus;
  final String? deviceId;
  final String? completedTransactionId;
  final DateTime createdAt;
  final DateTime updatedAt;

  SavedOrder({
    required this.id,
    this.serverId,
    required this.tableName,
    required this.items,
    int? totalAmount,
    this.status = 'held',
    this.version = 1,
    this.syncStatus = SavedOrderSyncStatus.queued,
    this.deviceId,
    this.completedTransactionId,
    required this.createdAt,
    DateTime? updatedAt,
  }) : totalAmount =
           totalAmount ?? items.fold(0, (sum, item) => sum + item.subtotal),
       updatedAt = updatedAt ?? createdAt;

  int get total => totalAmount;
  int get itemCount => items.fold(0, (sum, item) => sum + item.quantity);
  bool get isConverted => status == 'converted';
  bool get isHeld => status == 'held' || status == 'resumed';
  bool get isPending => syncStatus != SavedOrderSyncStatus.acknowledged;

  SavedOrder copyWith({
    String? id,
    String? serverId,
    String? tableName,
    List<CartItem>? items,
    int? totalAmount,
    String? status,
    int? version,
    SavedOrderSyncStatus? syncStatus,
    String? deviceId,
    String? completedTransactionId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SavedOrder(
      id: id ?? this.id,
      serverId: serverId ?? this.serverId,
      tableName: tableName ?? this.tableName,
      items: items ?? this.items,
      totalAmount: totalAmount ?? this.totalAmount,
      status: status ?? this.status,
      version: version ?? this.version,
      syncStatus: syncStatus ?? this.syncStatus,
      deviceId: deviceId ?? this.deviceId,
      completedTransactionId:
          completedTransactionId ?? this.completedTransactionId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'serverId': serverId,
    'tableName': tableName,
    'items': items.map((item) => item.toJson()).toList(),
    'totalAmount': totalAmount,
    'status': status,
    'version': version,
    'syncStatus': syncStatus.name,
    'deviceId': deviceId,
    'completedTransactionId': completedTransactionId,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory SavedOrder.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? [];
    return SavedOrder(
      id: json['id'].toString(),
      serverId: json['serverId'] as String? ?? json['server_id'] as String?,
      tableName:
          json['tableName'] as String? ??
          json['table_name'] as String? ??
          'Pesanan',
      items: rawItems
          .map((item) => CartItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      totalAmount: (json['totalAmount'] ?? json['total_amount'] as num?)
          ?.toInt(),
      status: json['status'] as String? ?? 'held',
      version: (json['version'] as num?)?.toInt() ?? 1,
      syncStatus: SavedOrderSyncStatus.parse(
        json['syncStatus'] as String? ??
            json['sync_status'] as String? ??
            'queued',
      ),
      deviceId: json['deviceId'] as String? ?? json['device_id'] as String?,
      completedTransactionId:
          json['completedTransactionId'] as String? ??
          json['completed_transaction_id'] as String?,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : (json['created_at'] != null
                ? DateTime.parse(json['created_at'] as String)
                : DateTime.now()),
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'] as String)
          : (json['updated_at'] != null
                ? DateTime.parse(json['updated_at'] as String)
                : DateTime.now()),
    );
  }

  factory SavedOrder.fromDbJson(Map<String, dynamic> json) {
    final id = json['id'].toString();
    return SavedOrder.fromJson({
      ...json,
      'id': id,
      'server_id': id,
      'sync_status': 'acknowledged',
    });
  }
}
