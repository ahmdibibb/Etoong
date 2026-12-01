import 'permissions.dart';

enum RouteAccessDecision {
  allowed,
  denied,
  featureDisabled,
  branchContextRequired,
  notManaged,
}

enum AppFeature { rekapKas, attendance }

class RoutePattern {
  const RoutePattern(this.value);

  final String value;

  List<String> get _segments => _pathSegments(value);

  int get specificity {
    final segments = _segments;
    final literalCount = segments
        .where((segment) => !segment.startsWith(':'))
        .length;
    return literalCount * 100 + segments.length;
  }

  bool matches(Uri uri) {
    final expected = _segments;
    final actual = _pathSegments(uri.path);
    if (expected.length != actual.length) return false;

    for (var index = 0; index < expected.length; index++) {
      final segment = expected[index];
      if (segment.startsWith(':')) {
        if (actual[index].isEmpty) return false;
        continue;
      }
      if (segment != actual[index]) return false;
    }
    return true;
  }

  static List<String> _pathSegments(String path) {
    return path.split('/').where((segment) => segment.isNotEmpty).toList();
  }
}

class RouteAccessRule {
  const RouteAccessRule({
    required this.pattern,
    this.roles = const {},
    this.anyOf = const {},
    this.allOf = const {},
    this.feature,
    this.requiresBranchContext = false,
  });

  final RoutePattern pattern;
  final Set<String> roles;
  final Set<String> anyOf;
  final Set<String> allOf;
  final AppFeature? feature;
  final bool requiresBranchContext;
}

class RouteAccessPolicy {
  RouteAccessPolicy(Iterable<RouteAccessRule> rules)
    : _rules = List.unmodifiable(rules);

  final List<RouteAccessRule> _rules;

  RouteAccessRule? ruleFor(Uri uri) {
    RouteAccessRule? best;
    for (final rule in _rules) {
      if (!rule.pattern.matches(uri)) continue;
      if (best == null || rule.pattern.specificity > best.pattern.specificity) {
        best = rule;
      }
    }
    return best;
  }

  RouteAccessDecision evaluate({
    required Uri uri,
    required Set<String> permissions,
    String? role,
    bool isRekapKasEnabled = true,
    bool isAttendanceEnabled = true,
    bool? canAccessBranches,
  }) {
    final rule = ruleFor(uri);
    if (rule == null) return RouteAccessDecision.notManaged;

    if (rule.roles.isNotEmpty && !rule.roles.contains(role)) {
      return RouteAccessDecision.denied;
    }

    final hasAny =
        rule.anyOf.isEmpty ||
        rule.anyOf.any((permission) => permissions.contains(permission));
    final hasAll = rule.allOf.every(permissions.contains);
    if (!hasAny || !hasAll) return RouteAccessDecision.denied;

    if (rule.feature == AppFeature.rekapKas && !isRekapKasEnabled) {
      return RouteAccessDecision.featureDisabled;
    }
    if (rule.feature == AppFeature.attendance && !isAttendanceEnabled) {
      return RouteAccessDecision.featureDisabled;
    }

    if (rule.requiresBranchContext) {
      if (canAccessBranches == null) {
        return RouteAccessDecision.branchContextRequired;
      }
      return canAccessBranches
          ? RouteAccessDecision.allowed
          : RouteAccessDecision.denied;
    }

    return RouteAccessDecision.allowed;
  }
}

const _rekapKasAnyOf = {Perm.reportsView, Perm.expensesRecord};
const _purchasingAnyOf = {Perm.purchasingManage, Perm.purchasingReceive};
const productCategoriesRoute = '/products/categories';

