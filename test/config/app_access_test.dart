import 'package:flutter_test/flutter_test.dart';

import 'package:etoong/config/app_access.dart';

void main() {
  group('redirectForAccess', () {
    test('anonymous deep link cannot enter private route', () {
      expect(
        redirectForAccess(access: AppAccessState.anonymous, location: '/pos'),
        '/onboarding',
      );
    });

    test('unverified account is held at email verification', () {
      expect(
        redirectForAccess(
          access: AppAccessState.emailUnverified,
          location: '/pos',
          email: 'owner@example.com',
        ),
        '/verify-email?email=owner%40example.com',
      );
    });

    test('partial setup resumes at the exact server step', () {
      expect(
        redirectForAccess(
          access: AppAccessState.needsBusinessType,
          location: '/dashboard',
        ),
        '/business-type',
      );
      expect(
        redirectForAccess(
          access: AppAccessState.needsBusinessProfile,
          location: '/pos',
        ),
        '/business-profile',
      );
      expect(
        redirectForAccess(
          access: AppAccessState.needsInitialSync,
          location: '/settings',
        ),
        '/initial-setup',
      );
    });

    test('ready account can enter every private route', () {
      for (final route in [
        '/dashboard',
        '/pos',
        '/cart',
        '/products/create',
        '/reports',
        '/settings/tax',
        '/stock-opname/session-id',
      ]) {
        expect(
          redirectForAccess(access: AppAccessState.ready, location: route),
          isNull,
          reason: route,
        );
      }
    });

    test('account without PIN is held at set PIN', () {
      expect(
        redirectForAccess(access: AppAccessState.needsPin, location: '/dashboard'),
        '/set-pin',
      );
      expect(
        redirectForAccess(access: AppAccessState.needsPin, location: '/pos'),
        '/set-pin',
      );
      expect(
        redirectForAccess(access: AppAccessState.needsPin, location: '/set-pin'),
        isNull,
      );
      expect(
        redirectForAccess(access: AppAccessState.ready, location: '/set-pin'),
        '/dashboard',
      );
    });

    test('ready account leaves transient auth loading route', () {
      expect(
        redirectForAccess(
          access: AppAccessState.ready,
          location: '/auth-loading',
        ),
        '/dashboard',
      );
      expect(
        redirectForAccess(
          access: AppAccessState.ready,
          location: '/access-error',
        ),
        '/dashboard',
      );
    });
  });
}
