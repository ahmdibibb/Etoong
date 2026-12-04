import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../features/cash_shift/providers/cash_register_status_provider.dart';
import '../../../features/cash_shift/widgets/cash_register_actions.dart';
import '../../../models/transaction.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/transaction_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/hamburger_button.dart';
import 'dashboard_cash_register_status.dart';
import 'transaction_detail_sheet.dart';
import 'transaction_tile.dart';

/// Beranda khusus peran Kasir (K48):
/// - Status laci & aksi Buka/Tutup Kasir
/// - Penjualan saya hari ini & jumlah transaksi saya hari ini
/// - Daftar transaksi saya hari ini
class CashierDashboardView extends ConsumerWidget {
  const CashierDashboardView({super.key, required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registerStatus = ref.watch(cashRegisterStatusProvider);
    final todayStatsAsync = ref.watch(todayStatsProvider);
    final recentTxAsync = ref.watch(recentTransactionsProvider);
    final storeName = ref.watch(settingsProvider.select((s) => s.storeName));
    final userName =
        ref.watch(profileProvider).asData?.value?.fullName.trim() ?? '';
    final currentUserId = ref.watch(currentUserIdProvider);
    final offline = ref.watch(isOfflineProvider);
    final canSell = canWidget(ref, Perm.posSell);
    final canOpen = canWidget(ref, Perm.shiftOpen);
    final canClose = canWidget(ref, Perm.shiftClose);
    final isTablet = context.isTablet;

    final stats = todayStatsAsync.asData?.value;
    final mySalesToday = (stats?['total'] as num?)?.toInt();
    final voidedCount = (stats?['voidedCount'] as num?)?.toInt() ?? 0;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: onRefresh,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isTablet ? AppTheme.kMaxPageWidth : double.infinity,
              ),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  isTablet ? 24 : 16,
                  20,
                  isTablet ? 24 : 16,
                  32,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HeaderBar(
                      storeName: storeName,
                      userName: userName,
                      onRefresh: offline ? null : () => onRefresh(),
                    ),
                    const SizedBox(height: 16),
                    _RegisterStatusCard(
                      status: registerStatus,
                      offline: offline,
                      canSell: canSell,
                      canOpen: canOpen,
                      canClose: canClose,
                    ),
                    const SizedBox(height: 16),
                    _MySummaryRow(
                      todayStatsAsync: todayStatsAsync,
                      recentTxAsync: recentTxAsync,
                      currentUserId: currentUserId,
                      mySalesToday: mySalesToday,
                      voidedCount: voidedCount,
                    ),
                    const SizedBox(height: 16),
                    _MyTransactionsCard(
                      recentTxAsync: recentTxAsync,
                      currentUserId: currentUserId,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderBar extends StatelessWidget {
  const _HeaderBar({
    required this.storeName,
    required this.userName,
    required this.onRefresh,
  });

  final String storeName;
  final String userName;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      if (storeName.trim().isNotEmpty) storeName.trim(),
      if (userName.isNotEmpty) userName,
    ].join(' · ');

    return Row(
      children: [
        if (!context.isTablet) ...[
          const AppHamburgerButton(size: 48),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Beranda Kasir',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: context.isTablet ? 22 : 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Muat ulang',
          style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    );
  }
}

class _RegisterStatusCard extends ConsumerWidget {
  const _RegisterStatusCard({
    required this.status,
    required this.offline,
    required this.canSell,
    required this.canOpen,
    required this.canClose,
  });

  final CashRegisterStatus status;
  final bool offline;
  final bool canSell;
  final bool canOpen;
  final bool canClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canOpenNow = !offline && canOpen && status.needsOpening;
    final canCloseNow =
        !offline &&
        canClose &&
        status.shift != null &&
        (status.mode == CashRegisterMode.open ||
            status.mode == CashRegisterMode.openByOther);
    final canOpenPos = canSell && status.mode != CashRegisterMode.openByOther;

    final badgeColor = switch (status.mode) {
      CashRegisterMode.open => AppColors.successSurface,
      CashRegisterMode.openByOther => AppColors.warningSurface,
      _ => AppColors.surfaceLight,
    };
    final badgeTextColor = switch (status.mode) {
      CashRegisterMode.open => const Color(0xFF15803D),
      CashRegisterMode.openByOther => AppColors.onWarningSurface,
      _ => AppColors.textSecondary,
    };

    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.point_of_sale_outlined,
                    size: 20,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Status Laci',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  dashboardCashRegisterLabel(status),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: badgeTextColor,
                  ),
                ),
              ),
            ],
          ),
          if (status.register != null) ...[
            const SizedBox(height: 6),
            Text(
              'Laci aktif: ${status.register!.name}',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (canOpenPos)
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => GoRouter.maybeOf(context)?.go('/pos'),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.point_of_sale_rounded, size: 18),
                      SizedBox(width: 8),
                      Flexible(child: Text('Buka Kasir POS')),
                    ],
                  ),
                ),
              if (canOpenNow)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: () => showOpenCashier(context, ref),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_open_rounded, size: 18),
                      SizedBox(width: 8),
                      Flexible(child: Text('Buka Kasir')),
                    ],
                  ),
                ),
              if (canCloseNow)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: () => showCloseCashier(context, status.shift!),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 18),
                      SizedBox(width: 8),
                      Flexible(child: Text('Tutup Kasir')),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MySummaryRow extends StatelessWidget {
  const _MySummaryRow({
    required this.todayStatsAsync,
    required this.recentTxAsync,
    required this.currentUserId,
    required this.mySalesToday,
    required this.voidedCount,
  });

  final AsyncValue<Map<String, dynamic>> todayStatsAsync;
  final AsyncValue<List<Transaction>> recentTxAsync;
  final String? currentUserId;
  final int? mySalesToday;
  final int voidedCount;

  @override
  Widget build(BuildContext context) {
    final statsCount = (todayStatsAsync.asData?.value['count'] as num?)?.toInt();
    final txList = recentTxAsync.asData?.value;
    final filteredTxCount = txList == null
        ? null
        : _filterMine(txList, currentUserId).length;
    final myTxCount = statsCount ?? filteredTxCount;

    final salesCard = _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Penjualan saya hari ini',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            todayStatsAsync.hasError
                ? 'Tidak tersedia'
                : mySalesToday == null
                ? '—'
                : formatCurrency(mySalesToday!),
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            voidedCount > 0
                ? 'Penjualan bersih · $voidedCount void hari ini'
                : 'Penjualan bersih tanpa pajak',
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );

    final countCard = _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Transaksi saya hari ini',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            myTxCount == null ? '—' : '$myTxCount transaksi',
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Tercatat oleh akun Anda hari ini',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 560) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: salesCard),
              const SizedBox(width: 12),
              Expanded(child: countCard),
            ],
          );
        }
        return Column(
          children: [
            salesCard,
            const SizedBox(height: 12),
            countCard,
          ],
        );
      },
    );
  }
}

class _MyTransactionsCard extends StatelessWidget {
  const _MyTransactionsCard({
    required this.recentTxAsync,
    required this.currentUserId,
  });

  final AsyncValue<List<Transaction>> recentTxAsync;
  final String? currentUserId;

  @override
  Widget build(BuildContext context) {
    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Transaksi saya hari ini',
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () =>
                    GoRouter.maybeOf(context)?.push('/all-transactions'),
                child: const Text('Lihat semua'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          recentTxAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            error: (err, _) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                userMessage(err),
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
            data: (items) {
              final mine = _filterMine(items, currentUserId).take(8).toList();
              if (mine.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Belum ada transaksi saya hari ini.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                );
              }
              return Column(
                children: [
                  for (final tx in mine)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TransactionTile(
                        transaction: tx,
                        onTap: () => TransactionDetailSheet.show(context, tx),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

List<Transaction> _filterMine(List<Transaction> all, String? userId) {
  if (userId == null || userId.isEmpty) return all;
  return all.where((tx) => tx.cashierId == userId).toList(growable: false);
}