final defaultRouteAccessPolicy = RouteAccessPolicy(const [
  RouteAccessRule(pattern: RoutePattern('/home')),
  RouteAccessRule(
    pattern: RoutePattern('/business'),
    roles: {StoreRole.owner},
    anyOf: {Perm.reportsView},
  ),
  RouteAccessRule(pattern: RoutePattern('/dashboard')),
  RouteAccessRule(pattern: RoutePattern('/pos'), anyOf: {Perm.posSell}),
  RouteAccessRule(pattern: RoutePattern('/cart'), anyOf: {Perm.posSell}),
  RouteAccessRule(pattern: RoutePattern('/products')),
  RouteAccessRule(
    pattern: RoutePattern('/products/create'),
    anyOf: {Perm.productsManage},
  ),
  RouteAccessRule(
    pattern: RoutePattern('/products/edit/:id'),
    anyOf: {Perm.productsManage},
  ),
  RouteAccessRule(
    pattern: RoutePattern(productCategoriesRoute),
    anyOf: {Perm.productsManage},
  ),
  RouteAccessRule(
    pattern: RoutePattern('/all-transactions'),
    anyOf: {Perm.reportsView, Perm.posSell},
  ),
  RouteAccessRule(
    pattern: RoutePattern('/rekap-kas'),
    anyOf: _rekapKasAnyOf,
    feature: AppFeature.rekapKas,
  ),
  RouteAccessRule(
    pattern: RoutePattern('/rekap-kas/tambah'),
    anyOf: {Perm.expensesRecord},
    feature: AppFeature.rekapKas,
  ),
  RouteAccessRule(
    pattern: RoutePattern('/rekap-kas/riwayat'),
    anyOf: {Perm.reportsView},
    feature: AppFeature.rekapKas,
  ),
  RouteAccessRule(
    pattern: RoutePattern('/rekap-kas/kategori'),
    anyOf: {Perm.expensesManage},
    feature: AppFeature.rekapKas,
  ),
  RouteAccessRule(
    pattern: RoutePattern('/absensi'),
    anyOf: {Perm.attendanceView},
    feature: AppFeature.attendance,
  ),
  RouteAccessRule(
    pattern: RoutePattern('/absensi/rekap'),
    anyOf: {Perm.attendanceReport},
    feature: AppFeature.attendance,
  ),
  RouteAccessRule(
    pattern: RoutePattern('/stock-opname'),
    anyOf: {Perm.opnameCount},
  ),
  RouteAccessRule(
    pattern: RoutePattern('/stock-opname/:id/review'),
    anyOf: {Perm.opnameReview},
  ),
  RouteAccessRule(
    pattern: RoutePattern('/stock-opname/:id'),
    anyOf: {Perm.opnameCount},
  ),
  RouteAccessRule(
    pattern: RoutePattern('/purchasing/create'),
    anyOf: {Perm.purchasingManage},
  ),
  RouteAccessRule(
    pattern: RoutePattern('/purchasing/:id/edit'),
    anyOf: {Perm.purchasingManage},
  ),
  RouteAccessRule(
    pattern: RoutePattern('/purchasing/:id'),
    anyOf: _purchasingAnyOf,
  ),
  RouteAccessRule(
    pattern: RoutePattern('/purchasing'),
    anyOf: _purchasingAnyOf,
  ),
  RouteAccessRule(
    pattern: RoutePattern('/inventory'),
    anyOf: {Perm.inventoryView},
  ),
  RouteAccessRule(pattern: RoutePattern('/access'), anyOf: {Perm.staffManage}),
  RouteAccessRule(
    pattern: RoutePattern('/branches'),
    requiresBranchContext: true,
  ),
  RouteAccessRule(
    pattern: RoutePattern('/activity-log'),
    anyOf: {Perm.reportsView},
  ),
  RouteAccessRule(pattern: RoutePattern('/reports'), anyOf: {Perm.reportsView}),
  RouteAccessRule(pattern: RoutePattern('/settings')),
  RouteAccessRule(
    pattern: RoutePattern('/settings/karyawan'),
    anyOf: {Perm.staffManage},
  ),
  RouteAccessRule(
    pattern: RoutePattern('/settings/perangkat'),
    anyOf: {Perm.storeSettings},
  ),
  RouteAccessRule(
    pattern: RoutePattern('/settings/this-device'),
    anyOf: {Perm.posSell, Perm.shiftManage},
  ),
  RouteAccessRule(
    pattern: RoutePattern('/settings/tax'),
    anyOf: {Perm.storeTax},
  ),
  RouteAccessRule(
    pattern: RoutePattern('/settings/receipt'),
    anyOf: {Perm.posSell},
  ),
  RouteAccessRule(
    pattern: RoutePattern('/settings/registers'),
    anyOf: {Perm.shiftManage},
  ),
]);
