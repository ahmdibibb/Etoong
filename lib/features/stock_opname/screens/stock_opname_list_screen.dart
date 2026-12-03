import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/stock_opname_provider.dart';
import '../../../models/stock_opname_session.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/date_format.dart';
import '../../../utils/outlet_change_notice.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/app_page.dart';

class StockOpnameListScreen extends ConsumerStatefulWidget {
  const StockOpnameListScreen({super.key});

  @override
  ConsumerState<StockOpnameListScreen> createState() =>
      _StockOpnameListScreenState();
}

class _StockOpnameListScreenState extends ConsumerState<StockOpnameListScreen> {
  /// Satu chip mencakup satu atau beberapa status server.
  ///
  /// Server masih menulis `in_progress`/`completed` pada sesi lama, sedangkan
  /// sesi baru memakai `counting`/`posted`. Keduanya harus tetap muncul di
  /// chip yang sama supaya data historis tidak hilang dari daftar.
  static const Map<String, Set<String>> _statusFilters = {
    'Semua': <String>{},
    'Draft': {'draft'},
    'Menghitung': {'counting', 'in_progress'},
    'Review': {'review'},
    'Menunggu persetujuan': {'awaiting_approval'},
    'Hitung ulang': {'recount'},
    'Selesai': {'posted', 'completed'},
    'Dibatalkan': {'cancelled'},
  };

  String _selectedFilter = 'Semua';

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(stockOpnameSessionsProvider);
    final canCount = canWidget(ref, Perm.opnameCount);
    final isTablet = context.isTablet;
    final scale = MediaQuery.textScalerOf(context).scale(1);

    return AppPage(
      title: 'Stok Opname',
      scrollable: false,
      actions: [
        IconButton(
          tooltip: 'Muat ulang',
          style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
          icon: const Icon(Icons.refresh),
          onPressed: () {
            ref.read(stockOpnameSessionsProvider.notifier).refresh();
          },
        ),
        if (canCount)
          FilledButton.icon(
            key: const Key('opname-create-button'),
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _createNewSession,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Sesi Baru'),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildStatusFilter(),
          const Divider(height: 1),
          Expanded(
            child: sessionsAsync.when(
              data: (sessions) {
                var filtered = sessions;
                final statuses = _statusFilters[_selectedFilter] ?? const {};
                if (statuses.isNotEmpty) {
                  filtered = sessions
                      .where((s) => statuses.contains(s.status))
                      .toList();
                }

                if (filtered.isEmpty) {
                  return _buildEmptyState();
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    await ref
                        .read(stockOpnameSessionsProvider.notifier)
                        .refresh();
                  },
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(top: 12, bottom: 24),
                    child: AppResponsiveGrid(
                      minTileWidth: isTablet ? 300 : 260,
                      spacing: 16,
                      maxColumns: isTablet && scale < 2.0 ? 3 : 1,
                      children: [
                        for (final session in filtered)
                          _buildSessionCard(session),
                      ],
                    ),
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 16),
                    Text(userMessage(error)),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () {
                        ref
                            .read(stockOpnameSessionsProvider.notifier)
                            .refresh();
                      },
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusFilter() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final entry in _statusFilters.entries) _buildFilterChip(entry.key),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label) {
    final isSelected = _selectedFilter == label;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      child: FilterChip(
        materialTapTargetSize: MaterialTapTargetSize.padded,
        label: Text(label),
        selected: isSelected,
        onSelected: (selected) {
          setState(() {
            _selectedFilter = label;
          });
        },
      ),
    );
  }

  Widget _buildSessionCard(StockOpnameSession session) {
    final dateFormat = AppDateFormat.dateLongId;
    final timeFormat = AppDateFormat.timeHmId;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        onTap: () {
          context.push('/stock-opname/${session.id}');
        },
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      dateFormat.format(session.sessionDate),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  _buildStatusBadge(session),
                ],
              ),
              if (session.referenceNumber?.isNotEmpty == true)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    dateFormat.format(session.sessionDate),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (session.notes != null && session.notes!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  session.notes!,
                  style: Theme.of(context).textTheme.bodyMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  if (session.startedAt != null) ...[
                    Icon(Icons.play_arrow, size: 16, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Text(
                      'Mulai: ${timeFormat.format(session.startedAt!)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(width: 16),
                  ],
                  if (session.completedAt != null) ...[
                    Icon(Icons.check_circle, size: 16, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Text(
                      'Selesai: ${timeFormat.format(session.completedAt!)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(StockOpnameSession session) {
    final color = _parseColor(session.statusColor);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        session.statusLabel,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Color _parseColor(String hexColor) {
    final hex = hexColor.replaceAll('#', '');
    return Color(int.parse('FF$hex', radix: 16));
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inventory_2_outlined, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'Belum ada sesi stok opname',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(
              'Buat sesi baru untuk memulai',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: Colors.grey[500]),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createNewSession() async {
    final notesController = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Buat Sesi Stok Opname Baru'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sesi ini akan mengambil snapshot stok semua produk saat ini.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: notesController,
              decoration: const InputDecoration(
                labelText: 'Catatan (opsional)',
                hintText: 'Contoh: Stok opname bulanan Oktober 2026',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Buat Sesi'),
          ),
        ],
      ),
    );

    if (result == true && mounted) {
      final error = await ref
          .read(stockOpnameSessionsProvider.notifier)
          .createSession(notes: notesController.text.trim());

      if (error != null && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userMessage(error))));
      } else if (mounted) {
        showOutletChangeNotice(
          context,
          ref,
          'stok opname',
          fallbackMessage: 'Sesi berhasil dibuat',
        );
      }
    }

    notesController.dispose();
  }
}
