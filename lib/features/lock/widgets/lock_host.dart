import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_access.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/orientation.dart';
import '../../../widgets/startup_status.dart';
import '../../devices/providers/device_providers.dart';
import '../../devices/widgets/employee_pin_entry_panel.dart';
import '../providers/lock_provider.dart';

/// Menutup shell dengan layar masuk setelah tidak ada interaksi.
///
/// Timer berhenti saat offline atau aplikasi tidak di depan; saat kembali,
/// hitungan dimulai dari nol. State layar di bawahnya tidak dibuang.
class LockHost extends ConsumerStatefulWidget {
  const LockHost({
    super.key,
    required this.child,
    this.enabled = true,
    this.allowManualLock = false,
    this.guardRestoredSession = false,
    this.accessCheckFailed = false,
    this.backButtonDispatcher,
    this.deviceLoginVisible = false,
    this.wideLayoutVisible = false,
  });

  final Widget child;
  final bool enabled;
  final bool allowManualLock;
  final bool guardRestoredSession;
  final bool accessCheckFailed;
  final BackButtonDispatcher? backButtonDispatcher;
  final bool deviceLoginVisible;
  final bool wideLayoutVisible;

  @override
  ConsumerState<LockHost> createState() => _LockHostState();
}

class _LockHostState extends ConsumerState<LockHost>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _inForeground = true;
  bool _startupUnlocked = false;
  bool _blocksBack = false;
  bool _landscapeOrientation = false;
  ChildBackButtonDispatcher? _backGuard;

  Future<bool> _handleBack() async => _blocksBack;

  void _setLandscapeOrientation(bool landscape) {
    if (_landscapeOrientation == landscape) return;
    _landscapeOrientation = landscape;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _landscapeOrientation != landscape) return;
      unawaited(
        OrientationPolicy.apply(View.of(context), landscape: landscape),
      );
    });
  }

  void _attachBackGuard() {
    final parent = widget.backButtonDispatcher;
    if (!mounted || parent == null) return;
    _backGuard = parent.createChildBackButtonDispatcher()
      ..addCallback(_handleBack)
      ..takePriority();
  }

  void _detachBackGuard() {
    final guard = _backGuard;
    if (guard == null) return;
    guard.parent.forget(guard);
    guard.removeCallback(_handleBack);
    _backGuard = null;
  }

  void _unlock() {
    if (!mounted) return;
    setState(() => _startupUnlocked = true);
    ref.read(lockProvider.notifier).unlock();
    _restart();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _inForeground = state == null || state == AppLifecycleState.resumed;
    HardwareKeyboard.instance.addHandler(_onKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _restart();
      _attachBackGuard();
    });
  }

  @override
  void didUpdateWidget(covariant LockHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled != oldWidget.enabled) _restart();
    if (widget.backButtonDispatcher != oldWidget.backButtonDispatcher) {
      _detachBackGuard();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_backGuard == null) _attachBackGuard();
      });
    }
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent) _restart();
    return false;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _detachBackGuard();
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inForeground = state == AppLifecycleState.resumed;
    if (_inForeground) {
      _restart();
    } else {
      _timer?.cancel();
    }
  }

  void _restart() {
    _timer?.cancel();
    if (!mounted || !_inForeground || !widget.enabled) return;
    if (ref.read(lockProvider)) return;
    if (ref.read(isOfflineProvider)) return;
    final minutes = ref.read(settingsProvider).autoLockMinutes;
    if (minutes <= 0) return;
    _timer = Timer(Duration(minutes: minutes), () {
      if (mounted) ref.read(lockProvider.notifier).lock();
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(isOfflineProvider, (_, offline) {
      if (offline) {
        _timer?.cancel();
      } else {
        _restart();
      }
    });
    ref.listen(
      settingsProvider.select((settings) => settings.autoLockMinutes),
      (_, _) => _restart(),
    );
    ref.listen(lockProvider, (_, locked) {
      if (locked) {
        _timer?.cancel();
      } else {
        _restart();
      }
    });

    final startup = widget.guardRestoredSession
        ? ref.watch(restoredDeviceSessionProvider)
        : const AsyncData(false);
    final pending = startup.isLoading || startup.hasError;
    if (startup.value == true &&
        !_startupUnlocked &&
        ref.watch(currentUserIdProvider) == null) {
      _startupUnlocked = true;
    }
    final restoredLocked = startup.value == true && !_startupUnlocked;
    final locked =
        restoredLocked ||
        (ref.watch(lockProvider) && (widget.enabled || widget.allowManualLock));
    final accessError = restoredLocked && widget.accessCheckFailed;
    _setLandscapeOrientation(
      locked || widget.deviceLoginVisible || widget.wideLayoutVisible,
    );
    _blocksBack = pending || locked;
    return PopScope(
      canPop: !_blocksBack,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _restart(),
        onPointerSignal: (_) => _restart(),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeFocus(
              excluding: pending || locked,
              child: Offstage(offstage: pending || locked, child: widget.child),
            ),
            if (pending)
              Positioned.fill(
                child: Material(
                  child: startup.isLoading
                      ? const StartupStatus(message: 'Memeriksa sesi…')
                      : StartupStatus(
                          message: 'Sesi belum dapat diperiksa.',
                          onRetry: () {
                            final auth = ref.read(authStateProvider);
                            if (auth.isLoading || auth.hasError) {
                              ref.invalidate(authStateProvider);
                            }
                            ref.invalidate(deviceTokenProvider);
                            ref.invalidate(restoredDeviceSessionProvider);
                          },
                        ),
                ),
              )
            else if (accessError)
              Positioned.fill(
                child: Material(
                  child: StartupStatus(
                    message: 'Status akun belum dapat dimuat. Periksa koneksi.',
                    onRetry: () => retryAppAccess(ref),
                  ),
                ),
              )
            else if (locked)
              Positioned.fill(
                child: Navigator(
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      body: EmployeePinEntryPanel(onUnlocked: _unlock),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
