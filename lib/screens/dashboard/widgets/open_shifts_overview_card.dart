import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../features/cash_shift/models/open_shift_overview.dart';
import '../../../features/cash_shift/providers/cash_shift_providers.dart';
import '../../../features/cash_shift/widgets/cash_register_actions.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/date_format.dart';
import '../../../utils/date_range.dart';

class OpenShiftsOverviewCard extends ConsumerStatefulWidget {
  const OpenShiftsOverviewCard({super.key});

  @override
  ConsumerState<OpenShiftsOverviewCard> createState() =>
      _OpenShiftsOverviewCardState();
}

class _OpenShiftsOverviewCardState
    extends ConsumerState<OpenShiftsOverviewCard> {
  bool _acting = false;

  Future<void> _act(
    OpenShiftOverview row,
    OpenShiftsScope scope,
    bool isActive,
  ) async {
    final activeStore = ref.read(profileProvider).asData?.value?.storeId;
    if (_acting ||
        activeStore == null ||
        (activeStore == row.storeId) != isActive ||
        (!isActive && scope.deviceStoreId != null) ||
        ref.read(isOfflineProvider) ||
        !ref.read(canProvider(Perm.shiftClose)) ||
        ref.read(openShiftsScopeProvider) != scope) {
      return;
    }
    setState(() => _acting = true);
    try {
      if (!isActive) {
        final error = await ref
            .read(branchesProvider.notifier)
            .switchBranch(row.storeId);
        if (error != null && mounted) _message(error);
        return;
      }
      final shift = await ref
          .read(cashShiftRepositoryProvider)
          .fetchSummary(row.shiftId);
      if (!mounted ||
          ref.read(openShiftsScopeProvider) != scope ||
          ref.read(profileProvider).asData?.value?.storeId != row.storeId ||
          !ref.read(canProvider(Perm.shiftClose)) ||
          ref.read(isOfflineProvider)) {
        return;
      }
      if (!shift.isOpen || shift.storeId != row.storeId) {
        _message('Kasir sudah ditutup.');
        ref.invalidate(openShiftsOverviewProvider(scope));
        return;
      }
      await showCloseCashier(context, shift);
    } catch (error) {
      if (!mounted) return;
      _message(userMessage(error));
      ref.invalidate(openShiftsOverviewProvider(scope));
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final scope = ref.watch(openShiftsScopeProvider);
    if (scope == null) return const SizedBox.shrink();
    final query = openShiftsOverviewProvider(scope);
    final result = ref.watch(query);
    final disconnected = ref.watch(isOfflineProvider);
    final networkError = result.hasError && isNetworkError(result.error!);
    final offline = disconnected || networkError;
    final rows = result.hasError && !networkError
        ? const <OpenShiftOverview>[]
        : result.value ?? const <OpenShiftOverview>[];
    final retryStyle = TextButton.styleFrom(minimumSize: const Size(48, 48));

    if (rows.isEmpty) {
      if (offline || result.hasError) {
        return Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              offline
                  ? 'Sambungkan internet untuk melihat laci terbuka.'
                  : 'Daftar laci gagal dimuat.',
            ),
            if (!disconnected)
              TextButton(
                style: retryStyle,
                onPressed: () => ref.invalidate(query),
                child: const Text('Coba lagi'),
              ),
          ],
        );
      }
      return result.isLoading
          ? const LinearProgressIndicator(semanticsLabel: 'Memuat laci terbuka')
          : const SizedBox.shrink();
    }

    final activeStoreId = ref.watch(profileProvider).asData?.value?.storeId;
    final canClose = ref.watch(canProvider(Perm.shiftClose));
    final byStore = <String, List<OpenShiftOverview>>{};
    for (final row in rows) {
      byStore.putIfAbsent(row.storeId, () => []).add(row);
    }
    final groups = [
      ...byStore.values.where((group) => group.any((row) => row.isStale)),
      ...byStore.values.where((group) => group.every((row) => !row.isStale)),
    ].map(
      (group) => [
        ...group.where((row) => row.isStale),
        ...group.where((row) => !row.isStale),
      ],
    );
    final theme = Theme.of(context);
    return SizedBox(
      width: double.infinity,
      child: Card(
        margin: const EdgeInsets.only(bottom: 16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Laci terbuka', style: theme.textTheme.titleMedium),
              if (offline) const Text('Offline. Menampilkan data terakhir.'),
              if (result.isLoading && !offline)
                const LinearProgressIndicator(
                  semanticsLabel: 'Memuat laci terbuka',
                ),
              if (result.hasError && !disconnected)
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    const Text('Daftar laci gagal diperbarui.'),
                    TextButton(
                      style: retryStyle,
                      onPressed: () => ref.invalidate(query),
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              for (final group in groups) ...[
                const SizedBox(height: 12),
                Text(group.first.storeName, style: theme.textTheme.titleSmall),
                for (final row in group)
                  _buildRow(
                    theme,
                    row,
                    scope,
                    isActive: activeStoreId == row.storeId,
                    canAct:
                        canClose &&
                        activeStoreId != null &&
                        !offline &&
                        !result.hasError &&
                        (activeStoreId == row.storeId ||
                            scope.deviceStoreId == null),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(
    ThemeData theme,
    OpenShiftOverview row,
    OpenShiftsScope scope, {
    required bool isActive,
    required bool canAct,
  }) {
    final colors = theme.colorScheme;
    final foreground = row.isStale ? colors.onErrorContainer : colors.onSurface;
    final openedAt = AppDateFormat.dateTimeShortId.format(
      DateRange.toJakarta(row.openedAt),
    );
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: row.isStale ? colors.errorContainer : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            row.registerName,
            style: theme.textTheme.titleSmall?.copyWith(color: foreground),
          ),
          Text(
            'Pembuka: ${row.openerName ?? 'Tidak tercatat'}',
            style: TextStyle(color: foreground),
          ),
          Text('$openedAt WIB', style: TextStyle(color: foreground)),
          if (row.isStale)
            Text(
              'Dibuka sebelum hari ini',
              style: theme.textTheme.labelLarge?.copyWith(
                color: colors.onErrorContainer,
              ),
            ),
          if (canAct)
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: _acting ? null : () => _act(row, scope, isActive),
              child: Text(isActive ? 'Tutup Kasir' : 'Buka cabang ini'),
            ),
        ],
      ),
    );
  }
}
