import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:etoong/models/profile.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/saved_order_provider.dart';

Map<String, dynamic> _orderJson(String id) => {
  'id': id,
  'tableName': id,
  'items': <Map<String, dynamic>>[],
  'status': 'held',
  'version': 1,
  'createdAt': '2026-11-04T08:00:00.000Z',
  'updatedAt': '2026-11-04T08:00:00.000Z',
};

void main() {
  test(
    'cache saved order hanya dibaca dari scope akun dan toko aktif',
    () async {
      SharedPreferences.setMockInitialValues({
        'saved_orders': jsonEncode([_orderJson('legacy-global')]),
        'u_user-a_saved_orders': jsonEncode([_orderJson('legacy-user')]),
        'u_user-a_s_store-a_saved_orders': jsonEncode([
          _orderJson('store-a-order'),
        ]),
        'u_user-a_s_store-b_saved_orders': jsonEncode([
          _orderJson('store-b-order'),
        ]),
      });

      final container = ProviderContainer(
        overrides: [
          currentUserIdProvider.overrideWithValue('user-a'),
          profileProvider.overrideWith(
            (ref) async => Profile(
              id: 'user-a',
              fullName: 'Kasir A',
              email: 'a@example.com',
              storeId: 'store-a',
              createdAt: DateTime(2026, 1, 1),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(profileProvider.future);
      container.read(savedOrdersProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final orders = container.read(savedOrdersProvider);
      expect(orders.map((order) => order.id), ['store-a-order']);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('saved_orders'), isFalse);
      expect(prefs.containsKey('u_user-a_saved_orders'), isFalse);
      expect(prefs.containsKey('u_user-a_s_store-b_saved_orders'), isTrue);
    },
  );
}
