import 'dart:convert';

import 'package:etoong/services/transaction_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test(
    'ringkasan penjualan membawa void lintas hari tanpa menghitung ulang',
    () async {
      final requests = <int>[];
      final client = SupabaseClient(
        'https://example.test',
        'anon-uji',
        httpClient: MockClient((request) async {
          expect(request.url.path, '/rest/v1/rpc/get_daily_summaries');
          requests.add(jsonDecode(request.body)['p_days'] as int);
          return Response(
            jsonEncode([
              {
                'date': '2026-12-01',
                'total_income': -75000,
                'gross_total': -80000,
                'total_tax': -5000,
                'voided_count': 2,
                'voided_amount': 80000,
              },
              if (requests.last == 7)
                {'date': '2026-11-30', 'total_income': 75000},
            ]),
            200,
            request: request,
          );
        }),
      );
      addTearDown(client.dispose);
      final service = TransactionService(client: client);
      final today = await service.getTodayStats();
      final daily = await service.getDailySalesSummary();

      expect(requests, [1, 7]);
      expect(today, containsPair('total', -75000));
      expect(today, containsPair('voidedCount', 2));
      expect(today, containsPair('voidedAmount', 80000));
      expect(daily.first, containsPair('date', '2026-11-30'));
      expect(daily.first, containsPair('voidedCount', 0));
      expect(daily.last, containsPair('total', -75000));
      expect(daily.last, containsPair('voidedCount', 2));
      expect(daily.last, containsPair('voidedAmount', 80000));
    },
  );
}
