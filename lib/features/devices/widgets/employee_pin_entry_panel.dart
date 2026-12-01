import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../screens/auth/widgets/auth_logo.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/responsive.dart';
import '../../lock/providers/lock_provider.dart';
import '../models/device_models.dart';
import '../providers/device_providers.dart';
import '../services/device_service.dart';
import '../../pin/providers/pin_providers.dart';
import '../../pin/widgets/pin_pad.dart';

const _lockedMessage = 'Terkunci. Coba lagi beberapa saat lagi.';

String? _lockCountdown(DeviceEmployee employee, DateTime now) {
  final remaining = employee.lockedUntil?.difference(now);
  if (!employee.locked || remaining == null || remaining <= Duration.zero) {
    return null;
  }
  final seconds = (remaining.inMicroseconds / Duration.microsecondsPerSecond)
      .ceil();
  final minutesText = (seconds ~/ 60).toString().padLeft(2, '0');
  final secondsText = (seconds % 60).toString().padLeft(2, '0');
  return 'Terkunci. Coba lagi dalam $minutesText:$secondsText.';
}

/// Pemilih karyawan dan PIN untuk masuk atau melanjutkan sesi yang terkunci.
class EmployeePinEntryPanel extends ConsumerStatefulWidget {
  const EmployeePinEntryPanel({super.key, this.onUnlocked});

  final VoidCallback? onUnlocked;

  @override
  ConsumerState<EmployeePinEntryPanel> createState() =>
      _EmployeePinEntryPanelState();
}

class _EmployeePinEntryPanelState extends ConsumerState<EmployeePinEntryPanel> {
  String? _selectedId;
  final _pinFocus = FocusNode(debugLabel: 'Digit pertama PIN');
  int _selectionVersion = 0;
  String? _lastId;
  ({String id, String name})? _lastEmployeeLabel;
  List<String>? _branchLabel;
  bool _restoring = true;
  String? _status;
  bool _loading = false;
  Timer? _lockTimer;
  DateTime? _lastLockRefresh;
  DateTime? _verifiedLockedUntil;
  bool _deviceRevoked = false;
  bool _forgettingDevice = false;

