import '../models/saved_order_sync.dart';
import '../repositories/saved_order_repository.dart';
import 'saved_order_remote_data_source.dart';

class SavedOrderSyncEngine {
  SavedOrderSyncEngine({
    required SavedOrderRepository repository,
    required SavedOrderSyncRemoteDataSource remote,
    required DateTime Function() clock,
    required Duration Function(int attempt) jitter,
    required String workerId,
    required SavedOrderScope? Function() activeScope,
    this.leaseDuration = const Duration(seconds: 30),
  }) : _repository = repository,
       _remote = remote,
       _clock = clock,
       _jitter = jitter,
       _workerId = workerId,
       _activeScope = activeScope;

  final SavedOrderRepository _repository;
  final SavedOrderSyncRemoteDataSource _remote;
  final DateTime Function() _clock;
  final Duration Function(int attempt) _jitter;
  final String _workerId;
  final SavedOrderScope? Function() _activeScope;
  final Duration leaseDuration;
  final Map<String, Future<void>> _running = {};

  Future<void> drain(SavedOrderScope scope) {
    final key = '${scope.userId}:${scope.storeId}';
    final active = _running[key];
    if (active != null) return active;

    late Future<void> run;
    run = _drain(scope).whenComplete(() {
      if (identical(_running[key], run)) _running.remove(key);
    });
    _running[key] = run;
    return run;
  }

  Future<void> _drain(SavedOrderScope scope) async {
    while (_scopeIsActive(scope)) {
      final operation = await _repository.claimNext(
        scope,
        now: _clock().toUtc(),
        leaseOwner: _workerId,
        leaseDuration: leaseDuration,
      );
      if (operation == null || !_scopeIsActive(scope)) return;

      SavedOrderSyncRequest request;
      try {
        request = SavedOrderSyncRequest.fromOutbox(operation);
      } on FormatException catch (error) {
        await _repository.markTerminal(
          scope,
          operationId: operation.operationId,
          status: 'blocked',
          failureClass: 'invalid_payload',
          error: error.message,
        );
        continue;
      }

      try {
        final receipt = await _remote.syncOperation(request);
        if (!_scopeIsActive(scope)) return;
        if (receipt.operationId != request.operationId ||
            receipt.payloadHash != request.payloadHash ||
            receipt.aggregateId.isEmpty ||
            receipt.aggregateVersion < 1) {
          await _repository.markTerminal(
            scope,
            operationId: operation.operationId,
            status: 'blocked',
            failureClass: 'invalid_acknowledgement',
            error: 'Identity acknowledgement server tidak cocok',
          );
          continue;
        }

        if (receipt.outcome == SavedOrderSyncOutcome.conflict) {
          await _repository.markTerminal(
            scope,
            operationId: operation.operationId,
            status: 'conflict',
            failureClass: receipt.conflictCode ?? 'server_conflict',
            error: 'Perubahan server lebih baru dari operasi lokal',
          );
          continue;
        }

        await _repository.acknowledgeOperation(
          scope,
          operationId: operation.operationId,
          payloadHash: receipt.payloadHash,
          aggregateId: receipt.aggregateId,
          aggregateVersion: receipt.aggregateVersion,
          serverAckAt: receipt.serverTime,
        );
      } on SavedOrderSyncRemoteException catch (error) {
        if (!_scopeIsActive(scope)) return;
        if (_isTransient(error.kind)) {
          final attempt = operation.retryCount;
          final delay = _backoff(attempt) + _jitter(attempt);
          await _repository.retryOperation(
            scope,
            operationId: operation.operationId,
            now: _clock().toUtc(),
            nextAttemptAt: _clock().toUtc().add(delay),
            failureClass: _failureName(error.kind),
            error: error.message,
          );
        } else if (error.kind == SavedOrderSyncFailureKind.payloadMismatch) {
          await _repository.markTerminal(
            scope,
            operationId: operation.operationId,
            status: 'conflict',
            failureClass: _failureName(error.kind),
            error: error.message,
          );
        } else {
          await _repository.markTerminal(
            scope,
            operationId: operation.operationId,
            status: 'blocked',
            failureClass: _failureName(error.kind),
            error: error.message,
          );
        }
      }
    }
  }

  bool _scopeIsActive(SavedOrderScope expected) {
    final active = _activeScope();
    return active?.userId == expected.userId &&
        active?.storeId == expected.storeId;
  }

  bool _isTransient(SavedOrderSyncFailureKind kind) =>
      kind == SavedOrderSyncFailureKind.network ||
      kind == SavedOrderSyncFailureKind.timeout ||
      kind == SavedOrderSyncFailureKind.transientServer;

  Duration _backoff(int retryCount) {
    final exponent = retryCount.clamp(0, 7);
    return Duration(seconds: 2 << exponent);
  }

  String _failureName(SavedOrderSyncFailureKind kind) => switch (kind) {
    SavedOrderSyncFailureKind.transientServer => 'server_transient',
    SavedOrderSyncFailureKind.payloadMismatch => 'payload_mismatch',
    SavedOrderSyncFailureKind.invalidResponse => 'invalid_response',
    _ => kind.name,
  };
}
