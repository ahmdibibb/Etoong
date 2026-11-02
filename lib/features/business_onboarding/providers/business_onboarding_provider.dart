import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/auth_provider.dart';
import '../models/business_onboarding.dart';
import '../repositories/business_onboarding_repository.dart';

final businessOnboardingRepositoryProvider =
    Provider<BusinessOnboardingRepository>(
      (ref) => BusinessOnboardingRepository(),
    );

class BusinessOnboardingNotifier extends AsyncNotifier<BusinessOnboarding?> {
  @override
  Future<BusinessOnboarding?> build() async {
    ref.watch(authEpochProvider);
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) return null;
    return ref.read(businessOnboardingRepositoryProvider).fetch();
  }

  Future<bool> saveBusinessType(String value) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref
          .read(businessOnboardingRepositoryProvider)
          .saveBusinessType(value),
    );
    return !state.hasError;
  }

  Future<bool> saveBusinessProfile({
    required String name,
    String? address,
    String? phone,
    String? yearsInBusiness,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref
          .read(businessOnboardingRepositoryProvider)
          .saveBusinessProfile(
            name: name,
            address: address,
            phone: phone,
            yearsInBusiness: yearsInBusiness,
          ),
    );
    return !state.hasError;
  }

  Future<bool> complete() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(businessOnboardingRepositoryProvider).complete(),
    );
    return !state.hasError;
  }
}

final businessOnboardingProvider =
    AsyncNotifierProvider<BusinessOnboardingNotifier, BusinessOnboarding?>(
      BusinessOnboardingNotifier.new,
    );
