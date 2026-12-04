import 'dart:async';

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
import '../../../utils/responsive.dart';
import '../../../widgets/app_page.dart';
import '../models/device_models.dart';
import '../providers/device_providers.dart';
import '../widgets/device_input_dialog.dart';
import '../widgets/device_pairing_codes_section.dart';
import '../widgets/make_cashier_device_action.dart';

/// Pengaturan perangkat terdaftar dan kode pasang di ruang kerja Pusat (Pemilik).
class DeviceSettingsScreen extends ConsumerStatefulWidget {
  const DeviceSettingsScreen({
    super.key,
    this.initialPairingBranchId,
    this.embedded = false,
  });

  final String? initialPairingBranchId;
  final bool embedded;

  @override
  ConsumerState<DeviceSettingsScreen> createState() =>
      _DeviceSettingsScreenState();
}

class _DeviceSettingsScreenState extends ConsumerState<DeviceSettingsScreen>
    with WidgetsBindingObserver {
  String? _selectedStoreId;
  var _pairingKey = GlobalKey<DevicePairingCodesSectionState>();
  (String?, String?)? _pairingScope;
  Timer? _poll;
  Future<void>? _listRefresh;
  bool _visibleOwner = false;
  bool _opened = false;
  String? _roleUserId;
  bool _knownOwner = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _syncPolling();
    if (state == AppLifecycleState.resumed && _poll != null) {
      unawaited(_refreshLists());
    }
  }

  void _syncPolling() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (_visibleOwner &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed)) {
      _poll ??= Timer.periodic(
        const Duration(seconds: 15),
        (_) => unawaited(_refreshLists()),
      );
    } else {
      _poll?.cancel();
      _poll = null;
    }
  }

  Future<void> _refreshLists() =>
      _listRefresh ??= _reloadLists().whenComplete(() => _listRefresh = null);

  Future<void> _reloadLists() async {
    if (ref.read(isOfflineProvider)) return;
    await _pairingKey.currentState?.refreshCodes();
    // Read devices after codes so consumption during this refresh is covered.
    if (mounted && _poll != null) await _refreshDevices();
  }

  Future<void> _refreshDevices() async {
    if (!ref.read(registeredDevicesProvider).isLoading) {
      ref.invalidate(registeredDevicesProvider);
    }
    try {
      await ref.read(registeredDevicesProvider.future);
    } catch (_) {
      // The list shows the request error and offers a retry.
    }
  }

  Widget _roleError({required bool offline}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(
        liveRegion: true,
        child: const Text('Peran belum dapat dimuat'),
      ),
      if (offline) const Text('Sambungkan internet untuk memuat ulang peran.'),
      TextButton(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: offline ? null : () => ref.invalidate(storeAccessProvider),
        child: const Text('Coba lagi'),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(currentRoleProvider);
    final resolution = ref.watch(roleResolutionProvider);
    final roleResolved = resolution == RoleResolution.resolved;
    final roleError = resolution == RoleResolution.error;
    final owner = isOwnerRole(role);
    final userId = ref.watch(currentUserIdProvider);
    if (userId != _roleUserId) {
      _roleUserId = userId;
      _knownOwner = false;
    }
    if (roleResolved) {
      _knownOwner = owner && userId != null;
    }
    final offline = ref.watch(isOfflineProvider);
    final foregroundRoute = ModalRoute.isCurrentOf(context) ?? true;
    final tickerEnabled = TickerMode.valuesOf(context).enabled;
    _visibleOwner = owner && !offline && foregroundRoute && tickerEnabled;
    _syncPolling();
    if (roleResolved && !owner) {
      return AppPage(
        title: 'Perangkat & kode pasang',
        embedded: widget.embedded,
        child: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Hanya Pemilik yang dapat mengelola perangkat.'),
          ),
        ),
      );
    }
    if (!roleResolved && !_knownOwner) {
      return AppPage(
        title: 'Perangkat & kode pasang',
        embedded: widget.embedded,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: roleError
                ? _roleError(offline: offline)
                : const CircularProgressIndicator(
                    semanticsLabel: 'Memuat peran',
                  ),
          ),
        ),
      );
    }

    if (!_opened) {
      _opened = true;
      // Business overview can still be listening to the shared list.
      final container = ProviderScope.containerOf(context, listen: false);
      if (container.exists(registeredDevicesProvider)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _poll != null) unawaited(_refreshDevices());
        });
      }
    }
    final devices = ref.watch(registeredDevicesProvider);
    final branches = ref.watch(branchesProvider).value ?? const <Branch>[];
    final token = ref.watch(deviceTokenProvider);
    final deviceId = ref.watch(currentDeviceIdProvider).asData?.value;
    final initialBranchId = widget.initialPairingBranchId?.trim();
    final pairingBranchId = initialBranchId?.isNotEmpty == true
        ? initialBranchId
        : null;
    final isTablet = context.isTablet;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final useTwoColumns = isTablet && scale < 2.0 && !widget.embedded;

    final scope = (ref.watch(currentUserIdProvider), pairingBranchId);
    if (scope != _pairingScope) {
      _pairingScope = scope;
      _pairingKey = GlobalKey<DevicePairingCodesSectionState>();
    }
    final pairingSection = DevicePairingCodesSection(
      key: _pairingKey,
      initialBranchId: pairingBranchId,
      embedded: widget.embedded,
      onActiveCodesDecreased: () {
        if (_listRefresh == null && _poll != null) unawaited(_refreshDevices());
      },
    );

    final registeredSection = _buildRegisteredSection(
      context,
      devices: devices,
      branches: branches,
      token: token,
      deviceId: deviceId,
      offline: offline,
      owner: owner,
      isTablet: isTablet,
      useTwoColumns: useTwoColumns,
    );

    return AppPage(
      title: 'Perangkat & kode pasang',
      embedded: widget.embedded,
      scrollable: true,
      onRefresh: isTablet || offline || !owner
          ? null
          : () {
              ref.invalidate(branchesProvider);
              return _refreshLists();
            },
      actions: [
        if (token.asData != null && token.asData?.value == null)
          OutlinedButton(
            key: const Key('make-cashier-device-cta'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: offline || !owner
                ? null
                : () => startMakeCashierDeviceFlow(context, ref),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.point_of_sale_outlined, size: 18),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Jadikan perangkat ini kasir outlet',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Column(
        key: ValueKey(pairingBranchId),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (roleError) _roleError(offline: offline),
          if (offline)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warningSurface,
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              ),
              child: const Text(
                'Sambungkan ke internet untuk mengubah perangkat.',
                style: TextStyle(
                  color: AppColors.onWarningSurface,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          if (useTwoColumns)
            LayoutBuilder(
              builder: (context, constraints) {
                final leftWidth = constraints.maxWidth >= 900 ? 360.0 : 300.0;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: leftWidth, child: pairingSection),
                    const SizedBox(width: 24),
                    Expanded(child: registeredSection),
                  ],
                );
              },
            )
          else if (widget.embedded)
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= 680 && scale < 2.0) {
                  final leftWidth = (constraints.maxWidth * 0.42).clamp(
                    260.0,
                    320.0,
                  );
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: leftWidth, child: pairingSection),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.only(left: 20),
                          decoration: const BoxDecoration(
                            border: Border(
                              left: BorderSide(color: AppColors.border),
                            ),
                          ),
                          child: registeredSection,
                        ),
                      ),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    pairingSection,
                    const Divider(
                      height: 32,
                      thickness: 1,
                      color: AppColors.border,
                    ),
                    registeredSection,
                  ],
                );
              },
            )
          else ...[
            pairingSection,
            const SizedBox(height: 20),
            registeredSection,
          ],
        ],
      ),
    );
  }

  Widget _buildRegisteredSection(
    BuildContext context, {
    required AsyncValue<List<RegisteredDevice>> devices,
    required List<Branch> branches,
    required AsyncValue<String?> token,
    required String? deviceId,
    required bool offline,
    required bool owner,
    required bool isTablet,
    required bool useTwoColumns,
  }) {
    return Column(
      key: const Key('registered-devices-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Perangkat terdaftar',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            if (isTablet)
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: offline || !owner ? null : _refreshDevices,
                child: const Text('Segarkan'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        devices.when(
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          ),
          error: (_, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Daftar perangkat tidak dapat dimuat.'),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: offline || !owner ? null : _refreshDevices,
                child: const Text('Coba lagi'),
              ),
            ],
          ),
          data: (list) {
            if (list.isEmpty) {
              if (widget.embedded) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Belum ada perangkat terdaftar.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                );
              }
              return Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Text(
                  'Belum ada perangkat terdaftar.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (outletNames.isNotEmpty) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isTablet ? 360 : double.infinity,
                      ),
                      child: ReportOutletField(
                        key: const Key('device-outlet-filter'),
                        storeId: selectedStoreId,
                        activeName: selectedLabel,
                        allLabel: 'Semua outlet (${list.length})',
                        outlets: [
                          for (final entry in outletNames.entries)
                            ReportFilterOption(
                              id: entry.key,
                              label:
                                  '${entry.value} (${counts[entry.key] ?? 0})',
                            ),
                        ],
                        onChanged: (value) =>
                            setState(() => _selectedStoreId = value),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (visible.isEmpty)
                  if (widget.embedded)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Belum ada perangkat aktif di outlet ini.',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: const Text(
                        'Belum ada perangkat aktif di outlet ini.',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    )
                else
                  for (final outlet in byOutlet.values) ...[
                    if (outlet.first.storeName case final name?
                        when name.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 8),
                        child: Semantics(
                          header: true,
                          child: Text(
                            name,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    AppResponsiveGrid(
                      minTileWidth: useTwoColumns ? 260 : 280,
                      spacing: 16,
                      maxColumns: useTwoColumns ? 2 : 1,
                      children: [
                        for (final device in outlet)
                          _DeviceTile(
                            device: device,
                            onRevoke:
                                offline ||
                                    !owner ||
                                    token.asData == null ||
                                    (token.value != null &&
                                        (deviceId == null ||
                                            device.id == deviceId))
                                ? null
                                : () => _revoke(context, ref, device),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _revoke(
    BuildContext context,
    WidgetRef ref,
    RegisteredDevice device,
  ) async {
    final owner = ref.read(currentUserIdProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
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
      if (owner == null ||
          owner != ref.read(currentUserIdProvider) ||
          ref.read(currentRoleProvider) != 'owner') {
        return;
      }
      final sessionsDeleted = await ref
          .read(deviceServiceProvider)
          .revokeDevice(device.id, password: password);
      container.invalidate(registeredDevicesProvider);
      if (messenger.mounted && owner == container.read(currentUserIdProvider)) {
        final message = sessionsDeleted
            ? '${device.name} dicabut.'
            : '${device.name} dicabut. Sesi aktif mungkin masih berlaku '
                  'sampai token kedaluwarsa atau lebih lama jika diperbarui.';
        messenger.showSnackBar(SnackBar(content: Text(message)));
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
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: const Icon(Icons.devices_other_rounded),
        title: Text(
          device.name,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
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
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 2),
            Text(
              used,
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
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
