import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:etoong/providers/auth_epoch_provider.dart';
import 'package:etoong/providers/report_provider.dart';
import 'package:etoong/providers/transaction_provider.dart';

/// Membuktikan mekanisme pengganti `_invalidateAllData()`: provider yang
/// menonton `authEpochProvider` benar-benar dibangun ulang (state kembali ke
/// default) saat generasi akun naik — yaitu saat login/mendaftar/logout.
void main() {
  group('authEpochProvider', () {
    test('nilai awal 0 dan naik satu setiap bump', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(authEpochProvider), 0);
      container.read(authEpochProvider.notifier).bump();
      expect(container.read(authEpochProvider), 1);
      container.read(authEpochProvider.notifier).bump();
      expect(container.read(authEpochProvider), 2);
    });

    test('provider turunan dibangun ulang setiap generasi naik', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      var buildCount = 0;
      final probe = Provider<int>((ref) {
        buildCount++;
        return ref.watch(authEpochProvider);
      });

      expect(container.read(probe), 0);
      expect(buildCount, 1);

      container.read(authEpochProvider.notifier).bump();

      expect(container.read(probe), 1);
      expect(buildCount, 2, reason: 'provider harus benar-benar rebuild');
    });

    test('filter transaksi kembali ke default setelah generasi naik', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container
          .read(transactionFilterProvider.notifier)
          .update(
            const TransactionFilterState(paymentMethod: 'tunai'),
          );
      expect(
        container.read(transactionFilterProvider).paymentMethod,
        'tunai',
      );

      container.read(authEpochProvider.notifier).bump();

      final reset = container.read(transactionFilterProvider);
      expect(reset.paymentMethod, isNull);
      expect(reset.startDate, isNull);
      expect(reset.endDate, isNull);
    });

    test('filter laporan kembali ke default setelah generasi naik', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final initial = container.read(reportFilterProvider);
      container
          .read(reportFilterProvider.notifier)
          .update(initial.copyWith(period: ReportPeriod.custom));

      expect(container.read(reportFilterProvider).period, ReportPeriod.custom);

      container.read(authEpochProvider.notifier).bump();

      expect(
        container.read(reportFilterProvider).period,
        initial.period,
        reason: 'filter tidak boleh terbawa ke akun berikutnya',
      );
    });
  });
}