  bool get _lockMode => widget.onUnlocked != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_restore());
      if ((!_lockMode || ref.read(deviceTokenProvider).value != null) &&
          (!_lockMode || !ref.read(isOfflineProvider)) &&
          !ref.read(deviceRosterProvider).isLoading) {
        unawaited(_reload());
      }
    });
  }

  @override
  void dispose() {
    _lockTimer?.cancel();
    _pinFocus.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final storage = ref.read(deviceStorageProvider);
    String? last;
    List<String>? label;
    ({String id, String name})? employeeLabel;
    try {
      if (_lockMode) {
        employeeLabel = await storage.readLastEmployeeLabel();
      } else {
        last = await storage.readLastEmployee();
      }
      label = await storage.readBranchLabel();
    } catch (_) {
      // Pilihan lokal bukan syarat masuk.
    }
    if (!mounted) return;
    setState(() {
      _selectedId = _lastId = last;
      _lastEmployeeLabel = employeeLabel;
      _branchLabel = label;
      _restoring = false;
    });
  }

  void _checkLastEmployee(List<DeviceEmployee> employees) {
    if (_loading) return;
    final lastId = _lastId;
    if (lastId == null || employees.any((e) => e.employeeId == lastId)) return;
    _lastId = null;
    if (_selectedId == lastId) _selectedId = null;
    unawaited(_saveLastEmployee(null));
  }

  Future<void> _saveLastEmployee(String? id) async {
    try {
      await ref.read(deviceStorageProvider).saveLastEmployee(id);
    } catch (_) {
      // Pengguna tetap dapat memilih nama bila penyimpanan tidak tersedia.
    }
  }

  Future<void> _reload() async {
    ref.invalidate(deviceRosterProvider);
    try {
      await ref.read(deviceRosterProvider.future);
    } catch (_) {
      // Galat ditangani oleh tampilan daftar.
    }
  }

  void _scheduleLockTick(
    List<DeviceEmployee> employees,
    DateTime now, {
    required bool offline,
  }) {
    _lockTimer?.cancel();
    DateTime? nextRefresh;
    final verifiedUntil = _verifiedLockedUntil;
    var hasCountdown = verifiedUntil?.isAfter(now) == true;
    final lastRefresh = _lastLockRefresh;
    for (final employee in employees) {
      final until = employee.lockedUntil;
      if (!employee.locked || until == null) continue;
      final pending = until.isAfter(now);
      if (offline && !pending) continue;
      hasCountdown |= pending;
      // Jam perangkat bisa mencapai batas waktu lebih dulu dari server.
      final refreshAt = lastRefresh != null && !until.isAfter(lastRefresh)
          ? lastRefresh.add(const Duration(seconds: 5))
          : until;
      if (nextRefresh == null || refreshAt.isBefore(nextRefresh)) {
        nextRefresh = refreshAt;
      }
    }
    final refreshAt = nextRefresh;
    if (refreshAt == null && !hasCountdown) return;
    final remaining = (refreshAt ?? verifiedUntil!).difference(now);
    const second = Duration(seconds: 1);
    final interval = hasCountdown && remaining > second ? second : remaining;
    _lockTimer = Timer(interval, () {
      final tick = DateTime.now();
      final refresh =
          !offline && refreshAt != null && !tick.isBefore(refreshAt);
      setState(() {
        if (refresh) {
          _lastLockRefresh = tick;
          if (employees.any(
            (employee) =>
                employee.employeeId == _selectedId &&
                employee.locked &&
                employee.lockedUntil?.isAfter(tick) == false,
          )) {
            _status = null;
          }
        }
      });
      if (refresh) unawaited(_reload());
    });
  }

  Future<void> _submitPin(DeviceEmployee? employee, String pin) async {
    if (_loading ||
        _deviceRevoked ||
        employee == null ||
        employee.locked ||
        ref.read(isOfflineProvider)) {
      return;
    }
    final employeeId = employee.employeeId;
    final verifyCurrent =
        _lockMode && employeeId == ref.read(currentUserIdProvider);
    final token = ref.read(deviceTokenProvider).value;
    final roster = !_lockMode || token != null
        ? ref.read(deviceRosterProvider)
        : null;
    final rosterEmployee = roster?.asData?.value.employees
        .where((e) => e.employeeId == employeeId)
        .firstOrNull;
    if (rosterEmployee?.locked == true ||
        (!verifyCurrent &&
            (token == null ||
                roster?.isLoading == true ||
                rosterEmployee == null))) {
      return;
    }

    setState(() {
      _loading = true;
      _status = null;
    });
    var renewSession =
        verifyCurrent && token != null && ref.read(deviceSessionEndedProvider);
    try {
      if (verifyCurrent && !renewSession) {
        try {
          final result = await ref.read(pinRepositoryProvider).verify(pin);
          if (!mounted ||
              _deviceRevoked ||
              ref.read(currentUserIdProvider) != employeeId) {
            return;
          }
          if (result.ok) {
            if (token != null && ref.read(deviceSessionEndedProvider)) {
              renewSession = true;
            } else {
              widget.onUnlocked!();
              return;
            }
          } else {
            setState(() {
              _verifiedLockedUntil = result.lockedUntil;
              _status = result.lockedUntil != null
                  ? null
                  : result.reason == 'locked'
                  ? _lockedMessage
                  : result.message;
            });
            if (result.lockedUntil != null && token != null) {
              unawaited(_reload());
            }
            return;
          }
        } on PostgrestException catch (error) {
          if (token == null ||
              !isRevokedDeviceSession(error.code, error.message)) {
            rethrow;
          }
          if (!mounted ||
              _deviceRevoked ||
              ref.read(currentUserIdProvider) != employeeId) {
            return;
          }
          renewSession = true;
          ref.read(deviceSessionEndedProvider.notifier).lock();
        }
      }

      final service = ref.read(deviceServiceProvider);
      final storage = ref.read(deviceStorageProvider);
      final container = ProviderScope.containerOf(context);
      final authEpoch = ref.read(authEpochProvider.notifier);
      final onUnlocked = widget.onUnlocked;
      await service.login(token: token!, employeeId: employeeId, pin: pin);
      try {
        await storage.saveLastEmployee(employeeId, name: employee.name);
      } catch (_) {
        // Sesi sudah valid meski pilihan lokal tidak tersimpan.
      }
      authEpoch.bump();
      if (!_deviceRevoked) onUnlocked?.call();
      final storeId = roster?.value?.storeId;
      if (storeId != null && _branchLabel?.firstOrNull != storeId) {
        unawaited(_rememberBranch(container, storeId, token));
      }
    } on DeviceApiException catch (error) {
      if (!mounted) return;
      setState(
        () => _status = error.throttled
            ? _lockedMessage
            : error.unauthorized
            ? 'PIN atau akun tidak dapat diverifikasi.'
            : error.message,
      );
      if (renewSession && error.unauthorized) {
        // device-login juga mengembalikan 401 untuk PIN salah.
        await _reload();
      } else if (error.throttled || error.unauthorized) {
        unawaited(_reload());
      }
    } on PostgrestException {
      if (!mounted) return;
      setState(
        () => _status = verifyCurrent && !renewSession
            ? 'Tidak dapat memeriksa PIN. Coba lagi.'
            : 'Tidak dapat masuk. Periksa koneksi dan coba lagi.',
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _status = verifyCurrent && !renewSession
              ? 'Tidak dapat memeriksa PIN. Periksa koneksi.'
              : 'Tidak dapat masuk. Periksa koneksi dan coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _rememberBranch(
    ProviderContainer container,
    String storeId,
    String token,
  ) async {
    try {
      final branches = await container.read(branchesProvider.future);
      final branch = branches
          .where((branch) => branch.id == storeId)
          .firstOrNull;
      if (branch == null ||
          container.read(deviceTokenProvider).value != token) {
        return;
      }
      await container
          .read(deviceStorageProvider)
          .saveBranchLabel(storeId, branch.organizationName, branch.name);
    } catch (_) {
      // Perangkat lama bisa memakai nama aplikasi sampai label tersimpan.
    }
  }

  Future<void> _forgetDevice() async {
    if (_forgettingDevice) return;
    setState(() {
      _deviceRevoked = true;
      _forgettingDevice = true;
      _status = null;
    });
    final container = ProviderScope.containerOf(context);
    final onUnlocked = widget.onUnlocked;
    try {
      await container.read(deviceStorageProvider).clearRevokedToken();
      if (onUnlocked == null && mounted) context.go('/login');
      container.invalidate(deviceTokenProvider);
      if (onUnlocked != null) {
        await container.read(authNotifierProvider.notifier).signOut();
        onUnlocked();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _status = 'Tidak dapat mengakhiri sesi perangkat.');
      }
    } finally {
      if (mounted) setState(() => _forgettingDevice = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasRoster =
        !_lockMode || ref.watch(deviceTokenProvider).value != null;
    final roster = hasRoster && !_restoring
        ? ref.watch(deviceRosterProvider)
        : const AsyncLoading<DeviceRoster>();
    if (hasRoster) {
      ref.listen(deviceRosterProvider, (_, next) {
        final error = next.error;
        if (!_deviceRevoked &&
            error is DeviceApiException &&
            error.unauthorized) {
          unawaited(_forgetDevice());
        }
      });
      if (_lockMode) {
        ref.listen(isOfflineProvider, (previous, offline) {
          if (previous == true && !offline && !_deviceRevoked) {
            unawaited(_reload());
          }
        });
      }
    }
    final offline = ref.watch(isOfflineProvider);
    final now = DateTime.now();
    _scheduleLockTick(
      roster.isLoading ? const [] : roster.asData?.value.employees ?? const [],
      now,
      offline: offline,
    );
    final label = _branchLabel;
    final storeId = roster.value?.storeId;
    final branchName =
        label?.length == 3 && (storeId == null || storeId == label!.first)
        ? label![2].trim()
        : '';
    final textTheme = Theme.of(context).textTheme;
    final identity = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AuthLogo(showText: false),
        const SizedBox(height: 12),
        if (branchName.isNotEmpty) Text('Cabang', style: textTheme.bodySmall),
        Text(
          branchName.isEmpty ? 'Etoong' : branchName,
          textAlign: TextAlign.center,
          style: textTheme.headlineSmall,
        ),
      ],
    );
    final Widget form;
    if (_deviceRevoked) {
      form = _forgettingDevice
          ? _progress
          : _buildError(onRetry: _forgetDevice);
    } else if (_lockMode) {
      form = _buildLockedForm(
        roster,
        now,
        offline: offline,
        hasRoster: hasRoster,
      );
    } else if (offline && roster.value == null) {
      form = _buildForm(const [], now, offline: true, refreshing: false);
    } else {
      form = roster.when(
        loading: () => _progress,
        error: (error, _) => _buildError(error: error),
        data: (data) {
          if (!roster.isLoading) _checkLastEmployee(data.employees);
          return _buildForm(
            data.employees,
            now,
            offline: offline,
            refreshing: roster.isLoading,
          );
        },
      );
    }
    final tablet = context.isTablet;
    final body = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: tablet ? 880 : 440),
            child: tablet
                ? Row(
                    children: [
                      Expanded(child: identity),
                      const SizedBox(width: 24),
                      Expanded(child: form),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [identity, const SizedBox(height: 24), form],
                  ),
          ),
        ),
      ],
    );
    return SafeArea(
      child: hasRoster && (!_lockMode || !offline) && !_deviceRevoked
          ? RefreshIndicator(onRefresh: _reload, child: body)
          : body,
    );
  }

  static const _progress = Center(
    child: CircularProgressIndicator(semanticsLabel: 'Memuat daftar karyawan'),
  );

  Widget _buildLockedForm(
    AsyncValue<DeviceRoster> roster,
    DateTime now, {
    required bool offline,
    required bool hasRoster,
  }) {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) return _progress;
    final employees = roster.value?.employees ?? const <DeviceEmployee>[];
    final fromRoster = employees
        .where((e) => e.employeeId == userId)
        .firstOrNull;
    final profile = ref.watch(profileProvider).value;
    final saved = _lastEmployeeLabel;
    final current =
        fromRoster ??
        DeviceEmployee(
          employeeId: userId,
          name:
              profile?.fullName ??
              (hasRoster && saved?.id == userId ? saved?.name : null) ??
              'Pengguna',
          locked: false,
        );
    final until = _verifiedLockedUntil;
    final active = until != null && until.isAfter(now)
        ? DeviceEmployee(
            employeeId: userId,
            name: current.name,
            locked: true,
            lockedUntil: until,
            pinIsDefault: current.pinIsDefault,
          )
        : current;
    final sessionEnded = ref.watch(deviceSessionEndedProvider);
    final list = [
      if (fromRoster == null) active,
      for (final employee in employees)
        employee.employeeId == userId ? active : employee,
    ];
    return _buildForm(
      list,
      now,
      offline: offline,
      refreshing: hasRoster && roster.isLoading && !offline,
      current: active,
      canReload: hasRoster,
      rosterError: hasRoster ? roster.error : null,
      showLockOwnerUnlink:
          sessionEnded &&
          hasRoster &&
          roster.asData?.value != null &&
          fromRoster == null,
    );
  }

  Widget _reloadButton({required bool enabled}) => TextButton(
    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    onPressed: enabled ? _reload : null,
    child: const Text('Muat ulang'),
  );

  Future<void> _unlinkOwnerDevice() async {
    if (_forgettingDevice) return;
    if (ref.read(isOfflineProvider)) {
      setState(() {
        _status = 'Sambungkan internet untuk melepas perangkat.';
      });
      return;
    }
    setState(() {
      _forgettingDevice = true;
      _status = null;
    });
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final router = GoRouter.maybeOf(context);
    final onUnlocked = widget.onUnlocked;
    final storeId = ref.read(deviceRosterProvider).asData?.value.storeId;
    try {
      final outcome = await showDialog<
          ({OwnerUnlinkResult result, bool signedIn})>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _OwnerUnlinkDialog(
          onSubmit: (email, password) async {
            final unlinkResult = await container
                .read(deviceServiceProvider)
                .unlinkDeviceAsOwner(
                  email: email,
                  password: password,
                  expectedStoreId: storeId,
                );
            final signedIn = await container
                .read(authNotifierProvider.notifier)
                .signIn(email, password);
            return (result: unlinkResult, signedIn: signedIn);
          },
        ),
      );
      if (outcome == null) return;
      container.invalidate(deviceTokenProvider);
      container.invalidate(deviceRosterProvider);
      if (outcome.result == OwnerUnlinkResult.revokedLocallyOnly) {
        messenger?.showSnackBar(
          const SnackBar(
            content: Text(
              'Cabut juga perangkat ini dari daftar di Pengaturan › Perangkat & kode pasang.',
            ),
          ),
        );
      }
      if (onUnlocked != null) onUnlocked();
      if (outcome.signedIn) {
        router?.go('/business');
      } else {
        router?.go('/login');
      }
    } finally {
      if (mounted) setState(() => _forgettingDevice = false);
    }
  }

  Widget _ownerUnlinkButton() => TextButton(
    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    onPressed: _forgettingDevice ? null : _unlinkOwnerDevice,
    child: const Text(
      'Lepaskan perangkat ini (Pemilik)',
      textAlign: TextAlign.center,
    ),
  );

  Widget _buildForm(
    List<DeviceEmployee> list,
    DateTime now, {
    required bool offline,
    required bool refreshing,
    DeviceEmployee? current,
    bool canReload = true,
    Object? rosterError,
    bool showLockOwnerUnlink = false,
  }) {
    final showOwnerUnlink = !_lockMode || showLockOwnerUnlink;
    final selected =
        list.where((e) => e.employeeId == _selectedId).firstOrNull ?? current;
    if (list.isEmpty && !offline) {
      return Column(
        children: [
          const Text(
            'Belum ada karyawan di cabang ini.',
            textAlign: TextAlign.center,
          ),
          if (!_lockMode) ...[
            const SizedBox(height: 4),
            const Text(
              'Pemilik tidak masuk lewat perangkat kasir. Tambah karyawan '
              'dari HP Pemilik atau lepas perangkat ini.',
              textAlign: TextAlign.center,
            ),
          ],
          _reloadButton(enabled: !refreshing),
          if (!_lockMode) _ownerUnlinkButton(),
        ],
      );
    }

    final rosterRevoked =
        rosterError is DeviceApiException && rosterError.unauthorized;
    final canVerify =
        selected != null && selected.employeeId == current?.employeeId;
    final sessionEnded = _lockMode && ref.watch(deviceSessionEndedProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sessionEnded)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              liveRegion: true,
              child: const Text(
                'Sesi Anda berakhir karena akun ini masuk di perangkat cabang lain. '
                'Masukkan PIN untuk melanjutkan.',
              ),
            ),
          ),
        _EmployeePicker(
          employees: list,
          selected: selected,
          now: now,
          onSelected: list.isEmpty || _loading || refreshing || rosterRevoked
              ? null
              : (employee) {
                  setState(() {
                    _selectedId = employee.employeeId;
                    _selectionVersion++;
                    _status = null;
                  });
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && !offline) _pinFocus.requestFocus();
                  });
                },
        ),
        if (selected?.pinIsDefault == true) const Text('PIN awal: 123456'),
        if (selected?.locked == true)
          Text(_lockCountdown(selected!, now) ?? _lockedMessage),
        if (_lockMode && !offline && refreshing)
          const Text('Memuat daftar karyawan.'),
        if (!offline && rosterError != null)
          const Text('Daftar karyawan tidak dapat dimuat.'),
        if (canReload &&
            (selected?.locked == true || (!offline && rosterError != null)))
          _reloadButton(
            enabled: !offline && !refreshing && !_loading && !rosterRevoked,
          ),
        if (offline)
          Text(
            _lockMode
                ? 'Sambungkan ke internet untuk membuka layar.'
                : 'Sambungkan perangkat ke internet untuk masuk.',
          ),
        const SizedBox(height: 16),
        PinPad(
          key: ValueKey((
            selected?.employeeId,
            offline,
            selected?.locked,
            _selectionVersion,
          )),
          firstDigitFocus: _pinFocus,
          enabled:
              !offline &&
              !rosterRevoked &&
              selected != null &&
              !selected.locked &&
              (canVerify || (!refreshing && rosterError == null)),
          submitOnComplete: true,
          onPinSubmitted: (pin) => _submitPin(selected, pin),
          isLoading: _loading,
          statusMessage: selected?.locked == true ? null : _status,
          onStatusShown: () => setState(() => _status = null),
        ),
        if (showOwnerUnlink) ...[
          const SizedBox(height: 8),
          _ownerUnlinkButton(),
        ],
      ],
    );
  }

  Widget _buildError({Object? error, VoidCallback? onRetry}) {
    final api = error is DeviceApiException ? error : null;
    return Column(
      children: [
        const SizedBox(height: 32),
        Text(
          _status ??
              api?.message ??
              'Daftar nama tidak dapat dimuat. Periksa koneksi.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        if (api?.unauthorized != true)
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: onRetry ?? _reload,
            child: const Text('Coba lagi'),
          ),
        if (!_lockMode) ...[
          const SizedBox(height: 8),
          _ownerUnlinkButton(),
        ],
      ],
    );
  }
}

