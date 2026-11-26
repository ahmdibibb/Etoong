import 'dart:convert';

import 'package:etoong/features/rekap_kas/repositories/rekap_kas_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  for (final source in ['drawer', 'non_drawer']) {
    test('pengeluaran $source mengirim ID laci perangkat ke RPC', () async {
      final requests = <Request>[];
      final client = SupabaseClient(
        'https://example.invalid',
        'anon-uji',
        httpClient: MockClient((request) async {
          requests.add(request);
          return Response(
            '{"id":"pengeluaran-uji"}',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );
      addTearDown(client.dispose);
      await RekapKasRepository(client: client).addExpense(
        registerId: 'laci-perangkat',
        categoryId: 'kategori-uji',
        amount: 25000,
        fundSource: source,
        idempotencyKey: 'pengeluaran-uji',
      );
      expect(requests.single.url.path, '/rest/v1/rpc/record_expense_v1');
      final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
      expect(body['p_register_id'], 'laci-perangkat');
      expect(body['p_fund_source'], source);
    });
  }
}
