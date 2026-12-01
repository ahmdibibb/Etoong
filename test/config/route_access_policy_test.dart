import 'package:etoong/config/permissions.dart';
import 'package:etoong/config/route_access_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RoutePattern', () {
    test('matcher uses complete path segments', () {
      const pattern = RoutePattern('/access');

      expect(pattern.matches(Uri.parse('/access')), isTrue);
      expect(pattern.matches(Uri.parse('/access-error')), isFalse);
      expect(pattern.matches(Uri.parse('/access/old')), isFalse);
    });

    test('matcher normalizes query and trailing slash', () {
      const pattern = RoutePattern('/settings/registers');

      expect(
        pattern.matches(Uri.parse('/settings/registers?from=settings')),
        isTrue,
      );
      expect(pattern.matches(Uri.parse('/settings/registers/')), isTrue);
    });

    test('parameter consumes exactly one non-empty segment', () {
      const pattern = RoutePattern('/products/edit/:id');

      expect(pattern.matches(Uri.parse('/products/edit/product-1')), isTrue);
      expect(pattern.matches(Uri.parse('/products/edit')), isFalse);
      expect(pattern.matches(Uri.parse('/products/edit/a/extra')), isFalse);
    });

    test('most specific rule wins', () {
      final policy = RouteAccessPolicy([
        const RouteAccessRule(
          pattern: RoutePattern('/stock-opname/:id'),
          anyOf: {Perm.opnameCount},
        ),
        const RouteAccessRule(
          pattern: RoutePattern('/stock-opname/:id/review'),
          anyOf: {Perm.opnameReview},
        ),
      ]);

      final rule = policy.ruleFor(Uri.parse('/stock-opname/session-1/review'));

      expect(rule?.pattern.value, '/stock-opname/:id/review');
    });
  });

  group('route policy matrix', () {
    const all = <String>{
      StoreRole.owner,
      StoreRole.manager,
      StoreRole.cashier,
      StoreRole.warehouse,
      StoreRole.staff,
    };
    const ownerManager = <String>{StoreRole.owner, StoreRole.manager};
    const ownerManagerCashier = <String>{
      StoreRole.owner,
      StoreRole.manager,
      StoreRole.cashier,
    };
    const ownerManagerWarehouse = <String>{
      StoreRole.owner,
      StoreRole.manager,
      StoreRole.warehouse,
    };
    const ownerManagerWarehouseStaff = <String>{
      StoreRole.owner,
      StoreRole.manager,
      StoreRole.warehouse,
      StoreRole.staff,
    };

    const cases = <String, Set<String>>{
      '/business': {StoreRole.owner},
      '/dashboard': all,
      '/pos': ownerManagerCashier,
      '/cart': ownerManagerCashier,
      '/products': all,
      '/products/create': ownerManagerWarehouse,
      '/products/edit/product-1': ownerManagerWarehouse,
      '/products/categories': ownerManagerWarehouse,
      '/all-transactions': ownerManagerCashier,
      '/rekap-kas': ownerManagerCashier,
      '/rekap-kas/tambah': ownerManagerCashier,
      '/rekap-kas/riwayat': ownerManager,
      '/rekap-kas/kategori': ownerManager,
      '/absensi': all,
      '/absensi/rekap': ownerManager,
      '/stock-opname': ownerManagerWarehouseStaff,
      '/stock-opname/session-1': ownerManagerWarehouseStaff,
      '/stock-opname/session-1/review': ownerManagerWarehouse,
      '/purchasing': ownerManagerWarehouse,
      '/purchasing/create': ownerManagerWarehouse,
      '/purchasing/invoice-1/edit': ownerManagerWarehouse,
      '/purchasing/invoice-1': ownerManagerWarehouse,
      '/inventory': all,
      '/access': ownerManager,
      '/activity-log': ownerManager,
      '/reports': ownerManager,
      '/settings': all,
      '/settings/karyawan': ownerManager,
      '/settings/perangkat': {StoreRole.owner},
      '/settings/this-device': ownerManagerCashier,
      '/settings/tax': {StoreRole.owner},
      '/settings/receipt': ownerManagerCashier,
      '/settings/registers': ownerManager,
    };

    for (final entry in cases.entries) {
      for (final role in StoreRole.all) {
        test('${entry.key} $role follows the permission matrix', () {
          final decision = defaultRouteAccessPolicy.evaluate(
            uri: Uri.parse(entry.key),
            permissions: Perm.rolePermissions[role]!.toSet(),
            role: role,
          );

          expect(
            decision,
            entry.value.contains(role)
                ? RouteAccessDecision.allowed
                : RouteAccessDecision.denied,
          );
        });
      }
    }

    for (final role in StoreRole.all) {
      test('/branches $role requires branch context', () {
        final decision = defaultRouteAccessPolicy.evaluate(
          uri: Uri.parse('/branches'),
          permissions: Perm.rolePermissions[role]!.toSet(),
        );

        expect(decision, RouteAccessDecision.branchContextRequired);
      });
    }

    test('branch context allows and denies independently from role', () {
      final permissions = Perm.rolePermissions[StoreRole.warehouse]!.toSet();

      expect(
        defaultRouteAccessPolicy.evaluate(
          uri: Uri.parse('/branches'),
          permissions: permissions,
          canAccessBranches: true,
        ),
        RouteAccessDecision.allowed,
      );
      expect(
        defaultRouteAccessPolicy.evaluate(
          uri: Uri.parse('/branches'),
          permissions: permissions,
          canAccessBranches: false,
        ),
        RouteAccessDecision.denied,
      );
    });

    test('disabled feature is distinct from denied permission', () {
      final permissions = Perm.rolePermissions[StoreRole.cashier]!.toSet();

      expect(
        defaultRouteAccessPolicy.evaluate(
          uri: Uri.parse('/rekap-kas'),
          permissions: permissions,
          isRekapKasEnabled: false,
        ),
        RouteAccessDecision.featureDisabled,
      );
      expect(
        defaultRouteAccessPolicy.evaluate(
          uri: Uri.parse('/absensi'),
          permissions: permissions,
          isAttendanceEnabled: false,
        ),
        RouteAccessDecision.featureDisabled,
      );
    });

    test('auth and onboarding routes are not managed by permission policy', () {
      expect(
        defaultRouteAccessPolicy.evaluate(
          uri: Uri.parse('/login'),
          permissions: const {},
        ),
        RouteAccessDecision.notManaged,
      );
    });
  });
}
