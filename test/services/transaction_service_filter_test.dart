import 'dart:convert';

import 'package:etoong/providers/report_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';
import 'package:etoong/services/transaction_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Klien REST tiruan yang mencatat setiap query yang benar-benar dikirim.
({TransactionService service, List<Request> requests}) _spyService() {
  final requests = <Request>[];
  final http = MockClient((incoming) async {
    requests.add(incoming);
    return Response(
      jsonEncode([]),
      200,
      headers: {'content-type': 'application/json'},
      request: incoming,
    );
  });
  final client = SupabaseClient(
    'https://example.supabase.co',
    'anon-key',
    httpClient: http,
  );
  return (service: TransactionService(client: client), requests: requests);
}

String _statusQuery(Request request) =>
    request.url.queryParameters['status'] ?? '';

void main() {
  test('default hanya mengambil status completed', () async {
    final spy = _spyService();

    await spy.service.fetchTransactions();

    expect(_statusQuery(spy.requests.single), 'eq.completed');
  });

  test('includeVoided mengambil completed dan voided', () async {
    final spy = _spyService();

    await spy.service.fetchTransactions(includeVoided: true);

    expect(_statusQuery(spy.requests.single), 'in.("completed","voided")');
  });

  test('transaksi hari ini tidak pernah meminta baris void', () async {
    final spy = _spyService();

    await spy.service.fetchTodayTransactions();

    expect(spy.requests, isNotEmpty);
    for (final request in spy.requests) {
      expect(_statusQuery(request), 'eq.completed');
    }
  });

  test('recentTransactionsProvider tetap mengecualikan void', () async {
    final spy = _spyService();
    final container = ProviderContainer(
      overrides: [transactionServiceProvider.overrideWithValue(spy.service)],
    );
    addTearDown(container.dispose);

    await container.read(recentTransactionsProvider.future);

    expect(spy.requests, isNotEmpty);
    for (final request in spy.requests) {
      expect(_statusQuery(request), 'eq.completed');
    }
  });

  test('reportTransactionsProvider tetap mengecualikan void', () async {
    final spy = _spyService();
    final container = ProviderContainer(
      overrides: [transactionServiceProvider.overrideWithValue(spy.service)],
    );
    addTearDown(container.dispose);

    await container.read(reportTransactionsProvider.future);

    expect(spy.requests, isNotEmpty);
    for (final request in spy.requests) {
      expect(_statusQuery(request), 'eq.completed');
    }
  });
}
