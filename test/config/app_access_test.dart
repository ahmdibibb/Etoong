import 'package:flutter_test/flutter_test.dart';

import 'package:etoong/config/app_access.dart';

void main() {
  group('redirectForAccess', () {
    test('anonymous deep link cannot enter private route', () {
      expect(
        redirectForAccess(access: AppAccessState.anonymous, location: '/pos'),
        '/login',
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

    test(
      'registered device defaults to name login and allows email fallback',
      () {
        for (final (location, target) in [
          ('/pos', '/device-login'),
          ('/auth-loading', '/device-login'),
          ('/device-login', null),
          ('/login', null),
        ]) {
          expect(
            redirectForAccess(
              access: AppAccessState.needsDeviceLogin,
              location: location,
            ),
            target,
          );
        }
      },
    );

    test('temporary PIN blocks private routes until it is changed', () {
      expect(
        redirectForAccess(
          access: AppAccessState.needsPinChange,
          location: '/pos',
        ),
        '/change-pin',
      );
      expect(
        redirectForAccess(
          access: AppAccessState.needsPinChange,
          location: '/change-pin',
        ),
        isNull,
      );
      expect(
        redirectForAccess(
          access: AppAccessState.ready,
          location: '/change-pin',
        ),
        '/home',
      );
    });

    test('partial setup resumes at the exact server step', () {
      expect(
        redirectForAccess(
          access: AppAccessState.needsBusinessType,
          location: '/dashboard',
        ),
        '/business-profile',
      );
      expect(
        redirectForAccess(
          access: AppAccessState.needsBusinessType,
          location: '/business-type',
        ),
        '/business-profile',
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
      for (final location in ['/initial-setup', '/setup-progress']) {
        expect(
          redirectForAccess(
            access: AppAccessState.needsInitialSync,
            location: location,
          ),
          isNull,
          reason: location,
        );
      }
    });

    test('akun lama atau perangkat baru diarahkan ke persiapan perangkat, '
        'bukan ke layar 2/2 onboarding', () {
      // Onboarding toko sudah selesai di server; hanya perangkat ini yang
      // belum mengunduh data. Layar pengaturan awal akan ditolak server.
      expect(
        redirectForAccess(
          access: AppAccessState.needsDeviceSync,
          location: '/dashboard',
        ),
        '/setup-progress',
      );
      expect(
        redirectForAccess(
          access: AppAccessState.needsDeviceSync,
          location: '/initial-setup',
        ),
        '/setup-progress',
      );
      for (final location in ['/setup-progress', '/setup-complete']) {
        expect(
          redirectForAccess(
            access: AppAccessState.needsDeviceSync,
            location: location,
          ),
          isNull,
          reason: location,
        );
      }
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
        redirectForAccess(
          access: AppAccessState.needsPin,
          location: '/dashboard',
        ),
        '/set-pin',
      );
      expect(
        redirectForAccess(access: AppAccessState.needsPin, location: '/pos'),
        '/set-pin',
      );
      expect(
        redirectForAccess(
          access: AppAccessState.needsPin,
          location: '/set-pin',
        ),
        isNull,
      );
      expect(
        redirectForAccess(access: AppAccessState.ready, location: '/set-pin'),
        '/home',
      );
    });

    test('undangan sambung perangkat menahan rute lain di layar sambung', () {
      for (final location in ['/dashboard', '/pos', '/setup-complete']) {
        expect(
          redirectForAccess(
            access: AppAccessState.needsDeviceConnect,
            location: location,
          ),
          '/device-connect',
          reason: location,
        );
      }
      expect(
        redirectForAccess(
          access: AppAccessState.needsDeviceConnect,
          location: '/device-connect',
        ),
        isNull,
      );
    });

    test('ready account leaves transient auth loading route', () {
      expect(
        redirectForAccess(
          access: AppAccessState.ready,
          location: '/auth-loading',
        ),
        '/home',
      );
      expect(
        redirectForAccess(
          access: AppAccessState.ready,
          location: '/access-error',
        ),
        '/home',
      );
    });

    test('ready account resolves login and setup through the role entry', () {
      for (final route in [
        '/login',
        '/device-login',
        '/verify-email?email=a%40example.test',
        '/setup-progress',
      ]) {
        expect(
          redirectForAccess(access: AppAccessState.ready, location: route),
          '/home',
          reason: route,
        );
      }
      expect(
        redirectForAccess(
          access: AppAccessState.ready,
          location: '/setup-complete',
        ),
        isNull,
      );
    });
  });
}