class _EmployeePicker extends StatefulWidget {
  const _EmployeePicker({
    required this.employees,
    required this.selected,
    required this.now,
    required this.onSelected,
  });

  final List<DeviceEmployee> employees;
  final DeviceEmployee? selected;
  final DateTime now;
  final ValueChanged<DeviceEmployee>? onSelected;

  @override
  State<_EmployeePicker> createState() => _EmployeePickerState();
}

class _EmployeePickerState extends State<_EmployeePicker> {
  final _field = GlobalKey();
  String _query = '';
  double _anchorBottom = 0;

  double get _viewportBottom {
    // Scaffold and SafeArea consume the insets, but the menu uses the overlay.
    final view = View.of(context);
    return MediaQuery.sizeOf(context).height -
        (view.padding.bottom + view.viewInsets.bottom) / view.devicePixelRatio;
  }

  Future<void> _toggle(MenuController controller) async {
    if (controller.isOpen) {
      controller.close();
      return;
    }
    final field = _field.currentContext!;
    final box = field.findRenderObject()! as RenderBox;
    if (_viewportBottom - box.localToGlobal(Offset(0, box.size.height)).dy <
        144) {
      await Scrollable.ensureVisible(field, alignment: 0.05);
    }
    if (!mounted || !field.mounted || widget.onSelected == null) return;
    final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
    setState(() {
      _anchorBottom = bottom;
      _query = '';
    });
    controller.open(position: Offset(0, box.size.height));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final height = (_viewportBottom - _anchorBottom - 8).clamp(96.0, 240.0);
      final matches = widget.employees.where(
        (employee) => employee.name.toLowerCase().contains(_query),
      );
      return MenuAnchor(
        crossAxisUnconstrained: false,
        style: MenuStyle(
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          minimumSize: WidgetStatePropertyAll(Size(width, 0)),
          maximumSize: WidgetStatePropertyAll(Size(width, height)),
        ),
        builder: (context, controller, _) => OutlinedButton(
          key: _field,
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: widget.onSelected == null
              ? null
              : () => _toggle(controller),
          child: Row(
            children: [
              Expanded(child: Text(widget.selected?.name ?? 'Pilih Karyawan')),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
        menuChildren: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              decoration: const InputDecoration(labelText: 'Cari karyawan'),
              onChanged: (text) =>
                  setState(() => _query = text.trim().toLowerCase()),
            ),
          ),
          if (matches.isEmpty)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('Tidak ada karyawan yang cocok.'),
            ),
          for (final employee in matches)
            MenuItemButton(
              style: MenuItemButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              trailingIcon: employee.employeeId == widget.selected?.employeeId
                  ? const Icon(Icons.check, semanticLabel: 'Terpilih')
                  : null,
              onPressed: employee.locked || widget.onSelected == null
                  ? null
                  : () => widget.onSelected!(employee),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(employee.name),
                  if (employee.locked)
                    Text(_lockCountdown(employee, widget.now) ?? 'Terkunci'),
                ],
              ),
            ),
        ],
      );
    },
  );
}

