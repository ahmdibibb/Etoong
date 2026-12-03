import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/permissions.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../providers/register_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/outlet_change_notice.dart';
import '../../../widgets/anchored_select.dart';
import '../../../widgets/app_page.dart';
import '../../lock/providers/lock_provider.dart';

const _autoLockOptions = [0, 1, 2, 5, 10, 15];

/// Pengaturan khusus perangkat di ruang kerja outlet:
/// - **Laci perangkat ini** (pilihan lokal per instalasi, ubah oleh `shift.manage`)
/// - **Kunci otomatis** (aturan cabang aktif, ubah oleh `store.settings`)
class ThisDeviceSettingsScreen extends ConsumerWidget {
  const ThisDeviceSettingsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canView =
        ref.watch(canProvider(Perm.posSell)) ||
        ref.watch(canProvider(Perm.shiftManage));
    if (!canView) {
      return AppPage(
        title: 'Perangkat ini',
        embedded: embedded,
        child: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Anda tidak memiliki izin melihat pengaturan ini.'),
          ),
        ),
      );
    }

    final offline = ref.watch(isOfflineProvider);
    final settings = ref.watch(settingsProvider);
    final minutes = settings.autoLockMinutes;
    final minutesLabel = minutes == 0 ? 'Mati' : '$minutes menit';
    final canChangeRegister = ref.watch(canProvider(Perm.shiftManage));
    final canChangeAutoLock = ref.watch(canProvider(Perm.storeSettings));
    final register = ref.watch(selectedRegisterProvider);
    final registers = ref.watch(authorizedRegistersProvider);
    final theme = Theme.of(context);
    final mutedStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    final registerText = register.when(
      data: (value) =>
          value?.name ??
          (registers.value?.isEmpty == true
              ? 'Belum ada laci aktif.'
              : 'Belum dipilih.'),
      loading: () => 'Memuat pilihan laci…',
      error: (_, _) => canChangeRegister
          ? 'Pilihan laci gagal dimuat. Ketuk untuk mencoba lagi.'
          : 'Pilihan laci gagal dimuat.',
    );

    final activeRegisters = [
      for (final item in registers.asData?.value ?? const [])
        if (item.isActive) item,
    ];
    final currentRegister = register.asData?.value;

    return AppPage(
      title: 'Perangkat ini',
      embedded: embedded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (offline && canChangeAutoLock)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'Sambungkan ke internet untuk mengubah kunci otomatis.',
              ),
            ),
          if (canChangeRegister &&
              !register.hasError &&
              !registers.hasError &&
              activeRegisters.isNotEmpty) ...[
            AnchoredSelect<String?>(
              label: 'Laci perangkat ini',
              value: activeRegisters.any((r) => r.id == currentRegister?.id)
                  ? currentRegister?.id
                  : null,
              placeholder: 'Belum dipilih',
              options: [
                for (final item in activeRegisters)
                  AnchoredSelectOption<String?>(
                    value: item.id,
                    label: item.name,
                    subtitle: item.code,
                  ),
              ],
              onChanged: (selectedId) async {
                if (selectedId == null) return;
                final selected = activeRegisters
                    .where((item) => item.id == selectedId)
                    .firstOrNull;
                if (selected == null) return;
                final user = ref.read(currentUserIdProvider);
                if (!context.mounted ||
                    user != ref.read(currentUserIdProvider)) {
                  return;
                }
                try {
                  await ref
                      .read(selectedRegisterProvider.notifier)
                      .select(selected);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            'Laci perangkat ini: ${selected.name}.',
                          ),
                        ),
                      );
                  }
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
            const SizedBox(height: 8),
          ] else
            ListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 48,
              title: const Text('Laci perangkat ini'),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(registerText),
                  if (!canChangeRegister)
                    Text('Diatur Manajer', style: mutedStyle),
                ],
              ),
              onTap:
                  canChangeRegister &&
                      (register.hasError || registers.hasError) &&
                      !offline
                  ? () => ref.invalidate(authorizedRegistersProvider)
                  : null,
            ),
          const Divider(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 48,
            title: const Text('Kunci otomatis'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Layar terkunci setelah tidak ada interaksi.'),
                if (!canChangeAutoLock) ...[
                  const SizedBox(height: 4),
                  Text(minutesLabel, style: theme.textTheme.titleSmall),
                  Text('Diatur Pemilik', style: mutedStyle),
                ],
              ],
            ),
            trailing: canChangeAutoLock
                ? DropdownButton<int>(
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
                              if (!saved) {
                                message = 'Cabang aktif belum tersedia.';
                              } else if (context.mounted) {
                                showOutletChangeNotice(
                                  context,
                                  ref,
                                  'pengaturan perangkat ini',
                                );
                              }
                            } on PostgrestException catch (error) {
                              if (!context.mounted ||
                                  ref.read(deviceSessionEndedProvider)) {
                                return;
                              }
                              message = userMessage(error);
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
                  )
                : null,
          ),
        ],
      ),
    );
  }
}
