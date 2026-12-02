import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/app_theme.dart';
import '../../../models/branch.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../screens/reports/widgets/report_filter_sheet.dart';
import '../../../utils/date_format.dart';
import '../../../widgets/app_bar_navigation_lead.dart';
import '../models/device_models.dart';
import '../providers/device_providers.dart';
import '../widgets/device_input_dialog.dart';
import '../widgets/device_pairing_codes_section.dart';
import '../widgets/make_cashier_device_action.dart';

/// Pengaturan perangkat terdaftar dan kode pasang di ruang kerja Pusat (Pemilik).
class DeviceSettingsScreen extends ConsumerStatefulWidget {
  const DeviceSettingsScreen({super.key, this.initialPairingBranchId});

  final String? initialPairingBranchId;

  @override
  ConsumerState<DeviceSettingsScreen> createState() =>
      _DeviceSettingsScreenState();
}

class _DeviceSettingsScreenState extends ConsumerState<DeviceSettingsScreen> {
  String? _selectedStoreId;

  @override
  Widget build(BuildContext context) {
    if (ref.watch(currentRoleProvider) != 'owner') {
      return Scaffold(
        appBar: AppBar(
          leading: appBarNavigationLead(context),
          automaticallyImplyLeading: false,
          title: const Text('Perangkat & kode pasang'),
        ),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Hanya Pemilik yang dapat mengelola perangkat.'),
          ),
        ),
      );
    }

    final devices = ref.watch(registeredDevicesProvider);
    final branches = ref.watch(branchesProvider).value ?? const <Branch>[];
    final token = ref.watch(deviceTokenProvider);
    final deviceId = ref.watch(currentDeviceIdProvider).asData?.value;
    final offline = ref.watch(isOfflineProvider);
    final initialBranchId = widget.initialPairingBranchId?.trim();
    final pairingBranchId = initialBranchId?.isNotEmpty == true
        ? initialBranchId
        : null;
    final pairingSection = DevicePairingCodesSection(
      key: ValueKey((ref.watch(currentUserIdProvider), pairingBranchId)),
      initialBranchId: pairingBranchId,
    );

    return Scaffold(
      appBar: AppBar(
        leading: appBarNavigationLead(context),
        automaticallyImplyLeading: false,
        title: const Text('Perangkat & kode pasang'),
        actions: [
          if (token.asData != null && token.asData?.value == null)
            IconButton(
              tooltip: 'Jadikan perangkat ini kasir outlet',
              icon: const Icon(Icons.point_of_sale_outlined),
              onPressed: offline
                  ? null
                  : () => startMakeCashierDeviceFlow(context, ref),
            ),
        ],
      ),
      body: ListView(
        key: ValueKey(pairingBranchId),
        padding: const EdgeInsets.all(16),
        children: [
          if (pairingBranchId != null) ...[
            pairingSection,
            const Divider(height: 32),
          ],
          if (offline)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('Sambungkan ke internet untuk mengubah perangkat.'),
            ),
          const Text(
            'Perangkat terdaftar',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          devices.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (_, _) => Column(
              children: [
                const Text('Daftar perangkat tidak dapat dimuat.'),
                TextButton(
                  onPressed: () => ref.invalidate(registeredDevicesProvider),
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
            data: (list) {
              if (list.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('Belum ada perangkat terdaftar.'),
                );
              }
              final counts = <String, int>{};
              final outletNames = <String, String>{
                for (final branch in branches)
                  if (branch.isActive) branch.id: branch.name,
              };
              for (final device in list) {
                final storeId = device.storeId;
                if (storeId == null || storeId.isEmpty) continue;
                counts[storeId] = (counts[storeId] ?? 0) + 1;
                outletNames.putIfAbsent(
                  storeId,
                  () => (device.storeName?.isNotEmpty ?? false)
                      ? device.storeName!
                      : 'Outlet',
                );
              }
              final selectedStoreId =
                  _selectedStoreId != null &&
                      outletNames.containsKey(_selectedStoreId)
                  ? _selectedStoreId
                  : null;
              final visible = selectedStoreId == null
                  ? list
                  : list
                        .where((device) => device.storeId == selectedStoreId)
                        .toList();
              final byOutlet = <String?, List<RegisteredDevice>>{};
              for (final device in visible) {
                byOutlet.putIfAbsent(device.storeId, () => []).add(device);
              }
              final selectedLabel = selectedStoreId == null
                  ? 'Semua outlet (${list.length})'
                  : '${outletNames[selectedStoreId]} (${counts[selectedStoreId] ?? 0})';
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (outletNames.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    ReportOutletField(
                      key: const Key('device-outlet-filter'),
                      storeId: selectedStoreId,
                      activeName: selectedLabel,
                      allLabel: 'Semua outlet (${list.length})',
                      outlets: [
                        for (final entry in outletNames.entries)
                          ReportFilterOption(
                            id: entry.key,
                            label: '${entry.value} (${counts[entry.key] ?? 0})',
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => _selectedStoreId = value),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (visible.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text('Belum ada perangkat aktif di outlet ini.'),
                    )
                  else
                    for (final outlet in byOutlet.values) ...[
                      if (outlet.first.storeName case final name?
                          when name.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 12, bottom: 6),
                          child: Semantics(
                            header: true,
                            child: Text(
                              name,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                        ),
                      for (final device in outlet)
                        _DeviceTile(
                          device: device,
                          onRevoke:
                              offline ||
                                  token.asData == null ||
                                  (token.value != null &&
                                      (deviceId == null ||
                                          device.id == deviceId))
                              ? null
                              : () => _revoke(context, ref, device),
                        ),
                    ],
                ],
              );
            },
          ),
          if (pairingBranchId == null) pairingSection,
          if (token.asData != null && token.asData?.value == null) ...[
            const Divider(height: 32),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'HP Pemilik memakai sesi pemantau tanpa token. '
                      'Jika perangkat ini akan ditinggal di outlet untuk kasir:',
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      icon: const Icon(Icons.point_of_sale_outlined),
                      label: const Text('Jadikan perangkat ini kasir outlet'),
                      onPressed: offline
                          ? null
                          : () => startMakeCashierDeviceFlow(context, ref),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _revoke(
    BuildContext context,
    WidgetRef ref,
    RegisteredDevice device,
  ) async {
    final password = await askDeviceInput(
      context,
      title: 'Cabut ${device.name}',
      action: 'Cabut perangkat',
      password: true,
    );
    if (password == null || !context.mounted) return;
    try {
      final token = await ref.read(deviceTokenOrNullProvider);
      if (!context.mounted) return;
      if (token != null) {
        final id = await ref.read(currentDeviceIdProvider.future);
        if (!context.mounted || id == null || device.id == id) return;
      }
      final sessionsDeleted = await ref
          .read(deviceServiceProvider)
          .revokeDevice(device.id, password: password);
      if (context.mounted) {
        ref.invalidate(registeredDevicesProvider);
        final message = sessionsDeleted
            ? '${device.name} dicabut.'
            : '${device.name} dicabut. Sesi aktif mungkin masih berlaku '
                  'sampai token kedaluwarsa atau lebih lama jika diperbarui.';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (error) {
      if (context.mounted) _showError(context, error);
    }
  }

  void _showError(BuildContext context, Object error) {
    final text = switch (error) {
      PostgrestException(code: '23505') => 'Nama perangkat sudah dipakai.',
      PostgrestException(code: '53400', details: final details) =>
        DeviceApiException(429, retryAfter: int.tryParse('$details')).message,
      _ => 'Aksi gagal. Periksa kata sandi dan koneksi.',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.device, required this.onRevoke});

  final RegisteredDevice device;
  final VoidCallback? onRevoke;

  @override
  Widget build(BuildContext context) {
    final used = device.lastUsedAt == null
        ? 'Belum pernah dipakai'
        : 'Terakhir dipakai ${AppDateFormat.dateTimeShort.format(device.lastUsedAt!)}';
    final outletName = device.storeName?.trim() ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: AppTheme.spacingSm),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusMd),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: const Icon(Icons.devices_other_rounded),
        title: Text(
          device.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (outletName.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                'Outlet: $outletName',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 2),
            Text(
              used,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          enabled: onRevoke != null,
          tooltip: 'Aksi ${device.name}',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          style: IconButton.styleFrom(
            minimumSize: const Size(48, 48),
            visualDensity: VisualDensity.standard,
          ),
          onSelected: (value) {
            if (value == 'revoke') onRevoke?.call();
          },
          itemBuilder: (_) => [
            if (onRevoke != null)
              const PopupMenuItem(
                value: 'revoke',
                child: Text('Cabut perangkat'),
              ),
          ],
        ),
      ),
    );
  }
}
