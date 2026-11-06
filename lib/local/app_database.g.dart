// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $LocalSavedOrdersTable extends LocalSavedOrders
    with TableInfo<$LocalSavedOrdersTable, LocalSavedOrder> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalSavedOrdersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _localIdMeta = const VerificationMeta(
    'localId',
  );
  @override
  late final GeneratedColumn<String> localId = GeneratedColumn<String>(
    'local_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _serverIdMeta = const VerificationMeta(
    'serverId',
  );
  @override
  late final GeneratedColumn<String> serverId = GeneratedColumn<String>(
    'server_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _storeIdMeta = const VerificationMeta(
    'storeId',
  );
  @override
  late final GeneratedColumn<String> storeId = GeneratedColumn<String>(
    'store_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _displayNameMeta = const VerificationMeta(
    'displayName',
  );
  @override
  late final GeneratedColumn<String> displayName = GeneratedColumn<String>(
    'table_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _itemsJsonMeta = const VerificationMeta(
    'itemsJson',
  );
  @override
  late final GeneratedColumn<String> itemsJson = GeneratedColumn<String>(
    'items_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _totalAmountMeta = const VerificationMeta(
    'totalAmount',
  );
  @override
  late final GeneratedColumn<int> totalAmount = GeneratedColumn<int>(
    'total_amount',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints:
        'NOT NULL CHECK (status IN (\'held\', \'resumed\', \'deleted\', \'converted\'))',
  );
  static const VerificationMeta _serverVersionMeta = const VerificationMeta(
    'serverVersion',
  );
  @override
  late final GeneratedColumn<int> serverVersion = GeneratedColumn<int>(
    'server_version',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncStatusMeta = const VerificationMeta(
    'syncStatus',
  );
  @override
  late final GeneratedColumn<String> syncStatus = GeneratedColumn<String>(
    'sync_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints:
        'NOT NULL CHECK (sync_status IN (\'queued\', \'syncing\', \'acknowledged\', \'retry\', \'conflict\', \'blocked\'))',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    localId,
    serverId,
    userId,
    storeId,
    displayName,
    itemsJson,
    totalAmount,
    status,
    serverVersion,
    syncStatus,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_saved_orders';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalSavedOrder> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('local_id')) {
      context.handle(
        _localIdMeta,
        localId.isAcceptableOrUnknown(data['local_id']!, _localIdMeta),
      );
    } else if (isInserting) {
      context.missing(_localIdMeta);
    }
    if (data.containsKey('server_id')) {
      context.handle(
        _serverIdMeta,
        serverId.isAcceptableOrUnknown(data['server_id']!, _serverIdMeta),
      );
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('store_id')) {
      context.handle(
        _storeIdMeta,
        storeId.isAcceptableOrUnknown(data['store_id']!, _storeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_storeIdMeta);
    }
    if (data.containsKey('table_name')) {
      context.handle(
        _displayNameMeta,
        displayName.isAcceptableOrUnknown(
          data['table_name']!,
          _displayNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_displayNameMeta);
    }
    if (data.containsKey('items_json')) {
      context.handle(
        _itemsJsonMeta,
        itemsJson.isAcceptableOrUnknown(data['items_json']!, _itemsJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_itemsJsonMeta);
    }
    if (data.containsKey('total_amount')) {
      context.handle(
        _totalAmountMeta,
        totalAmount.isAcceptableOrUnknown(
          data['total_amount']!,
          _totalAmountMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_totalAmountMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('server_version')) {
      context.handle(
        _serverVersionMeta,
        serverVersion.isAcceptableOrUnknown(
          data['server_version']!,
          _serverVersionMeta,
        ),
      );
    }
    if (data.containsKey('sync_status')) {
      context.handle(
        _syncStatusMeta,
        syncStatus.isAcceptableOrUnknown(data['sync_status']!, _syncStatusMeta),
      );
    } else if (isInserting) {
      context.missing(_syncStatusMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {localId};
  @override
  LocalSavedOrder map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalSavedOrder(
      localId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_id'],
      )!,
      serverId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}server_id'],
      ),
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      storeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}store_id'],
      )!,
      displayName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}table_name'],
      )!,
      itemsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}items_json'],
      )!,
      totalAmount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_amount'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      serverVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_version'],
      ),
      syncStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_status'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $LocalSavedOrdersTable createAlias(String alias) {
    return $LocalSavedOrdersTable(attachedDatabase, alias);
  }
}

