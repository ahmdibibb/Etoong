import 'dart:convert';

import '../local/app_database.dart';

enum SavedOrderSyncOutcome { acknowledged, conflict }

enum SavedOrderSyncFailureKind {
  network,
  timeout,
  transientServer,
  authorization,
  schema,
  payloadMismatch,
  invalidResponse,
  unknown,
}

class SavedOrderSyncRequest {
  SavedOrderSyncRequest({
    required this.operationId,
    required this.operationType,
    required Map<String, dynamic> payload,
    required this.payloadHash,
    required this.occurredAt,
    required this.clientSchemaVersion,
    required this.deviceId,
    required List<String> dependencyIds,
  }) : payload = Map.unmodifiable(payload),
       dependencyIds = List.unmodifiable(dependencyIds);

  factory SavedOrderSyncRequest.fromOutbox(SyncOutboxData operation) {
    final payload = jsonDecode(operation.payloadJson);
    final dependencies = jsonDecode(operation.dependencyIdsJson);
    if (payload is! Map<String, dynamic>) {
      throw const FormatException('Payload outbox harus berupa JSON object');
    }
    if (dependencies is! List<dynamic>) {
      throw const FormatException('Dependency outbox harus berupa JSON array');
    }
    return SavedOrderSyncRequest(
      operationId: operation.operationId,
      operationType: operation.operationType,
      payload: payload,
      payloadHash: operation.payloadHash,
      occurredAt: operation.occurredAt,
      clientSchemaVersion: operation.clientSchemaVersion,
      deviceId: operation.deviceId,
      dependencyIds: dependencies
          .map((value) => value.toString())
          .toList(growable: false),
    );
  }

  final String operationId;
  final String operationType;
  final Map<String, dynamic> payload;
  final String payloadHash;
  final DateTime occurredAt;
  final int clientSchemaVersion;
  final String? deviceId;
  final List<String> dependencyIds;
}

class SavedOrderSyncReceipt {
  const SavedOrderSyncReceipt({
    required this.operationId,
    required this.payloadHash,
    required this.outcome,
    required this.aggregateId,
    required this.aggregateVersion,
    required this.serverTime,
    this.conflictCode,
  });

  factory SavedOrderSyncReceipt.fromJson(Map<String, dynamic> json) {
    final outcome = switch (json['outcome']) {
      'acknowledged' => SavedOrderSyncOutcome.acknowledged,
      'conflict' => SavedOrderSyncOutcome.conflict,
      _ => throw const FormatException('Outcome sync server tidak valid'),
    };
    final operationId = json['operation_id'];
    final payloadHash = json['payload_hash'];
    final aggregateId = json['aggregate_id'];
    final aggregateVersion = json['aggregate_version'];
    final serverTime = json['server_time'];
    if (operationId is! String ||
        payloadHash is! String ||
        aggregateId is! String ||
        aggregateVersion is! num ||
        serverTime is! String) {
      throw const FormatException('Receipt sync server tidak lengkap');
    }
    return SavedOrderSyncReceipt(
      operationId: operationId,
      payloadHash: payloadHash,
      outcome: outcome,
      aggregateId: aggregateId,
      aggregateVersion: aggregateVersion.toInt(),
      serverTime: DateTime.parse(serverTime).toUtc(),
      conflictCode: json['conflict_code'] as String?,
    );
  }

  final String operationId;
  final String payloadHash;
  final SavedOrderSyncOutcome outcome;
  final String aggregateId;
  final int aggregateVersion;
  final DateTime serverTime;
  final String? conflictCode;
}

class SavedOrderSyncRemoteException implements Exception {
  const SavedOrderSyncRemoteException(this.kind, this.message);

  final SavedOrderSyncFailureKind kind;
  final String message;

  @override
  String toString() => message;
}
