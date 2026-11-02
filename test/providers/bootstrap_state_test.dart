import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:etoong/features/business_onboarding/providers/bootstrap_provider.dart';
import 'package:etoong/features/business_onboarding/services/bootstrap_service.dart';

void main() {
  test('bootstrap progress is derived from completed real tasks', () {
    const state = BootstrapState(
      tasks: [
        BootstrapTaskState(
          id: 'profile',
          label: 'Profil',
          status: BootstrapTaskStatus.complete,
        ),
        BootstrapTaskState(id: 'store', label: 'Toko'),
      ],
    );
    expect(state.progress, 0.5);
  });

  test('failed bootstrap task is reported for targeted retry', () {
    const state = BootstrapState(
      tasks: [
        BootstrapTaskState(
          id: 'profile',
          label: 'Profil',
          status: BootstrapTaskStatus.complete,
        ),
        BootstrapTaskState(
          id: 'store',
          label: 'Toko',
          status: BootstrapTaskStatus.failed,
          error: 'offline',
        ),
      ],
    );
    expect(state.hasFailure, isTrue);
    expect(state.progress, 0.5);
  });

  test('bootstrap readiness uses completion markers without cached PII', () async {
    SharedPreferences.setMockInitialValues({
      'bootstrap_v1.user_store.profile': '{"email":"owner@example.com"}',
      'bootstrap_v1.user_store.store': '{"phone":"08123456789"}',
      'bootstrap_v1.user_store.profile.complete': true,
      'bootstrap_v1.user_store.store.complete': true,
    });
    final service = BootstrapService();

    await service.markReady('user', 'store');

    final prefs = await SharedPreferences.getInstance();
    expect(await service.isReady('user', 'store'), isTrue);
    expect(prefs.getKeys(), {
      'bootstrap_v1.user_store.profile.complete',
      'bootstrap_v1.user_store.store.complete',
      'bootstrap_v1.user_store.ready',
    });
  });
}
