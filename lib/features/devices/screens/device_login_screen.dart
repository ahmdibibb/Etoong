import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../screens/auth/widgets/auth_logo.dart';
import '../../../utils/responsive.dart';
import '../models/device_models.dart';
import '../providers/device_providers.dart';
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

/// Masuk dengan nama + PIN pada perangkat yang sudah terdaftar.
class DeviceLoginScreen extends ConsumerStatefulWidget {
  const DeviceLoginScreen({super.key});

  @override
  ConsumerState<DeviceLoginScreen> createState() => _DeviceLoginScreenState();
}

class _DeviceLoginScreenState extends ConsumerState<DeviceLoginScreen> {
  String? _selectedId;
  final _pinFocus = FocusNode(debugLabel: 'Digit pertama PIN');
  int _selectionVersion = 0;
  String? _lastId;
  List<String>? _branchLabel;
  bool _restoring = true;
  String? _status;
  bool _loading = false;
  Timer? _lockTimer;
  DateTime? _lastLockRefresh;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_restore());
      if (!ref.read(deviceRosterProvider).isLoading) unawaited(_reload());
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
    try {
      last = await storage.readLastEmployee();
      label = await storage.readBranchLabel();
    } catch (_) {
      // Pilihan lokal bukan syarat masuk.
    }
    if (!mounted) return;
    setState(() {
      _selectedId = _lastId = last;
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
    var hasCountdown = false;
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
    if (refreshAt == null) return;
    final remaining = refreshAt.difference(now);
    const second = Duration(seconds: 1);
    final interval = hasCountdown && remaining > second ? second : remaining;
    _lockTimer = Timer(interval, () {
      final tick = DateTime.now();
      final refresh = !offline && !tick.isBefore(refreshAt);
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

  Future<void> _submitPin(String pin) async {
    final roster = ref.read(deviceRosterProvider);
    final employee = roster.asData?.value.employees
        .where((e) => e.employeeId == _selectedId)
        .firstOrNull;
    final token = ref.read(deviceTokenProvider).value;
    if (_loading ||
        roster.isLoading ||
        employee == null ||
        employee.locked ||
        token == null ||
        ref.read(isOfflineProvider)) {
      return;
    }

    setState(() {
      _loading = true;
      _status = null;
    });
    final service = ref.read(deviceServiceProvider);
    final storage = ref.read(deviceStorageProvider);
    final container = ProviderScope.containerOf(context);
    final authEpoch = ref.read(authEpochProvider.notifier);
    try {
      await service.login(
        token: token,
        employeeId: employee.employeeId,
        pin: pin,
      );
      try {
        await storage.saveLastEmployee(employee.employeeId);
      } catch (_) {
        // Sesi sudah valid meski pilihan lokal tidak tersimpan.
      }
      authEpoch.bump();
      final storeId = roster.value?.storeId;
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
      if (error.throttled || error.unauthorized) unawaited(_reload());
    } catch (_) {
      if (mounted) {
        setState(
          () => _status = 'Tidak dapat masuk. Periksa koneksi dan coba lagi.',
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
    final container = ProviderScope.containerOf(context);
    try {
      await container.read(deviceStorageProvider).clearToken();
    } catch (_) {
      if (mounted) {
        setState(() => _status = 'Token tidak dapat dihapus dari perangkat.');
      }
      return;
    }
    if (mounted) context.go('/login');
    container.invalidate(deviceTokenProvider);
  }

  @override
  Widget build(BuildContext context) {
    final roster = _restoring
        ? const AsyncLoading<DeviceRoster>()
        : ref.watch(deviceRosterProvider);
    ref.listen(deviceRosterProvider, (_, next) {
      final error = next.error;
      if (error is DeviceApiException && error.unauthorized) _forgetDevice();
    });
    final offline = ref.watch(isOfflineProvider);
    final now = DateTime.now();
    _scheduleLockTick(
      roster.isLoading ? const [] : roster.asData?.value.employees ?? const [],
      now,
      offline: offline,
    );
    final label = _branchLabel;
    final storeId = roster.value?.storeId;
    final hasLabel =
        label?.length == 3 && (storeId == null || storeId == label!.first);
    final identity = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AuthLogo(showText: false),
        const SizedBox(height: 12),
        Text(
          hasLabel && label![1].isNotEmpty ? label[1] : 'Etoong',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        if (hasLabel && label![2].isNotEmpty)
          Text(label[2], textAlign: TextAlign.center),
      ],
    );
    final form = roster.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _buildError(error),
      data: (data) {
        final list = data.employees;
        if (!roster.isLoading) _checkLastEmployee(list);
        return _buildForm(
          list,
          now,
          offline: offline,
          refreshing: roster.isLoading,
        );
      },
    );
    final tablet = context.isTablet;
    return Scaffold(
      appBar: AppBar(title: const Text('Masuk')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _reload,
          child: ListView(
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
                          children: [
                            identity,
                            const SizedBox(height: 24),
                            form,
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildForm(
    List<DeviceEmployee> list,
    DateTime now, {
    required bool offline,
    required bool refreshing,
  }) {
    final selected = list.where((e) => e.employeeId == _selectedId).firstOrNull;
    if (list.isEmpty) {
      return Column(
        children: [
          const Text(
            'Belum ada karyawan di cabang ini.',
            textAlign: TextAlign.center,
          ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: refreshing ? null : _reload,
            child: const Text('Muat ulang'),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _EmployeePicker(
          employees: list,
          selected: selected,
          now: now,
          onSelected: _loading || refreshing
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
        if (selected?.locked == true) ...[
          Text(_lockCountdown(selected!, now) ?? _lockedMessage),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: offline || refreshing ? null : _reload,
            child: const Text('Muat ulang'),
          ),
        ],
        if (offline)
          const Text('Sambungkan perangkat ke internet untuk masuk.'),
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
              !offline && !refreshing && selected != null && !selected.locked,
          submitOnComplete: true,
          onPinSubmitted: _submitPin,
          isLoading: _loading,
          statusMessage: selected?.locked == true ? null : _status,
          onStatusShown: () => setState(() => _status = null),
        ),
      ],
    );
  }

  Widget _buildError(Object error) {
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
            onPressed: _reload,
            child: const Text('Coba lagi'),
          ),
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

  double get _viewportBottom =>
      MediaQuery.sizeOf(context).height -
      MediaQuery.viewInsetsOf(context).bottom -
      MediaQuery.viewPaddingOf(context).bottom;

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