class LocalSavedOrder extends DataClass implements Insertable<LocalSavedOrder> {
  final String localId;
  final String? serverId;
  final String userId;
  final String storeId;
  final String displayName;
  final String itemsJson;
  final int totalAmount;
  final String status;
  final int? serverVersion;
  final String syncStatus;
  final DateTime createdAt;
  final DateTime updatedAt;
  const LocalSavedOrder({
    required this.localId,
    this.serverId,
    required this.userId,
    required this.storeId,
    required this.displayName,
    required this.itemsJson,
    required this.totalAmount,
    required this.status,
    this.serverVersion,
    required this.syncStatus,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['local_id'] = Variable<String>(localId);
    if (!nullToAbsent || serverId != null) {
      map['server_id'] = Variable<String>(serverId);
    }
    map['user_id'] = Variable<String>(userId);
    map['store_id'] = Variable<String>(storeId);
    map['table_name'] = Variable<String>(displayName);
    map['items_json'] = Variable<String>(itemsJson);
    map['total_amount'] = Variable<int>(totalAmount);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || serverVersion != null) {
      map['server_version'] = Variable<int>(serverVersion);
    }
    map['sync_status'] = Variable<String>(syncStatus);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  LocalSavedOrdersCompanion toCompanion(bool nullToAbsent) {
    return LocalSavedOrdersCompanion(
      localId: Value(localId),
      serverId: serverId == null && nullToAbsent
          ? const Value.absent()
          : Value(serverId),
      userId: Value(userId),
      storeId: Value(storeId),
      displayName: Value(displayName),
      itemsJson: Value(itemsJson),
      totalAmount: Value(totalAmount),
      status: Value(status),
      serverVersion: serverVersion == null && nullToAbsent
          ? const Value.absent()
          : Value(serverVersion),
      syncStatus: Value(syncStatus),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory LocalSavedOrder.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalSavedOrder(
      localId: serializer.fromJson<String>(json['localId']),
      serverId: serializer.fromJson<String?>(json['serverId']),
      userId: serializer.fromJson<String>(json['userId']),
      storeId: serializer.fromJson<String>(json['storeId']),
      displayName: serializer.fromJson<String>(json['displayName']),
      itemsJson: serializer.fromJson<String>(json['itemsJson']),
      totalAmount: serializer.fromJson<int>(json['totalAmount']),
      status: serializer.fromJson<String>(json['status']),
      serverVersion: serializer.fromJson<int?>(json['serverVersion']),
      syncStatus: serializer.fromJson<String>(json['syncStatus']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'localId': serializer.toJson<String>(localId),
      'serverId': serializer.toJson<String?>(serverId),
      'userId': serializer.toJson<String>(userId),
      'storeId': serializer.toJson<String>(storeId),
      'displayName': serializer.toJson<String>(displayName),
      'itemsJson': serializer.toJson<String>(itemsJson),
      'totalAmount': serializer.toJson<int>(totalAmount),
      'status': serializer.toJson<String>(status),
      'serverVersion': serializer.toJson<int?>(serverVersion),
      'syncStatus': serializer.toJson<String>(syncStatus),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  LocalSavedOrder copyWith({
    String? localId,
    Value<String?> serverId = const Value.absent(),
    String? userId,
    String? storeId,
    String? displayName,
    String? itemsJson,
    int? totalAmount,
    String? status,
    Value<int?> serverVersion = const Value.absent(),
    String? syncStatus,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => LocalSavedOrder(
    localId: localId ?? this.localId,
    serverId: serverId.present ? serverId.value : this.serverId,
    userId: userId ?? this.userId,
    storeId: storeId ?? this.storeId,
    displayName: displayName ?? this.displayName,
    itemsJson: itemsJson ?? this.itemsJson,
    totalAmount: totalAmount ?? this.totalAmount,
    status: status ?? this.status,
    serverVersion: serverVersion.present
        ? serverVersion.value
        : this.serverVersion,
    syncStatus: syncStatus ?? this.syncStatus,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  LocalSavedOrder copyWithCompanion(LocalSavedOrdersCompanion data) {
    return LocalSavedOrder(
      localId: data.localId.present ? data.localId.value : this.localId,
      serverId: data.serverId.present ? data.serverId.value : this.serverId,
      userId: data.userId.present ? data.userId.value : this.userId,
      storeId: data.storeId.present ? data.storeId.value : this.storeId,
      displayName: data.displayName.present
          ? data.displayName.value
          : this.displayName,
      itemsJson: data.itemsJson.present ? data.itemsJson.value : this.itemsJson,
      totalAmount: data.totalAmount.present
          ? data.totalAmount.value
          : this.totalAmount,
      status: data.status.present ? data.status.value : this.status,
      serverVersion: data.serverVersion.present
          ? data.serverVersion.value
          : this.serverVersion,
      syncStatus: data.syncStatus.present
          ? data.syncStatus.value
          : this.syncStatus,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalSavedOrder(')
          ..write('localId: $localId, ')
          ..write('serverId: $serverId, ')
          ..write('userId: $userId, ')
          ..write('storeId: $storeId, ')
          ..write('displayName: $displayName, ')
          ..write('itemsJson: $itemsJson, ')
          ..write('totalAmount: $totalAmount, ')
          ..write('status: $status, ')
          ..write('serverVersion: $serverVersion, ')
          ..write('syncStatus: $syncStatus, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    localId,
    serverId,
    userId,
    storeId,
    displayName,
    itemsJson,
    totalAmount,
    status,
    serverVersion,
    syncStatus,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalSavedOrder &&
          other.localId == this.localId &&
          other.serverId == this.serverId &&
          other.userId == this.userId &&
          other.storeId == this.storeId &&
          other.displayName == this.displayName &&
          other.itemsJson == this.itemsJson &&
          other.totalAmount == this.totalAmount &&
          other.status == this.status &&
          other.serverVersion == this.serverVersion &&
          other.syncStatus == this.syncStatus &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class LocalSavedOrdersCompanion extends UpdateCompanion<LocalSavedOrder> {
  final Value<String> localId;
  final Value<String?> serverId;
  final Value<String> userId;
  final Value<String> storeId;
  final Value<String> displayName;
  final Value<String> itemsJson;
  final Value<int> totalAmount;
  final Value<String> status;
  final Value<int?> serverVersion;
  final Value<String> syncStatus;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  final Value<int> rowid;
  const LocalSavedOrdersCompanion({
    this.localId = const Value.absent(),
    this.serverId = const Value.absent(),
    this.userId = const Value.absent(),
    this.storeId = const Value.absent(),
    this.displayName = const Value.absent(),
    this.itemsJson = const Value.absent(),
    this.totalAmount = const Value.absent(),
    this.status = const Value.absent(),
    this.serverVersion = const Value.absent(),
    this.syncStatus = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalSavedOrdersCompanion.insert({
    required String localId,
    this.serverId = const Value.absent(),
    required String userId,
    required String storeId,
    required String displayName,
    required String itemsJson,
    required int totalAmount,
    required String status,
    this.serverVersion = const Value.absent(),
    required String syncStatus,
    required DateTime createdAt,
    required DateTime updatedAt,
    this.rowid = const Value.absent(),
  }) : localId = Value(localId),
       userId = Value(userId),
       storeId = Value(storeId),
       displayName = Value(displayName),
       itemsJson = Value(itemsJson),
       totalAmount = Value(totalAmount),
       status = Value(status),
       syncStatus = Value(syncStatus),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<LocalSavedOrder> custom({
    Expression<String>? localId,
    Expression<String>? serverId,
    Expression<String>? userId,
    Expression<String>? storeId,
    Expression<String>? displayName,
    Expression<String>? itemsJson,
    Expression<int>? totalAmount,
    Expression<String>? status,
    Expression<int>? serverVersion,
    Expression<String>? syncStatus,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (localId != null) 'local_id': localId,
      if (serverId != null) 'server_id': serverId,
      if (userId != null) 'user_id': userId,
      if (storeId != null) 'store_id': storeId,
      if (displayName != null) 'table_name': displayName,
      if (itemsJson != null) 'items_json': itemsJson,
      if (totalAmount != null) 'total_amount': totalAmount,
      if (status != null) 'status': status,
      if (serverVersion != null) 'server_version': serverVersion,
      if (syncStatus != null) 'sync_status': syncStatus,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalSavedOrdersCompanion copyWith({
    Value<String>? localId,
    Value<String?>? serverId,
    Value<String>? userId,
    Value<String>? storeId,
    Value<String>? displayName,
    Value<String>? itemsJson,
    Value<int>? totalAmount,
    Value<String>? status,
    Value<int?>? serverVersion,
    Value<String>? syncStatus,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
    Value<int>? rowid,
  }) {
    return LocalSavedOrdersCompanion(
      localId: localId ?? this.localId,
      serverId: serverId ?? this.serverId,
      userId: userId ?? this.userId,
      storeId: storeId ?? this.storeId,
      displayName: displayName ?? this.displayName,
      itemsJson: itemsJson ?? this.itemsJson,
      totalAmount: totalAmount ?? this.totalAmount,
      status: status ?? this.status,
      serverVersion: serverVersion ?? this.serverVersion,
      syncStatus: syncStatus ?? this.syncStatus,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (localId.present) {
      map['local_id'] = Variable<String>(localId.value);
    }
    if (serverId.present) {
      map['server_id'] = Variable<String>(serverId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (storeId.present) {
      map['store_id'] = Variable<String>(storeId.value);
    }
    if (displayName.present) {
      map['table_name'] = Variable<String>(displayName.value);
    }
    if (itemsJson.present) {
      map['items_json'] = Variable<String>(itemsJson.value);
    }
    if (totalAmount.present) {
      map['total_amount'] = Variable<int>(totalAmount.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (serverVersion.present) {
      map['server_version'] = Variable<int>(serverVersion.value);
    }
    if (syncStatus.present) {
      map['sync_status'] = Variable<String>(syncStatus.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalSavedOrdersCompanion(')
          ..write('localId: $localId, ')
          ..write('serverId: $serverId, ')
          ..write('userId: $userId, ')
          ..write('storeId: $storeId, ')
          ..write('displayName: $displayName, ')
          ..write('itemsJson: $itemsJson, ')
          ..write('totalAmount: $totalAmount, ')
          ..write('status: $status, ')
          ..write('serverVersion: $serverVersion, ')
          ..write('syncStatus: $syncStatus, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncOutboxTable extends SyncOutbox
    with TableInfo<$SyncOutboxTable, SyncOutboxData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncOutboxTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _operationIdMeta = const VerificationMeta(
    'operationId',
  );
  @override
  late final GeneratedColumn<String> operationId = GeneratedColumn<String>(
    'operation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _storeIdMeta = const VerificationMeta(
    'storeId',
  );
  @override
  late final GeneratedColumn<String> storeId = GeneratedColumn<String>(
    'store_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _aggregateTypeMeta = const VerificationMeta(
    'aggregateType',
  );
  @override
  late final GeneratedColumn<String> aggregateType = GeneratedColumn<String>(
    'aggregate_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _aggregateIdMeta = const VerificationMeta(
    'aggregateId',
  );
  @override
  late final GeneratedColumn<String> aggregateId = GeneratedColumn<String>(
    'aggregate_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _operationTypeMeta = const VerificationMeta(
    'operationType',
  );
  @override
  late final GeneratedColumn<String> operationType = GeneratedColumn<String>(
    'operation_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints:
        'NOT NULL CHECK (operation_type IN (\'saved_order.upsert\', \'saved_order.delete\'))',
  );
  static const VerificationMeta _payloadJsonMeta = const VerificationMeta(
    'payloadJson',
  );
  @override
  late final GeneratedColumn<String> payloadJson = GeneratedColumn<String>(
    'payload_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadHashMeta = const VerificationMeta(
    'payloadHash',
  );
  @override
  late final GeneratedColumn<String> payloadHash = GeneratedColumn<String>(
    'payload_hash',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _syncStatusMeta = const VerificationMeta(
    'syncStatus',
  );
  @override
  late final GeneratedColumn<String> syncStatus = GeneratedColumn<String>(
    'sync_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints:
        'NOT NULL CHECK (sync_status IN (\'queued\', \'syncing\', \'acknowledged\', \'conflict\', \'blocked\', \'cancelled\'))',
  );
  static const VerificationMeta _retryCountMeta = const VerificationMeta(
    'retryCount',
  );
  @override
  late final GeneratedColumn<int> retryCount = GeneratedColumn<int>(
    'retry_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastErrorMeta = const VerificationMeta(
    'lastError',
  );
  @override
  late final GeneratedColumn<String> lastError = GeneratedColumn<String>(
    'last_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _localCreatedAtMeta = const VerificationMeta(
    'localCreatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> localCreatedAt =
      GeneratedColumn<DateTime>(
        'local_created_at',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _occurredAtMeta = const VerificationMeta(
    'occurredAt',
  );
  @override
  late final GeneratedColumn<DateTime> occurredAt = GeneratedColumn<DateTime>(
    'occurred_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _clientSchemaVersionMeta =
      const VerificationMeta('clientSchemaVersion');
  @override
  late final GeneratedColumn<int> clientSchemaVersion = GeneratedColumn<int>(
    'client_schema_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _deviceIdMeta = const VerificationMeta(
    'deviceId',
  );
  @override
  late final GeneratedColumn<String> deviceId = GeneratedColumn<String>(
    'device_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dependencyIdsJsonMeta = const VerificationMeta(
    'dependencyIdsJson',
  );
  @override
  late final GeneratedColumn<String> dependencyIdsJson =
      GeneratedColumn<String>(
        'dependency_ids_json',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('[]'),
      );
  static const VerificationMeta _leaseOwnerMeta = const VerificationMeta(
    'leaseOwner',
  );
  @override
  late final GeneratedColumn<String> leaseOwner = GeneratedColumn<String>(
    'lease_owner',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _leaseExpiresAtMeta = const VerificationMeta(
    'leaseExpiresAt',
  );
  @override
  late final GeneratedColumn<DateTime> leaseExpiresAt =
      GeneratedColumn<DateTime>(
        'lease_expires_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _nextAttemptAtMeta = const VerificationMeta(
    'nextAttemptAt',
  );
  @override
  late final GeneratedColumn<DateTime> nextAttemptAt =
      GeneratedColumn<DateTime>(
        'next_attempt_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _failureClassMeta = const VerificationMeta(
    'failureClass',
  );
  @override
  late final GeneratedColumn<String> failureClass = GeneratedColumn<String>(
    'failure_class',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _firstAttemptAtMeta = const VerificationMeta(
    'firstAttemptAt',
  );
  @override
  late final GeneratedColumn<DateTime> firstAttemptAt =
      GeneratedColumn<DateTime>(
        'first_attempt_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _lastAttemptAtMeta = const VerificationMeta(
    'lastAttemptAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastAttemptAt =
      GeneratedColumn<DateTime>(
        'last_attempt_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _serverAckAtMeta = const VerificationMeta(
    'serverAckAt',
  );
  @override
  late final GeneratedColumn<DateTime> serverAckAt = GeneratedColumn<DateTime>(
    'server_ack_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _serverReferenceIdMeta = const VerificationMeta(
    'serverReferenceId',
  );
  @override
  late final GeneratedColumn<String> serverReferenceId =
      GeneratedColumn<String>(
        'server_reference_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  @override
  List<GeneratedColumn> get $columns => [
    operationId,
    userId,
    storeId,
    aggregateType,
    aggregateId,
    operationType,
    payloadJson,
    payloadHash,
    syncStatus,
    retryCount,
    lastError,
    localCreatedAt,
    occurredAt,
    clientSchemaVersion,
    deviceId,
    dependencyIdsJson,
    leaseOwner,
    leaseExpiresAt,
    nextAttemptAt,
    failureClass,
    firstAttemptAt,
    lastAttemptAt,
    serverAckAt,
    serverReferenceId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_outbox';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncOutboxData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('operation_id')) {
      context.handle(
        _operationIdMeta,
        operationId.isAcceptableOrUnknown(
          data['operation_id']!,
          _operationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_operationIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('store_id')) {
      context.handle(
        _storeIdMeta,
        storeId.isAcceptableOrUnknown(data['store_id']!, _storeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_storeIdMeta);
    }
    if (data.containsKey('aggregate_type')) {
      context.handle(
        _aggregateTypeMeta,
        aggregateType.isAcceptableOrUnknown(
          data['aggregate_type']!,
          _aggregateTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_aggregateTypeMeta);
    }
    if (data.containsKey('aggregate_id')) {
      context.handle(
        _aggregateIdMeta,
        aggregateId.isAcceptableOrUnknown(
          data['aggregate_id']!,
          _aggregateIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_aggregateIdMeta);
    }
    if (data.containsKey('operation_type')) {
      context.handle(
        _operationTypeMeta,
        operationType.isAcceptableOrUnknown(
          data['operation_type']!,
          _operationTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_operationTypeMeta);
    }
    if (data.containsKey('payload_json')) {
      context.handle(
        _payloadJsonMeta,
        payloadJson.isAcceptableOrUnknown(
          data['payload_json']!,
          _payloadJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_payloadJsonMeta);
    }
    if (data.containsKey('payload_hash')) {
      context.handle(
        _payloadHashMeta,
        payloadHash.isAcceptableOrUnknown(
          data['payload_hash']!,
          _payloadHashMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_payloadHashMeta);
    }
    if (data.containsKey('sync_status')) {
      context.handle(
        _syncStatusMeta,
        syncStatus.isAcceptableOrUnknown(data['sync_status']!, _syncStatusMeta),
      );
    } else if (isInserting) {
      context.missing(_syncStatusMeta);
    }
    if (data.containsKey('retry_count')) {
      context.handle(
        _retryCountMeta,
        retryCount.isAcceptableOrUnknown(data['retry_count']!, _retryCountMeta),
      );
    }
    if (data.containsKey('last_error')) {
      context.handle(
        _lastErrorMeta,
        lastError.isAcceptableOrUnknown(data['last_error']!, _lastErrorMeta),
      );
    }
    if (data.containsKey('local_created_at')) {
      context.handle(
        _localCreatedAtMeta,
        localCreatedAt.isAcceptableOrUnknown(
          data['local_created_at']!,
          _localCreatedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_localCreatedAtMeta);
    }
    if (data.containsKey('occurred_at')) {
      context.handle(
        _occurredAtMeta,
        occurredAt.isAcceptableOrUnknown(data['occurred_at']!, _occurredAtMeta),
      );
    } else if (isInserting) {
      context.missing(_occurredAtMeta);
    }
    if (data.containsKey('client_schema_version')) {
      context.handle(
        _clientSchemaVersionMeta,
        clientSchemaVersion.isAcceptableOrUnknown(
          data['client_schema_version']!,
          _clientSchemaVersionMeta,
        ),
      );
    }
    if (data.containsKey('device_id')) {
      context.handle(
        _deviceIdMeta,
        deviceId.isAcceptableOrUnknown(data['device_id']!, _deviceIdMeta),
      );
    }
    if (data.containsKey('dependency_ids_json')) {
      context.handle(
        _dependencyIdsJsonMeta,
        dependencyIdsJson.isAcceptableOrUnknown(
          data['dependency_ids_json']!,
          _dependencyIdsJsonMeta,
        ),
      );
    }
    if (data.containsKey('lease_owner')) {
      context.handle(
        _leaseOwnerMeta,
        leaseOwner.isAcceptableOrUnknown(data['lease_owner']!, _leaseOwnerMeta),
      );
    }
    if (data.containsKey('lease_expires_at')) {
      context.handle(
        _leaseExpiresAtMeta,
        leaseExpiresAt.isAcceptableOrUnknown(
          data['lease_expires_at']!,
          _leaseExpiresAtMeta,
        ),
      );
    }
    if (data.containsKey('next_attempt_at')) {
      context.handle(
        _nextAttemptAtMeta,
        nextAttemptAt.isAcceptableOrUnknown(
          data['next_attempt_at']!,
          _nextAttemptAtMeta,
        ),
      );
    }
    if (data.containsKey('failure_class')) {
      context.handle(
        _failureClassMeta,
        failureClass.isAcceptableOrUnknown(
          data['failure_class']!,
          _failureClassMeta,
        ),
      );
    }
    if (data.containsKey('first_attempt_at')) {
      context.handle(
        _firstAttemptAtMeta,
        firstAttemptAt.isAcceptableOrUnknown(
          data['first_attempt_at']!,
          _firstAttemptAtMeta,
        ),
      );
    }
    if (data.containsKey('last_attempt_at')) {
      context.handle(
        _lastAttemptAtMeta,
        lastAttemptAt.isAcceptableOrUnknown(
          data['last_attempt_at']!,
          _lastAttemptAtMeta,
        ),
      );
    }
    if (data.containsKey('server_ack_at')) {
      context.handle(
        _serverAckAtMeta,
        serverAckAt.isAcceptableOrUnknown(
          data['server_ack_at']!,
          _serverAckAtMeta,
        ),
      );
    }
    if (data.containsKey('server_reference_id')) {
      context.handle(
        _serverReferenceIdMeta,
        serverReferenceId.isAcceptableOrUnknown(
          data['server_reference_id']!,
          _serverReferenceIdMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {operationId};
  @override
  SyncOutboxData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncOutboxData(
      operationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}operation_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      storeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}store_id'],
      )!,
      aggregateType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}aggregate_type'],
      )!,
      aggregateId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}aggregate_id'],
      )!,
      operationType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}operation_type'],
      )!,
      payloadJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_json'],
      )!,
      payloadHash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_hash'],
      )!,
      syncStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_status'],
      )!,
      retryCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}retry_count'],
      )!,
      lastError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error'],
      ),
      localCreatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}local_created_at'],
      )!,
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}occurred_at'],
      )!,
      clientSchemaVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}client_schema_version'],
      )!,
      deviceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}device_id'],
      ),
      dependencyIdsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}dependency_ids_json'],
      )!,
      leaseOwner: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lease_owner'],
      ),
      leaseExpiresAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}lease_expires_at'],
      ),
      nextAttemptAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}next_attempt_at'],
      ),
      failureClass: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}failure_class'],
      ),
      firstAttemptAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}first_attempt_at'],
      ),
      lastAttemptAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_attempt_at'],
      ),
      serverAckAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}server_ack_at'],
      ),
      serverReferenceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}server_reference_id'],
      ),
    );
  }

  @override
  $SyncOutboxTable createAlias(String alias) {
    return $SyncOutboxTable(attachedDatabase, alias);
  }
}

class SyncOutboxData extends DataClass implements Insertable<SyncOutboxData> {
  final String operationId;
  final String userId;
  final String storeId;
  final String aggregateType;
  final String aggregateId;
  final String operationType;
  final String payloadJson;
  final String payloadHash;
  final String syncStatus;
  final int retryCount;
  final String? lastError;
  final DateTime localCreatedAt;
  final DateTime occurredAt;
  final int clientSchemaVersion;
  final String? deviceId;
  final String dependencyIdsJson;
  final String? leaseOwner;
  final DateTime? leaseExpiresAt;
  final DateTime? nextAttemptAt;
  final String? failureClass;
  final DateTime? firstAttemptAt;
  final DateTime? lastAttemptAt;
  final DateTime? serverAckAt;
  final String? serverReferenceId;
  const SyncOutboxData({
    required this.operationId,
    required this.userId,
    required this.storeId,
    required this.aggregateType,
    required this.aggregateId,
    required this.operationType,
    required this.payloadJson,
    required this.payloadHash,
    required this.syncStatus,
    required this.retryCount,
    this.lastError,
    required this.localCreatedAt,
    required this.occurredAt,
    required this.clientSchemaVersion,
    this.deviceId,
    required this.dependencyIdsJson,
    this.leaseOwner,
    this.leaseExpiresAt,
    this.nextAttemptAt,
    this.failureClass,
    this.firstAttemptAt,
    this.lastAttemptAt,
    this.serverAckAt,
    this.serverReferenceId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['operation_id'] = Variable<String>(operationId);
    map['user_id'] = Variable<String>(userId);
    map['store_id'] = Variable<String>(storeId);
    map['aggregate_type'] = Variable<String>(aggregateType);
    map['aggregate_id'] = Variable<String>(aggregateId);
    map['operation_type'] = Variable<String>(operationType);
    map['payload_json'] = Variable<String>(payloadJson);
    map['payload_hash'] = Variable<String>(payloadHash);
    map['sync_status'] = Variable<String>(syncStatus);
    map['retry_count'] = Variable<int>(retryCount);
    if (!nullToAbsent || lastError != null) {
      map['last_error'] = Variable<String>(lastError);
    }
    map['local_created_at'] = Variable<DateTime>(localCreatedAt);
    map['occurred_at'] = Variable<DateTime>(occurredAt);
    map['client_schema_version'] = Variable<int>(clientSchemaVersion);
    if (!nullToAbsent || deviceId != null) {
      map['device_id'] = Variable<String>(deviceId);
    }
    map['dependency_ids_json'] = Variable<String>(dependencyIdsJson);
    if (!nullToAbsent || leaseOwner != null) {
      map['lease_owner'] = Variable<String>(leaseOwner);
    }
    if (!nullToAbsent || leaseExpiresAt != null) {
      map['lease_expires_at'] = Variable<DateTime>(leaseExpiresAt);
    }
    if (!nullToAbsent || nextAttemptAt != null) {
      map['next_attempt_at'] = Variable<DateTime>(nextAttemptAt);
    }
    if (!nullToAbsent || failureClass != null) {
      map['failure_class'] = Variable<String>(failureClass);
    }
    if (!nullToAbsent || firstAttemptAt != null) {
      map['first_attempt_at'] = Variable<DateTime>(firstAttemptAt);
    }
    if (!nullToAbsent || lastAttemptAt != null) {
      map['last_attempt_at'] = Variable<DateTime>(lastAttemptAt);
    }
    if (!nullToAbsent || serverAckAt != null) {
      map['server_ack_at'] = Variable<DateTime>(serverAckAt);
    }
    if (!nullToAbsent || serverReferenceId != null) {
      map['server_reference_id'] = Variable<String>(serverReferenceId);
    }
    return map;
  }

  SyncOutboxCompanion toCompanion(bool nullToAbsent) {
    return SyncOutboxCompanion(
      operationId: Value(operationId),
      userId: Value(userId),
      storeId: Value(storeId),
      aggregateType: Value(aggregateType),
      aggregateId: Value(aggregateId),
      operationType: Value(operationType),
      payloadJson: Value(payloadJson),
      payloadHash: Value(payloadHash),
      syncStatus: Value(syncStatus),
      retryCount: Value(retryCount),
      lastError: lastError == null && nullToAbsent
          ? const Value.absent()
          : Value(lastError),
      localCreatedAt: Value(localCreatedAt),
      occurredAt: Value(occurredAt),
      clientSchemaVersion: Value(clientSchemaVersion),
      deviceId: deviceId == null && nullToAbsent
          ? const Value.absent()
          : Value(deviceId),
      dependencyIdsJson: Value(dependencyIdsJson),
      leaseOwner: leaseOwner == null && nullToAbsent
          ? const Value.absent()
          : Value(leaseOwner),
      leaseExpiresAt: leaseExpiresAt == null && nullToAbsent
          ? const Value.absent()
          : Value(leaseExpiresAt),
      nextAttemptAt: nextAttemptAt == null && nullToAbsent
          ? const Value.absent()
          : Value(nextAttemptAt),
      failureClass: failureClass == null && nullToAbsent
          ? const Value.absent()
          : Value(failureClass),
      firstAttemptAt: firstAttemptAt == null && nullToAbsent
          ? const Value.absent()
          : Value(firstAttemptAt),
      lastAttemptAt: lastAttemptAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastAttemptAt),
      serverAckAt: serverAckAt == null && nullToAbsent
          ? const Value.absent()
          : Value(serverAckAt),
      serverReferenceId: serverReferenceId == null && nullToAbsent
          ? const Value.absent()
          : Value(serverReferenceId),
    );
  }

  factory SyncOutboxData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncOutboxData(
      operationId: serializer.fromJson<String>(json['operationId']),
      userId: serializer.fromJson<String>(json['userId']),
      storeId: serializer.fromJson<String>(json['storeId']),
      aggregateType: serializer.fromJson<String>(json['aggregateType']),
      aggregateId: serializer.fromJson<String>(json['aggregateId']),
      operationType: serializer.fromJson<String>(json['operationType']),
      payloadJson: serializer.fromJson<String>(json['payloadJson']),
      payloadHash: serializer.fromJson<String>(json['payloadHash']),
      syncStatus: serializer.fromJson<String>(json['syncStatus']),
      retryCount: serializer.fromJson<int>(json['retryCount']),
      lastError: serializer.fromJson<String?>(json['lastError']),
      localCreatedAt: serializer.fromJson<DateTime>(json['localCreatedAt']),
      occurredAt: serializer.fromJson<DateTime>(json['occurredAt']),
      clientSchemaVersion: serializer.fromJson<int>(
        json['clientSchemaVersion'],
      ),
      deviceId: serializer.fromJson<String?>(json['deviceId']),
      dependencyIdsJson: serializer.fromJson<String>(json['dependencyIdsJson']),
      leaseOwner: serializer.fromJson<String?>(json['leaseOwner']),
      leaseExpiresAt: serializer.fromJson<DateTime?>(json['leaseExpiresAt']),
      nextAttemptAt: serializer.fromJson<DateTime?>(json['nextAttemptAt']),
      failureClass: serializer.fromJson<String?>(json['failureClass']),
      firstAttemptAt: serializer.fromJson<DateTime?>(json['firstAttemptAt']),
      lastAttemptAt: serializer.fromJson<DateTime?>(json['lastAttemptAt']),
      serverAckAt: serializer.fromJson<DateTime?>(json['serverAckAt']),
      serverReferenceId: serializer.fromJson<String?>(
        json['serverReferenceId'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'operationId': serializer.toJson<String>(operationId),
      'userId': serializer.toJson<String>(userId),
      'storeId': serializer.toJson<String>(storeId),
      'aggregateType': serializer.toJson<String>(aggregateType),
      'aggregateId': serializer.toJson<String>(aggregateId),
      'operationType': serializer.toJson<String>(operationType),
      'payloadJson': serializer.toJson<String>(payloadJson),
      'payloadHash': serializer.toJson<String>(payloadHash),
      'syncStatus': serializer.toJson<String>(syncStatus),
      'retryCount': serializer.toJson<int>(retryCount),
      'lastError': serializer.toJson<String?>(lastError),
      'localCreatedAt': serializer.toJson<DateTime>(localCreatedAt),
      'occurredAt': serializer.toJson<DateTime>(occurredAt),
      'clientSchemaVersion': serializer.toJson<int>(clientSchemaVersion),
      'deviceId': serializer.toJson<String?>(deviceId),
      'dependencyIdsJson': serializer.toJson<String>(dependencyIdsJson),
      'leaseOwner': serializer.toJson<String?>(leaseOwner),
      'leaseExpiresAt': serializer.toJson<DateTime?>(leaseExpiresAt),
      'nextAttemptAt': serializer.toJson<DateTime?>(nextAttemptAt),
      'failureClass': serializer.toJson<String?>(failureClass),
      'firstAttemptAt': serializer.toJson<DateTime?>(firstAttemptAt),
      'lastAttemptAt': serializer.toJson<DateTime?>(lastAttemptAt),
      'serverAckAt': serializer.toJson<DateTime?>(serverAckAt),
      'serverReferenceId': serializer.toJson<String?>(serverReferenceId),
    };
  }

  SyncOutboxData copyWith({
    String? operationId,
    String? userId,
    String? storeId,
    String? aggregateType,
    String? aggregateId,
    String? operationType,
    String? payloadJson,
    String? payloadHash,
    String? syncStatus,
    int? retryCount,
    Value<String?> lastError = const Value.absent(),
    DateTime? localCreatedAt,
    DateTime? occurredAt,
    int? clientSchemaVersion,
    Value<String?> deviceId = const Value.absent(),
    String? dependencyIdsJson,
    Value<String?> leaseOwner = const Value.absent(),
    Value<DateTime?> leaseExpiresAt = const Value.absent(),
    Value<DateTime?> nextAttemptAt = const Value.absent(),
    Value<String?> failureClass = const Value.absent(),
    Value<DateTime?> firstAttemptAt = const Value.absent(),
    Value<DateTime?> lastAttemptAt = const Value.absent(),
    Value<DateTime?> serverAckAt = const Value.absent(),
    Value<String?> serverReferenceId = const Value.absent(),
  }) => SyncOutboxData(
    operationId: operationId ?? this.operationId,
    userId: userId ?? this.userId,
    storeId: storeId ?? this.storeId,
    aggregateType: aggregateType ?? this.aggregateType,
    aggregateId: aggregateId ?? this.aggregateId,
    operationType: operationType ?? this.operationType,
    payloadJson: payloadJson ?? this.payloadJson,
    payloadHash: payloadHash ?? this.payloadHash,
    syncStatus: syncStatus ?? this.syncStatus,
    retryCount: retryCount ?? this.retryCount,
    lastError: lastError.present ? lastError.value : this.lastError,
    localCreatedAt: localCreatedAt ?? this.localCreatedAt,
    occurredAt: occurredAt ?? this.occurredAt,
    clientSchemaVersion: clientSchemaVersion ?? this.clientSchemaVersion,
    deviceId: deviceId.present ? deviceId.value : this.deviceId,
    dependencyIdsJson: dependencyIdsJson ?? this.dependencyIdsJson,
    leaseOwner: leaseOwner.present ? leaseOwner.value : this.leaseOwner,
    leaseExpiresAt: leaseExpiresAt.present
        ? leaseExpiresAt.value
        : this.leaseExpiresAt,
    nextAttemptAt: nextAttemptAt.present
        ? nextAttemptAt.value
        : this.nextAttemptAt,
    failureClass: failureClass.present ? failureClass.value : this.failureClass,
    firstAttemptAt: firstAttemptAt.present
        ? firstAttemptAt.value
        : this.firstAttemptAt,
    lastAttemptAt: lastAttemptAt.present
        ? lastAttemptAt.value
        : this.lastAttemptAt,
    serverAckAt: serverAckAt.present ? serverAckAt.value : this.serverAckAt,
    serverReferenceId: serverReferenceId.present
        ? serverReferenceId.value
        : this.serverReferenceId,
  );
  SyncOutboxData copyWithCompanion(SyncOutboxCompanion data) {
    return SyncOutboxData(
      operationId: data.operationId.present
          ? data.operationId.value
          : this.operationId,
      userId: data.userId.present ? data.userId.value : this.userId,
      storeId: data.storeId.present ? data.storeId.value : this.storeId,
      aggregateType: data.aggregateType.present
          ? data.aggregateType.value
          : this.aggregateType,
      aggregateId: data.aggregateId.present
          ? data.aggregateId.value
          : this.aggregateId,
      operationType: data.operationType.present
          ? data.operationType.value
          : this.operationType,
      payloadJson: data.payloadJson.present
          ? data.payloadJson.value
          : this.payloadJson,
      payloadHash: data.payloadHash.present
          ? data.payloadHash.value
          : this.payloadHash,
      syncStatus: data.syncStatus.present
          ? data.syncStatus.value
          : this.syncStatus,
      retryCount: data.retryCount.present
          ? data.retryCount.value
          : this.retryCount,
      lastError: data.lastError.present ? data.lastError.value : this.lastError,
      localCreatedAt: data.localCreatedAt.present
          ? data.localCreatedAt.value
          : this.localCreatedAt,
      occurredAt: data.occurredAt.present
          ? data.occurredAt.value
          : this.occurredAt,
      clientSchemaVersion: data.clientSchemaVersion.present
          ? data.clientSchemaVersion.value
          : this.clientSchemaVersion,
      deviceId: data.deviceId.present ? data.deviceId.value : this.deviceId,
      dependencyIdsJson: data.dependencyIdsJson.present
          ? data.dependencyIdsJson.value
          : this.dependencyIdsJson,
      leaseOwner: data.leaseOwner.present
          ? data.leaseOwner.value
          : this.leaseOwner,
      leaseExpiresAt: data.leaseExpiresAt.present
          ? data.leaseExpiresAt.value
          : this.leaseExpiresAt,
      nextAttemptAt: data.nextAttemptAt.present
          ? data.nextAttemptAt.value
          : this.nextAttemptAt,
      failureClass: data.failureClass.present
          ? data.failureClass.value
          : this.failureClass,
      firstAttemptAt: data.firstAttemptAt.present
          ? data.firstAttemptAt.value
          : this.firstAttemptAt,
      lastAttemptAt: data.lastAttemptAt.present
          ? data.lastAttemptAt.value
          : this.lastAttemptAt,
      serverAckAt: data.serverAckAt.present
          ? data.serverAckAt.value
          : this.serverAckAt,
      serverReferenceId: data.serverReferenceId.present
          ? data.serverReferenceId.value
          : this.serverReferenceId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncOutboxData(')
          ..write('operationId: $operationId, ')
          ..write('userId: $userId, ')
          ..write('storeId: $storeId, ')
          ..write('aggregateType: $aggregateType, ')
          ..write('aggregateId: $aggregateId, ')
          ..write('operationType: $operationType, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('payloadHash: $payloadHash, ')
          ..write('syncStatus: $syncStatus, ')
          ..write('retryCount: $retryCount, ')
          ..write('lastError: $lastError, ')
          ..write('localCreatedAt: $localCreatedAt, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('clientSchemaVersion: $clientSchemaVersion, ')
          ..write('deviceId: $deviceId, ')
          ..write('dependencyIdsJson: $dependencyIdsJson, ')
          ..write('leaseOwner: $leaseOwner, ')
          ..write('leaseExpiresAt: $leaseExpiresAt, ')
          ..write('nextAttemptAt: $nextAttemptAt, ')
          ..write('failureClass: $failureClass, ')
          ..write('firstAttemptAt: $firstAttemptAt, ')
          ..write('lastAttemptAt: $lastAttemptAt, ')
          ..write('serverAckAt: $serverAckAt, ')
          ..write('serverReferenceId: $serverReferenceId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    operationId,
    userId,
    storeId,
    aggregateType,
    aggregateId,
    operationType,
    payloadJson,
    payloadHash,
    syncStatus,
    retryCount,
    lastError,
    localCreatedAt,
    occurredAt,
    clientSchemaVersion,
    deviceId,
    dependencyIdsJson,
    leaseOwner,
    leaseExpiresAt,
    nextAttemptAt,
    failureClass,
    firstAttemptAt,
    lastAttemptAt,
    serverAckAt,
    serverReferenceId,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncOutboxData &&
          other.operationId == this.operationId &&
          other.userId == this.userId &&
          other.storeId == this.storeId &&
          other.aggregateType == this.aggregateType &&
          other.aggregateId == this.aggregateId &&
          other.operationType == this.operationType &&
          other.payloadJson == this.payloadJson &&
          other.payloadHash == this.payloadHash &&
          other.syncStatus == this.syncStatus &&
          other.retryCount == this.retryCount &&
          other.lastError == this.lastError &&
          other.localCreatedAt == this.localCreatedAt &&
          other.occurredAt == this.occurredAt &&
          other.clientSchemaVersion == this.clientSchemaVersion &&
          other.deviceId == this.deviceId &&
          other.dependencyIdsJson == this.dependencyIdsJson &&
          other.leaseOwner == this.leaseOwner &&
          other.leaseExpiresAt == this.leaseExpiresAt &&
          other.nextAttemptAt == this.nextAttemptAt &&
          other.failureClass == this.failureClass &&
          other.firstAttemptAt == this.firstAttemptAt &&
          other.lastAttemptAt == this.lastAttemptAt &&
          other.serverAckAt == this.serverAckAt &&
          other.serverReferenceId == this.serverReferenceId);
}

class SyncOutboxCompanion extends UpdateCompanion<SyncOutboxData> {
  final Value<String> operationId;
  final Value<String> userId;
  final Value<String> storeId;
  final Value<String> aggregateType;
  final Value<String> aggregateId;
  final Value<String> operationType;
  final Value<String> payloadJson;
  final Value<String> payloadHash;
  final Value<String> syncStatus;
  final Value<int> retryCount;
  final Value<String?> lastError;
  final Value<DateTime> localCreatedAt;
  final Value<DateTime> occurredAt;
  final Value<int> clientSchemaVersion;
  final Value<String?> deviceId;
  final Value<String> dependencyIdsJson;
  final Value<String?> leaseOwner;
  final Value<DateTime?> leaseExpiresAt;
  final Value<DateTime?> nextAttemptAt;
  final Value<String?> failureClass;
  final Value<DateTime?> firstAttemptAt;
  final Value<DateTime?> lastAttemptAt;
  final Value<DateTime?> serverAckAt;
  final Value<String?> serverReferenceId;
  final Value<int> rowid;
  const SyncOutboxCompanion({
    this.operationId = const Value.absent(),
    this.userId = const Value.absent(),
    this.storeId = const Value.absent(),
    this.aggregateType = const Value.absent(),
    this.aggregateId = const Value.absent(),
    this.operationType = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.payloadHash = const Value.absent(),
    this.syncStatus = const Value.absent(),
    this.retryCount = const Value.absent(),
    this.lastError = const Value.absent(),
    this.localCreatedAt = const Value.absent(),
    this.occurredAt = const Value.absent(),
    this.clientSchemaVersion = const Value.absent(),
    this.deviceId = const Value.absent(),
    this.dependencyIdsJson = const Value.absent(),
    this.leaseOwner = const Value.absent(),
    this.leaseExpiresAt = const Value.absent(),
    this.nextAttemptAt = const Value.absent(),
    this.failureClass = const Value.absent(),
    this.firstAttemptAt = const Value.absent(),
    this.lastAttemptAt = const Value.absent(),
    this.serverAckAt = const Value.absent(),
    this.serverReferenceId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncOutboxCompanion.insert({
    required String operationId,
    required String userId,
    required String storeId,
    required String aggregateType,
    required String aggregateId,
    required String operationType,
    required String payloadJson,
    required String payloadHash,
    required String syncStatus,
    this.retryCount = const Value.absent(),
    this.lastError = const Value.absent(),
    required DateTime localCreatedAt,
    required DateTime occurredAt,
    this.clientSchemaVersion = const Value.absent(),
    this.deviceId = const Value.absent(),
    this.dependencyIdsJson = const Value.absent(),
    this.leaseOwner = const Value.absent(),
    this.leaseExpiresAt = const Value.absent(),
    this.nextAttemptAt = const Value.absent(),
    this.failureClass = const Value.absent(),
    this.firstAttemptAt = const Value.absent(),
    this.lastAttemptAt = const Value.absent(),
    this.serverAckAt = const Value.absent(),
    this.serverReferenceId = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : operationId = Value(operationId),
       userId = Value(userId),
       storeId = Value(storeId),
       aggregateType = Value(aggregateType),
       aggregateId = Value(aggregateId),
       operationType = Value(operationType),
       payloadJson = Value(payloadJson),
       payloadHash = Value(payloadHash),
       syncStatus = Value(syncStatus),
       localCreatedAt = Value(localCreatedAt),
       occurredAt = Value(occurredAt);
  static Insertable<SyncOutboxData> custom({
    Expression<String>? operationId,
    Expression<String>? userId,
    Expression<String>? storeId,
    Expression<String>? aggregateType,
    Expression<String>? aggregateId,
    Expression<String>? operationType,
    Expression<String>? payloadJson,
    Expression<String>? payloadHash,
    Expression<String>? syncStatus,
    Expression<int>? retryCount,
    Expression<String>? lastError,
    Expression<DateTime>? localCreatedAt,
    Expression<DateTime>? occurredAt,
    Expression<int>? clientSchemaVersion,
    Expression<String>? deviceId,
    Expression<String>? dependencyIdsJson,
    Expression<String>? leaseOwner,
    Expression<DateTime>? leaseExpiresAt,
    Expression<DateTime>? nextAttemptAt,
    Expression<String>? failureClass,
    Expression<DateTime>? firstAttemptAt,
    Expression<DateTime>? lastAttemptAt,
    Expression<DateTime>? serverAckAt,
    Expression<String>? serverReferenceId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (operationId != null) 'operation_id': operationId,
      if (userId != null) 'user_id': userId,
      if (storeId != null) 'store_id': storeId,
      if (aggregateType != null) 'aggregate_type': aggregateType,
      if (aggregateId != null) 'aggregate_id': aggregateId,
      if (operationType != null) 'operation_type': operationType,
      if (payloadJson != null) 'payload_json': payloadJson,
      if (payloadHash != null) 'payload_hash': payloadHash,
      if (syncStatus != null) 'sync_status': syncStatus,
      if (retryCount != null) 'retry_count': retryCount,
      if (lastError != null) 'last_error': lastError,
      if (localCreatedAt != null) 'local_created_at': localCreatedAt,
      if (occurredAt != null) 'occurred_at': occurredAt,
      if (clientSchemaVersion != null)
        'client_schema_version': clientSchemaVersion,
      if (deviceId != null) 'device_id': deviceId,
      if (dependencyIdsJson != null) 'dependency_ids_json': dependencyIdsJson,
      if (leaseOwner != null) 'lease_owner': leaseOwner,
      if (leaseExpiresAt != null) 'lease_expires_at': leaseExpiresAt,
      if (nextAttemptAt != null) 'next_attempt_at': nextAttemptAt,
      if (failureClass != null) 'failure_class': failureClass,
      if (firstAttemptAt != null) 'first_attempt_at': firstAttemptAt,
      if (lastAttemptAt != null) 'last_attempt_at': lastAttemptAt,
      if (serverAckAt != null) 'server_ack_at': serverAckAt,
      if (serverReferenceId != null) 'server_reference_id': serverReferenceId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncOutboxCompanion copyWith({
    Value<String>? operationId,
    Value<String>? userId,
    Value<String>? storeId,
    Value<String>? aggregateType,
    Value<String>? aggregateId,
    Value<String>? operationType,
    Value<String>? payloadJson,
    Value<String>? payloadHash,
    Value<String>? syncStatus,
    Value<int>? retryCount,
    Value<String?>? lastError,
    Value<DateTime>? localCreatedAt,
    Value<DateTime>? occurredAt,
    Value<int>? clientSchemaVersion,
    Value<String?>? deviceId,
    Value<String>? dependencyIdsJson,
    Value<String?>? leaseOwner,
    Value<DateTime?>? leaseExpiresAt,
    Value<DateTime?>? nextAttemptAt,
    Value<String?>? failureClass,
    Value<DateTime?>? firstAttemptAt,
    Value<DateTime?>? lastAttemptAt,
    Value<DateTime?>? serverAckAt,
    Value<String?>? serverReferenceId,
    Value<int>? rowid,
  }) {
    return SyncOutboxCompanion(
      operationId: operationId ?? this.operationId,
      userId: userId ?? this.userId,
      storeId: storeId ?? this.storeId,
      aggregateType: aggregateType ?? this.aggregateType,
      aggregateId: aggregateId ?? this.aggregateId,
      operationType: operationType ?? this.operationType,
      payloadJson: payloadJson ?? this.payloadJson,
      payloadHash: payloadHash ?? this.payloadHash,
      syncStatus: syncStatus ?? this.syncStatus,
      retryCount: retryCount ?? this.retryCount,
      lastError: lastError ?? this.lastError,
      localCreatedAt: localCreatedAt ?? this.localCreatedAt,
      occurredAt: occurredAt ?? this.occurredAt,
      clientSchemaVersion: clientSchemaVersion ?? this.clientSchemaVersion,
      deviceId: deviceId ?? this.deviceId,
      dependencyIdsJson: dependencyIdsJson ?? this.dependencyIdsJson,
      leaseOwner: leaseOwner ?? this.leaseOwner,
      leaseExpiresAt: leaseExpiresAt ?? this.leaseExpiresAt,
      nextAttemptAt: nextAttemptAt ?? this.nextAttemptAt,
      failureClass: failureClass ?? this.failureClass,
      firstAttemptAt: firstAttemptAt ?? this.firstAttemptAt,
      lastAttemptAt: lastAttemptAt ?? this.lastAttemptAt,
      serverAckAt: serverAckAt ?? this.serverAckAt,
      serverReferenceId: serverReferenceId ?? this.serverReferenceId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (operationId.present) {
      map['operation_id'] = Variable<String>(operationId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (storeId.present) {
      map['store_id'] = Variable<String>(storeId.value);
    }
    if (aggregateType.present) {
      map['aggregate_type'] = Variable<String>(aggregateType.value);
    }
    if (aggregateId.present) {
      map['aggregate_id'] = Variable<String>(aggregateId.value);
    }
    if (operationType.present) {
      map['operation_type'] = Variable<String>(operationType.value);
    }
    if (payloadJson.present) {
      map['payload_json'] = Variable<String>(payloadJson.value);
    }
    if (payloadHash.present) {
      map['payload_hash'] = Variable<String>(payloadHash.value);
    }
    if (syncStatus.present) {
      map['sync_status'] = Variable<String>(syncStatus.value);
    }
    if (retryCount.present) {
      map['retry_count'] = Variable<int>(retryCount.value);
    }
    if (lastError.present) {
      map['last_error'] = Variable<String>(lastError.value);
    }
    if (localCreatedAt.present) {
      map['local_created_at'] = Variable<DateTime>(localCreatedAt.value);
    }
    if (occurredAt.present) {
      map['occurred_at'] = Variable<DateTime>(occurredAt.value);
    }
    if (clientSchemaVersion.present) {
      map['client_schema_version'] = Variable<int>(clientSchemaVersion.value);
    }
    if (deviceId.present) {
      map['device_id'] = Variable<String>(deviceId.value);
    }
    if (dependencyIdsJson.present) {
      map['dependency_ids_json'] = Variable<String>(dependencyIdsJson.value);
    }
    if (leaseOwner.present) {
      map['lease_owner'] = Variable<String>(leaseOwner.value);
    }
    if (leaseExpiresAt.present) {
      map['lease_expires_at'] = Variable<DateTime>(leaseExpiresAt.value);
    }
    if (nextAttemptAt.present) {
      map['next_attempt_at'] = Variable<DateTime>(nextAttemptAt.value);
    }
    if (failureClass.present) {
      map['failure_class'] = Variable<String>(failureClass.value);
    }
    if (firstAttemptAt.present) {
      map['first_attempt_at'] = Variable<DateTime>(firstAttemptAt.value);
    }
    if (lastAttemptAt.present) {
      map['last_attempt_at'] = Variable<DateTime>(lastAttemptAt.value);
    }
    if (serverAckAt.present) {
      map['server_ack_at'] = Variable<DateTime>(serverAckAt.value);
    }
    if (serverReferenceId.present) {
      map['server_reference_id'] = Variable<String>(serverReferenceId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncOutboxCompanion(')
          ..write('operationId: $operationId, ')
          ..write('userId: $userId, ')
          ..write('storeId: $storeId, ')
          ..write('aggregateType: $aggregateType, ')
          ..write('aggregateId: $aggregateId, ')
          ..write('operationType: $operationType, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('payloadHash: $payloadHash, ')
          ..write('syncStatus: $syncStatus, ')
          ..write('retryCount: $retryCount, ')
          ..write('lastError: $lastError, ')
          ..write('localCreatedAt: $localCreatedAt, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('clientSchemaVersion: $clientSchemaVersion, ')
          ..write('deviceId: $deviceId, ')
          ..write('dependencyIdsJson: $dependencyIdsJson, ')
          ..write('leaseOwner: $leaseOwner, ')
          ..write('leaseExpiresAt: $leaseExpiresAt, ')
          ..write('nextAttemptAt: $nextAttemptAt, ')
          ..write('failureClass: $failureClass, ')
          ..write('firstAttemptAt: $firstAttemptAt, ')
          ..write('lastAttemptAt: $lastAttemptAt, ')
          ..write('serverAckAt: $serverAckAt, ')
          ..write('serverReferenceId: $serverReferenceId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $LocalSavedOrdersTable localSavedOrders = $LocalSavedOrdersTable(
    this,
  );
  late final $SyncOutboxTable syncOutbox = $SyncOutboxTable(this);
  late final Index idxLocalSavedOrdersScopeStatus = Index(
    'idx_local_saved_orders_scope_status',
    'CREATE INDEX idx_local_saved_orders_scope_status ON local_saved_orders (user_id, store_id, sync_status)',
  );
  late final Index idxSyncOutboxScopeStatus = Index(
    'idx_sync_outbox_scope_status',
    'CREATE INDEX idx_sync_outbox_scope_status ON sync_outbox (user_id, store_id, sync_status, next_attempt_at, local_created_at)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    localSavedOrders,
    syncOutbox,
    idxLocalSavedOrdersScopeStatus,
    idxSyncOutboxScopeStatus,
  ];
}

typedef $$LocalSavedOrdersTableCreateCompanionBuilder =
    LocalSavedOrdersCompanion Function({
      required String localId,
      Value<String?> serverId,
      required String userId,
      required String storeId,
      required String displayName,
      required String itemsJson,
      required int totalAmount,
      required String status,
      Value<int?> serverVersion,
      required String syncStatus,
      required DateTime createdAt,
      required DateTime updatedAt,
      Value<int> rowid,
    });
typedef $$LocalSavedOrdersTableUpdateCompanionBuilder =
    LocalSavedOrdersCompanion Function({
      Value<String> localId,
      Value<String?> serverId,
      Value<String> userId,
      Value<String> storeId,
      Value<String> displayName,
      Value<String> itemsJson,
      Value<int> totalAmount,
      Value<String> status,
      Value<int?> serverVersion,
      Value<String> syncStatus,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
      Value<int> rowid,
    });

class $$LocalSavedOrdersTableFilterComposer
    extends Composer<_$AppDatabase, $LocalSavedOrdersTable> {
  $$LocalSavedOrdersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get localId => $composableBuilder(
    column: $table.localId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get itemsJson => $composableBuilder(
    column: $table.itemsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalAmount => $composableBuilder(
    column: $table.totalAmount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalSavedOrdersTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalSavedOrdersTable> {
  $$LocalSavedOrdersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get localId => $composableBuilder(
    column: $table.localId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get itemsJson => $composableBuilder(
    column: $table.itemsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalAmount => $composableBuilder(
    column: $table.totalAmount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalSavedOrdersTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalSavedOrdersTable> {
  $$LocalSavedOrdersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get localId =>
      $composableBuilder(column: $table.localId, builder: (column) => column);

  GeneratedColumn<String> get serverId =>
      $composableBuilder(column: $table.serverId, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get storeId =>
      $composableBuilder(column: $table.storeId, builder: (column) => column);

  GeneratedColumn<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get itemsJson =>
      $composableBuilder(column: $table.itemsJson, builder: (column) => column);

  GeneratedColumn<int> get totalAmount => $composableBuilder(
    column: $table.totalAmount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get serverVersion => $composableBuilder(
    column: $table.serverVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$LocalSavedOrdersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalSavedOrdersTable,
          LocalSavedOrder,
          $$LocalSavedOrdersTableFilterComposer,
          $$LocalSavedOrdersTableOrderingComposer,
          $$LocalSavedOrdersTableAnnotationComposer,
          $$LocalSavedOrdersTableCreateCompanionBuilder,
          $$LocalSavedOrdersTableUpdateCompanionBuilder,
          (
            LocalSavedOrder,
            BaseReferences<
              _$AppDatabase,
              $LocalSavedOrdersTable,
              LocalSavedOrder
            >,
          ),
          LocalSavedOrder,
          PrefetchHooks Function()
        > {
  $$LocalSavedOrdersTableTableManager(
    _$AppDatabase db,
    $LocalSavedOrdersTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalSavedOrdersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalSavedOrdersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalSavedOrdersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> localId = const Value.absent(),
                Value<String?> serverId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> storeId = const Value.absent(),
                Value<String> displayName = const Value.absent(),
                Value<String> itemsJson = const Value.absent(),
                Value<int> totalAmount = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int?> serverVersion = const Value.absent(),
                Value<String> syncStatus = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalSavedOrdersCompanion(
                localId: localId,
                serverId: serverId,
                userId: userId,
                storeId: storeId,
                displayName: displayName,
                itemsJson: itemsJson,
                totalAmount: totalAmount,
                status: status,
                serverVersion: serverVersion,
                syncStatus: syncStatus,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String localId,
                Value<String?> serverId = const Value.absent(),
                required String userId,
                required String storeId,
                required String displayName,
                required String itemsJson,
                required int totalAmount,
                required String status,
                Value<int?> serverVersion = const Value.absent(),
                required String syncStatus,
                required DateTime createdAt,
                required DateTime updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => LocalSavedOrdersCompanion.insert(
                localId: localId,
                serverId: serverId,
                userId: userId,
                storeId: storeId,
                displayName: displayName,
                itemsJson: itemsJson,
                totalAmount: totalAmount,
                status: status,
                serverVersion: serverVersion,
                syncStatus: syncStatus,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalSavedOrdersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalSavedOrdersTable,
      LocalSavedOrder,
      $$LocalSavedOrdersTableFilterComposer,
      $$LocalSavedOrdersTableOrderingComposer,
      $$LocalSavedOrdersTableAnnotationComposer,
      $$LocalSavedOrdersTableCreateCompanionBuilder,
      $$LocalSavedOrdersTableUpdateCompanionBuilder,
      (
        LocalSavedOrder,
        BaseReferences<_$AppDatabase, $LocalSavedOrdersTable, LocalSavedOrder>,
      ),
      LocalSavedOrder,
      PrefetchHooks Function()
    >;
typedef $$SyncOutboxTableCreateCompanionBuilder =
    SyncOutboxCompanion Function({
      required String operationId,
      required String userId,
      required String storeId,
      required String aggregateType,
      required String aggregateId,
      required String operationType,
      required String payloadJson,
      required String payloadHash,
      required String syncStatus,
      Value<int> retryCount,
      Value<String?> lastError,
      required DateTime localCreatedAt,
      required DateTime occurredAt,
      Value<int> clientSchemaVersion,
      Value<String?> deviceId,
      Value<String> dependencyIdsJson,
      Value<String?> leaseOwner,
      Value<DateTime?> leaseExpiresAt,
      Value<DateTime?> nextAttemptAt,
      Value<String?> failureClass,
      Value<DateTime?> firstAttemptAt,
      Value<DateTime?> lastAttemptAt,
      Value<DateTime?> serverAckAt,
      Value<String?> serverReferenceId,
      Value<int> rowid,
    });
typedef $$SyncOutboxTableUpdateCompanionBuilder =
    SyncOutboxCompanion Function({
      Value<String> operationId,
      Value<String> userId,
      Value<String> storeId,
      Value<String> aggregateType,
      Value<String> aggregateId,
      Value<String> operationType,
      Value<String> payloadJson,
      Value<String> payloadHash,
      Value<String> syncStatus,
      Value<int> retryCount,
      Value<String?> lastError,
      Value<DateTime> localCreatedAt,
      Value<DateTime> occurredAt,
      Value<int> clientSchemaVersion,
      Value<String?> deviceId,
      Value<String> dependencyIdsJson,
      Value<String?> leaseOwner,
      Value<DateTime?> leaseExpiresAt,
      Value<DateTime?> nextAttemptAt,
      Value<String?> failureClass,
      Value<DateTime?> firstAttemptAt,
      Value<DateTime?> lastAttemptAt,
      Value<DateTime?> serverAckAt,
      Value<String?> serverReferenceId,
      Value<int> rowid,
    });

class $$SyncOutboxTableFilterComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get aggregateType => $composableBuilder(
    column: $table.aggregateType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get aggregateId => $composableBuilder(
    column: $table.aggregateId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get operationType => $composableBuilder(
    column: $table.operationType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadHash => $composableBuilder(
    column: $table.payloadHash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get retryCount => $composableBuilder(
    column: $table.retryCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get localCreatedAt => $composableBuilder(
    column: $table.localCreatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get clientSchemaVersion => $composableBuilder(
    column: $table.clientSchemaVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deviceId => $composableBuilder(
    column: $table.deviceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dependencyIdsJson => $composableBuilder(
    column: $table.dependencyIdsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get leaseOwner => $composableBuilder(
    column: $table.leaseOwner,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get leaseExpiresAt => $composableBuilder(
    column: $table.leaseExpiresAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get nextAttemptAt => $composableBuilder(
    column: $table.nextAttemptAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get failureClass => $composableBuilder(
    column: $table.failureClass,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get firstAttemptAt => $composableBuilder(
    column: $table.firstAttemptAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastAttemptAt => $composableBuilder(
    column: $table.lastAttemptAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get serverAckAt => $composableBuilder(
    column: $table.serverAckAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get serverReferenceId => $composableBuilder(
    column: $table.serverReferenceId,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncOutboxTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get aggregateType => $composableBuilder(
    column: $table.aggregateType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get aggregateId => $composableBuilder(
    column: $table.aggregateId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get operationType => $composableBuilder(
    column: $table.operationType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadHash => $composableBuilder(
    column: $table.payloadHash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get retryCount => $composableBuilder(
    column: $table.retryCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get localCreatedAt => $composableBuilder(
    column: $table.localCreatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get clientSchemaVersion => $composableBuilder(
    column: $table.clientSchemaVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deviceId => $composableBuilder(
    column: $table.deviceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dependencyIdsJson => $composableBuilder(
    column: $table.dependencyIdsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get leaseOwner => $composableBuilder(
    column: $table.leaseOwner,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get leaseExpiresAt => $composableBuilder(
    column: $table.leaseExpiresAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get nextAttemptAt => $composableBuilder(
    column: $table.nextAttemptAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get failureClass => $composableBuilder(
    column: $table.failureClass,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get firstAttemptAt => $composableBuilder(
    column: $table.firstAttemptAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastAttemptAt => $composableBuilder(
    column: $table.lastAttemptAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get serverAckAt => $composableBuilder(
    column: $table.serverAckAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get serverReferenceId => $composableBuilder(
    column: $table.serverReferenceId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncOutboxTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get operationId => $composableBuilder(
    column: $table.operationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get storeId =>
      $composableBuilder(column: $table.storeId, builder: (column) => column);

  GeneratedColumn<String> get aggregateType => $composableBuilder(
    column: $table.aggregateType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get aggregateId => $composableBuilder(
    column: $table.aggregateId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get operationType => $composableBuilder(
    column: $table.operationType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payloadHash => $composableBuilder(
    column: $table.payloadHash,
    builder: (column) => column,
  );

  GeneratedColumn<String> get syncStatus => $composableBuilder(
    column: $table.syncStatus,
    builder: (column) => column,
  );

  GeneratedColumn<int> get retryCount => $composableBuilder(
    column: $table.retryCount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastError =>
      $composableBuilder(column: $table.lastError, builder: (column) => column);

  GeneratedColumn<DateTime> get localCreatedAt => $composableBuilder(
    column: $table.localCreatedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get clientSchemaVersion => $composableBuilder(
    column: $table.clientSchemaVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get deviceId =>
      $composableBuilder(column: $table.deviceId, builder: (column) => column);

  GeneratedColumn<String> get dependencyIdsJson => $composableBuilder(
    column: $table.dependencyIdsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get leaseOwner => $composableBuilder(
    column: $table.leaseOwner,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get leaseExpiresAt => $composableBuilder(
    column: $table.leaseExpiresAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get nextAttemptAt => $composableBuilder(
    column: $table.nextAttemptAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get failureClass => $composableBuilder(
    column: $table.failureClass,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get firstAttemptAt => $composableBuilder(
    column: $table.firstAttemptAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastAttemptAt => $composableBuilder(
    column: $table.lastAttemptAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get serverAckAt => $composableBuilder(
    column: $table.serverAckAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get serverReferenceId => $composableBuilder(
    column: $table.serverReferenceId,
    builder: (column) => column,
  );
}

class $$SyncOutboxTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncOutboxTable,
          SyncOutboxData,
          $$SyncOutboxTableFilterComposer,
          $$SyncOutboxTableOrderingComposer,
          $$SyncOutboxTableAnnotationComposer,
          $$SyncOutboxTableCreateCompanionBuilder,
          $$SyncOutboxTableUpdateCompanionBuilder,
          (
            SyncOutboxData,
            BaseReferences<_$AppDatabase, $SyncOutboxTable, SyncOutboxData>,
          ),
          SyncOutboxData,
          PrefetchHooks Function()
        > {
  $$SyncOutboxTableTableManager(_$AppDatabase db, $SyncOutboxTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncOutboxTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncOutboxTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncOutboxTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> operationId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> storeId = const Value.absent(),
                Value<String> aggregateType = const Value.absent(),
                Value<String> aggregateId = const Value.absent(),
                Value<String> operationType = const Value.absent(),
                Value<String> payloadJson = const Value.absent(),
                Value<String> payloadHash = const Value.absent(),
                Value<String> syncStatus = const Value.absent(),
                Value<int> retryCount = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                Value<DateTime> localCreatedAt = const Value.absent(),
                Value<DateTime> occurredAt = const Value.absent(),
                Value<int> clientSchemaVersion = const Value.absent(),
                Value<String?> deviceId = const Value.absent(),
                Value<String> dependencyIdsJson = const Value.absent(),
                Value<String?> leaseOwner = const Value.absent(),
                Value<DateTime?> leaseExpiresAt = const Value.absent(),
                Value<DateTime?> nextAttemptAt = const Value.absent(),
                Value<String?> failureClass = const Value.absent(),
                Value<DateTime?> firstAttemptAt = const Value.absent(),
                Value<DateTime?> lastAttemptAt = const Value.absent(),
                Value<DateTime?> serverAckAt = const Value.absent(),
                Value<String?> serverReferenceId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncOutboxCompanion(
                operationId: operationId,
                userId: userId,
                storeId: storeId,
                aggregateType: aggregateType,
                aggregateId: aggregateId,
                operationType: operationType,
                payloadJson: payloadJson,
                payloadHash: payloadHash,
                syncStatus: syncStatus,
                retryCount: retryCount,
                lastError: lastError,
                localCreatedAt: localCreatedAt,
                occurredAt: occurredAt,
                clientSchemaVersion: clientSchemaVersion,
                deviceId: deviceId,
                dependencyIdsJson: dependencyIdsJson,
                leaseOwner: leaseOwner,
                leaseExpiresAt: leaseExpiresAt,
                nextAttemptAt: nextAttemptAt,
                failureClass: failureClass,
                firstAttemptAt: firstAttemptAt,
                lastAttemptAt: lastAttemptAt,
                serverAckAt: serverAckAt,
                serverReferenceId: serverReferenceId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String operationId,
                required String userId,
                required String storeId,
                required String aggregateType,
                required String aggregateId,
                required String operationType,
                required String payloadJson,
                required String payloadHash,
                required String syncStatus,
                Value<int> retryCount = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                required DateTime localCreatedAt,
                required DateTime occurredAt,
                Value<int> clientSchemaVersion = const Value.absent(),
                Value<String?> deviceId = const Value.absent(),
                Value<String> dependencyIdsJson = const Value.absent(),
                Value<String?> leaseOwner = const Value.absent(),
                Value<DateTime?> leaseExpiresAt = const Value.absent(),
                Value<DateTime?> nextAttemptAt = const Value.absent(),
                Value<String?> failureClass = const Value.absent(),
                Value<DateTime?> firstAttemptAt = const Value.absent(),
                Value<DateTime?> lastAttemptAt = const Value.absent(),
                Value<DateTime?> serverAckAt = const Value.absent(),
                Value<String?> serverReferenceId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncOutboxCompanion.insert(
                operationId: operationId,
                userId: userId,
                storeId: storeId,
                aggregateType: aggregateType,
                aggregateId: aggregateId,
                operationType: operationType,
                payloadJson: payloadJson,
                payloadHash: payloadHash,
                syncStatus: syncStatus,
                retryCount: retryCount,
                lastError: lastError,
                localCreatedAt: localCreatedAt,
                occurredAt: occurredAt,
                clientSchemaVersion: clientSchemaVersion,
                deviceId: deviceId,
                dependencyIdsJson: dependencyIdsJson,
                leaseOwner: leaseOwner,
                leaseExpiresAt: leaseExpiresAt,
                nextAttemptAt: nextAttemptAt,
                failureClass: failureClass,
                firstAttemptAt: firstAttemptAt,
                lastAttemptAt: lastAttemptAt,
                serverAckAt: serverAckAt,
                serverReferenceId: serverReferenceId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncOutboxTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncOutboxTable,
      SyncOutboxData,
      $$SyncOutboxTableFilterComposer,
      $$SyncOutboxTableOrderingComposer,
      $$SyncOutboxTableAnnotationComposer,
      $$SyncOutboxTableCreateCompanionBuilder,
      $$SyncOutboxTableUpdateCompanionBuilder,
      (
        SyncOutboxData,
        BaseReferences<_$AppDatabase, $SyncOutboxTable, SyncOutboxData>,
      ),
      SyncOutboxData,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$LocalSavedOrdersTableTableManager get localSavedOrders =>
      $$LocalSavedOrdersTableTableManager(_db, _db.localSavedOrders);
  $$SyncOutboxTableTableManager get syncOutbox =>
      $$SyncOutboxTableTableManager(_db, _db.syncOutbox);
}
