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

  /// Melempar galat RPC apa adanya supaya layar dapat menampilkan pesan
  /// tanpa mengosongkan isian; state hanya diganti setelah simpan berhasil.
  Future<BusinessOnboarding> saveBusinessInfo({
    required String ownerName,
    required String businessName,
    required String businessType,
    String? province,
    String? city,
    String? address,
    String? phone,
  }) async {
    final result = await ref
        .read(businessOnboardingRepositoryProvider)
        .saveBusinessInfo(
          ownerName: ownerName,
          businessName: businessName,
          businessType: businessType,
          province: province,
          city: city,
          address: address,
          phone: phone,
        );
    state = AsyncData(result);
    return result;
  }

  Future<BusinessOnboarding> saveInitialSettings({
    required bool inventoryEnabled,
    required bool taxEnabled,
    double? taxRate,
  }) async {
    final result = await ref
        .read(businessOnboardingRepositoryProvider)
        .saveInitialSettings(
          inventoryEnabled: inventoryEnabled,
          taxEnabled: taxEnabled,
          taxRate: taxRate,
        );
    state = AsyncData(result);
    return result;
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