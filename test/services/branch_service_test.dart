import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:etoong/services/branch_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

BranchService _service(
  Map<String, Object?> response, {
  required String rpc,
  required Map<String, Object?> params,
}) {
  final client = SupabaseClient(
    'https://example.supabase.co',
    'anon-key',
    httpClient: MockClient((request) async {
      expect(request.url.path, '/rest/v1/rpc/$rpc');
      expect(jsonDecode(request.body), params);
      return Response(
        jsonEncode(response),
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }),
  );
  addTearDown(client.dispose);
  return BranchService(client: client);
}

void main() {
  test('create_branch mengirim pengaturan dan mengembalikan cabang', () async {
    final service = _service(
      {
        'id': 'new',
        'name': 'Outlet Timur',
        'business_type': 'fnb_cafe',
        'inventory_enabled': true,
        'province': 'Jawa Barat',
        'city': 'Kota Bandung',
        'tax_enabled': true,
        'tax_rate': 10.25,
      },
      rpc: 'create_branch',
      params: {
        'p_name': 'Outlet Timur',
        'p_address': 'Jl. Cendana',
        'p_phone': '021123456',
        'p_business_type': 'fnb_cafe',
        'p_inventory_enabled': true,
        'p_province': 'Jawa Barat',
        'p_city': 'Kota Bandung',
        'p_tax_enabled': true,
        'p_tax_rate': 10.25,
      },
    );
    final created = await service.createBranch(
      name: 'Outlet Timur',
      address: 'Jl. Cendana',
      phone: '021123456',
      businessType: 'fnb_cafe',
      inventoryEnabled: true,
      province: 'Jawa Barat',
      city: 'Kota Bandung',
      taxEnabled: true,
      taxRate: 10.25,
    );
    expect(created.id, 'new');
    expect(created.name, 'Outlet Timur');
    expect(created.businessType, 'fnb_cafe');
    expect(created.inventoryEnabled, isTrue);
    expect(created.province, 'Jawa Barat');
    expect(created.city, 'Kota Bandung');
    expect(created.taxEnabled, isTrue);
    expect(created.taxRate, 10.25);
  });

  for (final (copied, replay) in [(4, false), (0, false), (0, true)]) {
    test(
      'copy_catalog membedakan $copied salinan dan replay $replay',
      () async {
        final service = _service(
          {'ok': true, 'copied': copied, 'already_copied': replay},
          rpc: 'copy_catalog',
          params: {'p_from_store': 'source', 'p_to_store': 'new'},
        );
        expect(await service.copyCatalog('source', 'new'), (
          copied: copied,
          alreadyCopied: replay,
        ));
      },
    );
  }

  test('updateOrganizationProfile memanggil RPC update_organization_profile', () async {
    final service = _service(
      {'id': 'org-1', 'name': 'Kopi Baru'},
      rpc: 'update_organization_profile',
      params: {'p_organization_id': 'org-1', 'p_name': 'Kopi Baru'},
    );
    expect(
      await service.updateOrganizationProfile(
        organizationId: 'org-1',
        name: 'Kopi Baru',
      ),
      'Kopi Baru',
    );
  });

  test('setBranchActive memanggil RPC set_branch_active', () async {
    final service = _service(
      {'id': 'store-b', 'name': 'Outlet B', 'is_active': false},
      rpc: 'set_branch_active',
      params: {'p_store_id': 'store-b', 'p_is_active': false},
    );
    await service.setBranchActive(branchId: 'store-b', isActive: false);
  });

  test('galat wizard singkat dan tidak meneruskan detail teknis', () {
    expect(
      branchWizardErrorMessage(
        const PostgrestException(code: '42501', message: 'denied'),
      ),
      'Hanya Pemilik yang bisa melakukan ini.',
    );
    expect(
      branchWizardErrorMessage(
        const PostgrestException(
          code: '23514',
          message: 'Katalog cabang tujuan sudah berisi produk',
        ),
      ),
      'Katalog tujuan sudah berisi produk.',
    );
    expect(
      branchWizardErrorMessage(const SocketException('offline')),
      'Tidak ada koneksi.',
    );
    expect(
      branchWizardErrorMessage(TimeoutException('timeout')),
      'Koneksi habis waktu.',
    );
    expect(
      branchWizardErrorMessage(StateError('private technical detail')),
      'Terjadi kesalahan. Coba lagi.',
    );
  });

  test('updateBranch mengirim p_province, p_city, dan p_set_region', () async {
    final service = _service(
      {'id': 'store-1', 'name': 'Cabang Barat'},
      rpc: 'update_branch_profile',
      params: {
        'p_store_id': 'store-1',
        'p_name': 'Cabang Barat',
        'p_address': 'Jl. Sudirman 10',
        'p_phone': '08123',
        'p_business_type': 'fnb_cafe',
        'p_inventory_enabled': true,
        'p_province': 'Jawa Barat',
        'p_city': 'Kota Bandung',
        'p_set_region': true,
      },
    );
    await service.updateBranch(
      branchId: 'store-1',
      name: 'Cabang Barat',
      address: 'Jl. Sudirman 10',
      phone: '08123',
      businessType: 'fnb_cafe',
      inventoryEnabled: true,
      province: 'Jawa Barat',
      city: 'Kota Bandung',
      setRegion: true,
    );
  });
}