final _ownerEmailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

class _OwnerUnlinkDialog extends StatefulWidget {
  const _OwnerUnlinkDialog({required this.onSubmit});

  final Future<({OwnerUnlinkResult result, bool signedIn})> Function(
    String email,
    String password,
  )
  onSubmit;

  @override
  State<_OwnerUnlinkDialog> createState() => _OwnerUnlinkDialogState();
}

class _OwnerUnlinkDialogState extends State<_OwnerUnlinkDialog> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (_formKey.currentState?.validate() != true) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final result = await widget.onSubmit(
        _emailController.text.trim(),
        _passwordController.text,
      );
      if (mounted) Navigator.of(context).pop(result);
    } on DeviceOwnerUnlinkException catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorText = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorText = 'Tidak dapat melepas perangkat. Coba lagi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AlertDialog(
      scrollable: true,
      title: const Text('Lepaskan perangkat ini (Pemilik)'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Masukkan email dan kata sandi akun Pemilik cabang ini untuk '
                'mencabut perangkat dan kembali ke Ringkasan Usaha.',
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _emailController,
                enabled: !_submitting,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'Email Pemilik',
                  hintText: 'pemilik@usaha.com',
                ),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty || !_ownerEmailPattern.hasMatch(trimmed)) {
                    return 'Masukkan email Pemilik yang valid.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _passwordController,
                enabled: !_submitting,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: const InputDecoration(labelText: 'Kata sandi'),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Masukkan kata sandi Pemilik.';
                  }
                  return null;
                },
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _errorText!,
                    style: TextStyle(color: colorScheme.error),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Lepas perangkat'),
        ),
      ],
    );
  }
}
