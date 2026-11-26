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
import '../../../utils/date_format.dart';
import '../../../widgets/app_bar_navigation_lead.dart';
import '../../cash_shift/widgets/cash_register_actions.dart';
import '../models/device_models.dart';
import '../providers/device_providers.dart';

const _autoLockOptions = [0, 1, 2, 5, 10, 15];

/// Pengaturan perangkat terdaftar dan gembok otomatis. Hanya Pemilik.
class DeviceSettingsScreen extends ConsumerStatefulWidget {
  const DeviceSettingsScreen({super.key});

  @override
  ConsumerState<DeviceSettingsScreen> createState() =>
      _DeviceSettingsScreenState();
}

class _DeviceSettingsScreenState extends ConsumerState<DeviceSettingsScreen> {
  bool _savingVisibility = false;
  bool _detaching = false;

  Future<void> _saveVisibility(bool show) async {
    setState(() => _savingVisibility = true);
    final ok = await ref
        .read(settingsProvider.notifier)
        .updateShowOwnerInPos(show);
    if (!mounted) return;
    setState(() => _savingVisibility = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pengaturan daftar kasir belum tersimpan.'),
        ),
      );
    }
  }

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
    final offline = ref.watch(isOfflineProvider);
    final settings = ref.watch(settingsProvider);
    final minutes = settings.autoLockMinutes;
    final canChangeVisibility = ref.watch(canProvider(Perm.storeSettings));
    final register = ref.watch(selectedRegisterProvider);
    final registers = ref.watch(authorizedRegistersProvider);
    final branches = ref.watch(branchesProvider).value ?? const <Branch>[];
    var branchName = '';
    for (final branch in branches) {
      if (branch.isCurrent) branchName = branch.name;
    }

    return Scaffold(
      appBar: AppBar(
        leading: appBarNavigationLead(context),
        automaticallyImplyLeading: false,
        title: const Text('Perangkat'),
        actions: [
          IconButton(
            tooltip: 'Daftarkan perangkat ini',
            icon: const Icon(Icons.add_circle_outline_rounded),
            onPressed: offline ? null : () => _register(context, ref),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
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
            onTap: offline || !canChangeVisibility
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
          if (token.asData != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 48,
              leading: const Icon(Icons.logout_rounded),
              title: Text(
                token.value == null ? 'Keluar' : 'Lepaskan perangkat ini',
              ),
              onTap: _detaching || (offline && token.value != null)
                  ? null
                  : token.value == null
                  ? () => leaveCashier(context, ref)
                  : _detach,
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
                      final ok = await ref
                          .read(settingsProvider.notifier)
                          .updateAutoLockMinutes(value);
                      if (!ok && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Gagal menyimpan kunci otomatis.'),
                          ),
                        );
                      }
                    },
            ),
          ),
          if (canChangeVisibility)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: settings.showOwnerInPos,
              title: const Text('Tampilkan saya di daftar kasir'),
              subtitle: const Text(
                'Bila dimatikan, Anda masuk lewat Masuk dengan email.',
              ),
              onChanged:
                  offline || _savingVisibility || settings.storeId == null
                  ? null
                  : _saveVisibility,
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
                          onRevoke: offline
                              ? null
                              : () => _revoke(context, ref, device),
                          onUnlock: offline
                              ? null
                              : () => _unlock(context, ref, device),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _detach() async {
    if (_detaching || ref.read(currentRoleProvider) != 'owner') return;
    final user = ref.read(currentUserIdProvider);
    final token = ref.read(deviceTokenProvider).value;
    if (token == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context);
    setState(() => _detaching = true);
    try {
      final password = await _askInput(
        context,
        title: 'Lepaskan perangkat ini',
        description: 'Perangkat perlu dihubungkan ulang untuk dipakai lagi.',
        action: 'Lepaskan perangkat',
        password: true,
      );
      if (password == null ||
          !mounted ||
          ref.read(currentRoleProvider) != 'owner' ||
          ref.read(currentUserIdProvider) != user ||
          ref.read(deviceTokenProvider).value != token) {
        return;
      }
      final storage = ref.read(deviceStorageProvider);
      final service = ref.read(deviceServiceProvider);
      final id = await storage.readDeviceId();
      if (!mounted ||
          ref.read(currentUserIdProvider) != user ||
          ref.read(deviceTokenProvider).value != token) {
        return;
      }
      final bool? sessionsDeleted;
      if (id == null) {
        await service.verifyCurrentPassword(password);
        sessionsDeleted = null;
      } else {
        sessionsDeleted = await service.revokeDevice(id, password: password);
      }
      await storage.clearToken();
      container.invalidate(deviceTokenProvider);
      await container.read(authNotifierProvider.notifier).signOut();
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              sessionsDeleted == null
                  ? 'Perangkat dilepas di sini. Cabut juga perangkat ini dari daftar.'
                  : sessionsDeleted
                  ? 'Perangkat dilepas.'
                  : 'Perangkat dilepas. Sebagian sesi mungkin belum terhapus.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) _showError(context, error);
    } finally {
      if (mounted) setState(() => _detaching = false);
    }
  }

  Future<void> _register(BuildContext context, WidgetRef ref) async {
    final entered = await _askInput(
      context,
      title: 'Nama perangkat',
      action: 'Lanjut',
      allowEmpty: true,
    );
    if (entered == null || !context.mounted) return;
    final name = entered.isEmpty ? null : entered;
    final password = await _askInput(
      context,
      title: name == null ? 'Daftarkan perangkat' : 'Daftarkan $name',
      action: 'Daftarkan',
      password: true,
    );
    if (password == null || !context.mounted) return;

    try {
      final device = await ref
          .read(deviceServiceProvider)
          .registerDevice(name: name, password: password);
      if (context.mounted) {
        ref.invalidate(registeredDevicesProvider);
        ref.invalidate(deviceTokenProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Perangkat ${device.name} terdaftar.')),
        );
      }
    } catch (error) {
      if (context.mounted) _showError(context, error);
    }
  }

  Future<void> _revoke(
    BuildContext context,
    WidgetRef ref,
    RegisteredDevice device,
  ) async {
    if (ref.read(deviceTokenProvider).value != null) {
      final id = await ref.read(deviceStorageProvider).readDeviceId();
      if (!context.mounted) return;
      if (device.id == id) return _detach();
    }
    final password = await _askInput(
      context,
      title: 'Cabut ${device.name}',
      action: 'Cabut perangkat',
      password: true,
    );
    if (password == null || !context.mounted) return;
    try {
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
    final password = await _askInput(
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
        enabled: onRevoke != null && onUnlock != null,
        onSelected: (value) {
          if (value == 'revoke') onRevoke?.call();
          if (value == 'unlock') onUnlock?.call();
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'unlock', child: Text('Buka blokir')),
          PopupMenuItem(value: 'revoke', child: Text('Cabut perangkat')),
        ],
      ),
    );
  }
}

Future<String?> _askInput(
  BuildContext context, {
  required String title,
  required String action,
  String? description,
  bool password = false,
  bool allowEmpty = false,
}) {
  var input = '';
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (description != null) ...[
              Text(description),
              const SizedBox(height: 12),
            ],
            TextField(
              autofocus: true,
              obscureText: password,
              autocorrect: !password,
              enableSuggestions: !password,
              maxLength: password ? null : 60,
              decoration: InputDecoration(
                labelText: password ? 'Kata sandi Pemilik' : 'Nama perangkat',
                hintText: password ? null : 'Kosongkan untuk nama otomatis',
              ),
              onChanged: (value) =>
                  setState(() => input = password ? value : value.trim()),
            ),
          ],
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: input.isEmpty && !allowEmpty
                ? null
                : () => Navigator.of(dialogContext).pop(input),
            child: Text(action),
          ),
        ],
      ),
    ),
  );
}
