import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/permissions.dart';
import '../../../models/branch.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../screens/pos/widgets/open_cash_register_popup.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/date_format.dart';
import '../../../widgets/app_bar_navigation_lead.dart';
import '../../lock/providers/lock_provider.dart';
import '../models/device_models.dart';
import '../providers/device_providers.dart';
import '../widgets/device_input_dialog.dart';
import '../widgets/device_pairing_codes_section.dart';
import '../widgets/make_cashier_device_action.dart';

const _autoLockOptions = [0, 1, 2, 5, 10, 15];

/// Pengaturan perangkat terdaftar dan gembok otomatis. Hanya Pemilik.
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
          title: const Text('Perangkat'),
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
    final settings = ref.watch(settingsProvider);
    final minutes = settings.autoLockMinutes;
    final canChangeRegister = ref.watch(canProvider(Perm.storeSettings));
    final register = ref.watch(selectedRegisterProvider);
    final registers = ref.watch(authorizedRegistersProvider);
    final branches = ref.watch(branchesProvider).value ?? const <Branch>[];
    var branchName = '';
    for (final branch in branches) {
      if (branch.isCurrent) branchName = branch.name;
    }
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
        title: const Text('Perangkat'),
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
            const Text('Sambungkan ke internet untuk mengubah perangkat.'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 48,
            title: const Text('Laci perangkat ini'),
            subtitle: Text(
              register.when(
                data: (value) =>
                    value?.name ??
                    (registers.value?.isEmpty == true
                        ? 'Belum ada laci aktif.'
                        : 'Belum dipilih.'),
                loading: () => 'Memuat pilihan laci…',
                error: (_, _) =>
                    'Pilihan laci gagal dimuat. Ketuk untuk mencoba lagi.',
              ),
            ),
            onTap: offline || !canChangeRegister
                ? null
                : () async {
                    if (register.hasError || registers.hasError) {
                      ref.invalidate(authorizedRegistersProvider);
                      return;
                    }
                    final list = registers.asData?.value;
                    if (list == null || list.isEmpty) return;
                    final user = ref.read(currentUserIdProvider);
                    final selected = await pickCashRegister(context, list);
                    if (selected == null ||
                        !context.mounted ||
                        user != ref.read(currentUserIdProvider)) {
                      return;
                    }
                    try {
                      await ref
                          .read(selectedRegisterProvider.notifier)
                          .select(selected);
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Pilihan laci gagal disimpan. Coba lagi.',
                            ),
                          ),
                        );
                      }
                    }
                  },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Kunci otomatis'),
            subtitle: const Text('Layar terkunci setelah tidak ada interaksi.'),
            trailing: DropdownButton<int>(
              value: minutes,
              items: [
                for (final value in _autoLockOptions)
                  DropdownMenuItem(
                    value: value,
                    child: Text(value == 0 ? 'Mati' : '$value menit'),
                  ),
              ],
              onChanged: offline
                  ? null
                  : (value) async {
                      if (value == null) return;
                      String? message;
                      try {
                        final saved = await ref
                            .read(settingsProvider.notifier)
                            .updateAutoLockMinutes(value);
                        if (!saved) message = 'Cabang aktif belum tersedia.';
                      } catch (error) {
                        if (!context.mounted ||
                            ref.read(deviceSessionEndedProvider)) {
                          return;
                        }
                        message = userMessage(error);
                      }
                      if (message != null && context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(message)));
                      }
                    },
            ),
          ),
          const Divider(height: 32),
          const Text(
            'Perangkat terdaftar',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            branchName.isEmpty
                ? 'Daftar perangkat di cabang aktif.'
                : 'Daftar perangkat di cabang $branchName.',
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
            data: (list) => list.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text('Belum ada perangkat terdaftar.'),
                  )
                : Column(
                    children: [
                      for (final device in list)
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
                          onUnlock: offline
                              ? null
                              : () => _unlock(context, ref, device),
                        ),
                    ],
                  ),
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
