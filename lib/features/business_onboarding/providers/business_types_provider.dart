import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/auth_epoch_provider.dart';
import '../models/business_type.dart';
import '../repositories/business_types_repository.dart';

final businessTypesRepositoryProvider = Provider<BusinessTypesRepository>(
  (ref) => BusinessTypesRepository(),
);

/// Satu sumber daftar jenis usaha: wizard, dialog cabang, dan Pengaturan.
final businessTypesProvider = FutureProvider<BusinessTypesCatalog>((ref) async {
  ref.watch(authEpochProvider);
  return ref.watch(businessTypesRepositoryProvider).fetchCatalog();
});

/// Default saklar stok dan layanan untuk toko aktif. Pemanggil memakai
/// `valueOrNull` supaya form tetap dapat dibuka saat RPC belum tersedia.
final storeSetupDefaultsProvider = FutureProvider<StoreSetupDefaults>((ref) {
  ref.watch(authEpochProvider);
  return ref.watch(businessTypesRepositoryProvider).fetchSetupDefaults();
});
