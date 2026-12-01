import 'package:etoong/config/app_navigation.dart';
import 'package:etoong/config/permissions.dart';
import 'package:etoong/models/branch.dart';
import 'package:etoong/models/store_member.dart';
import 'package:etoong/providers/workspace_provider.dart';
import 'package:flutter_test/flutter_test.dart';

StoreAccess accessFor(String role) =>
    StoreAccess(role: role, permissions: Perm.rolePermissions[role]!.toSet());

const managedBranch = Branch(
  id: 'store-a',
  organizationId: 'organization-a',
  organizationName: 'Usaha A',
  name: 'Cabang A',
  inventoryEnabled: true,
  isActive: true,
  role: StoreRole.owner,
  isCurrent: true,
  canManage: true,
);

const memberBranches = [
  Branch(
    id: 'store-a',
    organizationId: 'organization-a',
    organizationName: 'Usaha A',
    name: 'Cabang A',
    inventoryEnabled: true,
    isActive: true,
    role: StoreRole.warehouse,
    isCurrent: true,
    canManage: false,
  ),
  Branch(
    id: 'store-b',
    organizationId: 'organization-a',
    organizationName: 'Usaha A',
    name: 'Cabang B',
    inventoryEnabled: true,
    isActive: true,
    role: StoreRole.warehouse,
    isCurrent: false,
    canManage: false,
  ),
];

List<String> labelsFor(
  String role, {
  List<Branch> branches = const [managedBranch],
  bool rekapEnabled = true,
  bool attendanceEnabled = true,
  bool hasEmailMembers = true,
  OwnerWorkspace workspace = OwnerWorkspace.pusat,
}) {
  return visibleDestinations(
    NavigationContext(
      access: accessFor(role),
      branches: branches,
      isRekapKasEnabled: rekapEnabled,
      isAttendanceEnabled: attendanceEnabled,
      hasEmailMembers: hasEmailMembers,
      workspace: workspace,
    ),
  ).map((item) => item.destination.label).toList();
}

void main() {
  test('Akun Email is hidden when the store has no email members', () {
    expect(
      labelsFor(StoreRole.owner, hasEmailMembers: false),
      isNot(contains('Akun Email')),
    );
  });

  test('owner pusat destination order is complete (C3: Rekap Kas hanya outlet)', () {
    final labels = labelsFor(StoreRole.owner, workspace: OwnerWorkspace.pusat);
    expect(labels, isNot(contains('Rekap Kas')));
    expect(labels, [
      'Ringkasan Usaha',
      'Laporan',
      'Pengaturan',
      'Kategori Produk',
      'Cabang',
      'Karyawan',
      'Akun Email',
      'Perangkat',
      'Log Aktivitas',
      'Keluar Kasir',
    ]);
  });

  test('owner outlet destination order is complete', () {
    expect(labelsFor(StoreRole.owner, workspace: OwnerWorkspace.outlet), [
      'Ringkasan Usaha',
      'Beranda',
      'Kasir',
      'Produk',
      'Pembelian',
      'Opname',
      'Mutasi',
      'Rekap Kas',
      'Absensi',
      'Laporan',
      'Pengaturan',
      'Log Aktivitas',
      'Riwayat Transaksi',
      'Keluar Kasir',
    ]);
  });

  test('manager destination order is complete', () {
    expect(labelsFor(StoreRole.manager), [
      'Beranda',
      'Kasir',
      'Produk',
      'Pembelian',
      'Opname',
      'Mutasi',
      'Rekap Kas',
      'Absensi',
      'Laporan',
      'Pengaturan',
      'Kategori Produk',
      'Cabang',
      'Akun Email',
      'Log Aktivitas',
      'Riwayat Transaksi',
      'Keluar Kasir',
    ]);
  });

  test('cashier sees only operational destinations', () {
    expect(
      labelsFor(
        StoreRole.cashier,
        branches: const [
          Branch(
            id: 'store-a',
            organizationId: 'organization-a',
            organizationName: 'Usaha A',
            name: 'Cabang A',
            inventoryEnabled: true,
            isActive: true,
            role: StoreRole.cashier,
            isCurrent: true,
            canManage: false,
          ),
        ],
      ),
      [
        'Beranda',
        'Kasir',
        'Produk',
        'Mutasi',
        'Rekap Kas',
        'Absensi',
        'Pengaturan',
        'Riwayat Transaksi',
        'Keluar Kasir',
      ],
    );
  });

  test('warehouse multi-branch member can switch branches', () {
    expect(labelsFor(StoreRole.warehouse, branches: memberBranches), [
      'Beranda',
      'Produk',
      'Pembelian',
      'Opname',
      'Mutasi',
      'Absensi',
      'Pengaturan',
      'Kategori Produk',
      'Cabang',
      'Keluar Kasir',
    ]);
  });

  test('staff single-branch member does not see branches', () {
    expect(
      labelsFor(
        StoreRole.staff,
        branches: const [
          Branch(
            id: 'store-a',
            organizationId: 'organization-a',
            organizationName: 'Usaha A',
            name: 'Cabang A',
            inventoryEnabled: true,
            isActive: true,
            role: StoreRole.staff,
            isCurrent: true,
            canManage: false,
          ),
        ],
      ),
      [
        'Beranda',
        'Produk',
        'Opname',
        'Mutasi',
        'Absensi',
        'Pengaturan',
        'Keluar Kasir',
      ],
    );
  });

  test('disabled feature remains visible but locked for eligible role', () {
    final items = visibleDestinations(
      NavigationContext(
        access: accessFor(StoreRole.cashier),
        branches: const [],
        isRekapKasEnabled: false,
        isAttendanceEnabled: false,
      ),
    );

    expect(
      items
          .where((item) => item.isLocked)
          .map((item) => item.destination.label),
      ['Rekap Kas', 'Absensi'],
    );
  });

  test('destination matching uses complete route patterns', () {
    final access = visibleDestinations(
      NavigationContext(
        access: accessFor(StoreRole.manager),
        branches: const [managedBranch],
        hasEmailMembers: true,
      ),
    ).singleWhere((item) => item.destination.label == 'Akun Email');

    expect(access.destination.matches(Uri.parse('/access')), isTrue);
    expect(access.destination.matches(Uri.parse('/access-error')), isFalse);
  });
}
