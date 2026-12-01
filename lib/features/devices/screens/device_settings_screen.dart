import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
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
              final byOutlet = <String?, List<RegisteredDevice>>{};
              for (final device in list) {
                byOutlet.putIfAbsent(device.storeId, () => []).add(device);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final outlet in byOutlet.values) ...[
                    if (outlet.first.storeName case final name?)
                      Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 4),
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
                                    (deviceId == null || device.id == deviceId))
                            ? null
                            : () => _revoke(context, ref, device),
                        onUnlock: offline
                            ? null
                            : () => _unlock(context, ref, device),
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

  Future<void> _unlock(
    BuildContext context,
    WidgetRef ref,
    RegisteredDevice device,
  ) async {
    final password = await askDeviceInput(
      context,
      title: 'Buka blokir ${device.name}',
      action: 'Buka blokir',
      password: true,
    );
    if (password == null || !context.mounted) return;
    try {
      await ref
          .read(deviceServiceProvider)
          .unlockDevice(device.id, password: password);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('${device.name} dibuka.')));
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
  const _DeviceTile({
    required this.device,
    required this.onRevoke,
    required this.onUnlock,
  });

  final RegisteredDevice device;
  final VoidCallback? onRevoke;
  final VoidCallback? onUnlock;

  @override
  Widget build(BuildContext context) {
    final used = device.lastUsedAt == null
        ? 'Belum pernah dipakai'
        : 'Terakhir dipakai ${AppDateFormat.dateTimeShort.format(device.lastUsedAt!)}';

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.devices_other_rounded),
      title: Text(device.name),
      subtitle: Text(used),
      trailing: PopupMenuButton<String>(
        enabled: onRevoke != null || onUnlock != null,
        onSelected: (value) {
          if (value == 'revoke') onRevoke?.call();
          if (value == 'unlock') onUnlock?.call();
        },
        itemBuilder: (_) => [
          if (onUnlock != null)
            const PopupMenuItem(value: 'unlock', child: Text('Buka blokir')),
          if (onRevoke != null)
            const PopupMenuItem(
              value: 'revoke',
              child: Text('Cabut perangkat'),
            ),
        ],
      ),
    );
  }
}
