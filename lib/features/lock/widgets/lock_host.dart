import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../providers/auth_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../devices/providers/device_providers.dart';
import '../../pin/providers/pin_providers.dart';
import '../../pin/widgets/pin_pad.dart';
import '../providers/lock_provider.dart';

/// Menutup shell dengan gembok setelah tidak ada interaksi.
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
  });

  final Widget child;
  final bool enabled;
  final bool allowManualLock;
  final bool guardRestoredSession;

  @override
  ConsumerState<LockHost> createState() => _LockHostState();
}

class _LockHostState extends ConsumerState<LockHost>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _inForeground = true;
  bool _startupUnlocked = false;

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
    WidgetsBinding.instance.addPostFrameCallback((_) => _restart());
  }

  @override
  void didUpdateWidget(covariant LockHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled != oldWidget.enabled) _restart();
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent) _restart();
    return false;
  }

  @override
  void dispose() {
    _timer?.cancel();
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
    final locked =
        (startup.value == true && !_startupUnlocked) ||
        (ref.watch(lockProvider) && (widget.enabled || widget.allowManualLock));
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _restart(),
      onPointerSignal: (_) => _restart(),
      child: Stack(
        children: [
          ExcludeFocus(
            excluding: pending || locked,
            child: Offstage(offstage: pending || locked, child: widget.child),
          ),
          if (startup.hasError)
            Positioned.fill(
              child: Material(
                child: Center(
                  child: SafeArea(
                    child: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () =>
                          ref.invalidate(restoredDeviceSessionProvider),
                      child: const Text(
                        'Sesi belum dapat diperiksa. Coba lagi.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
            )
          else if (pending)
            const Positioned.fill(
              child: Material(
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else if (locked)
            Positioned.fill(
              child: Navigator(
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (_) => _LockOverlay(onUnlocked: _unlock),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LockOverlay extends ConsumerStatefulWidget {
  const _LockOverlay({required this.onUnlocked});

  final VoidCallback onUnlocked;

  @override
  ConsumerState<_LockOverlay> createState() => _LockOverlayState();
}

class _LockOverlayState extends ConsumerState<_LockOverlay> {
  String? _status;
  bool _loading = false;
  DateTime? _lockedUntil;
  Timer? _lockTick;

  @override
  void dispose() {
    _lockTick?.cancel();
    super.dispose();
  }

  Future<void> _unlock(String pin) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _status = null;
    });
    try {
      final result = await ref.read(pinRepositoryProvider).verify(pin);
      if (!mounted) return;
      if (result.ok) {
        widget.onUnlocked();
        return;
      }
      setState(() {
        _status = result.message;
        _lockedUntil = result.lockedUntil;
      });
      if (_lockedUntil != null) {
        _lockTick?.cancel();
        _lockTick = Timer.periodic(const Duration(seconds: 1), (timer) {
          setState(() {
            if (!_lockedUntil!.isAfter(DateTime.now())) {
              _lockedUntil = null;
              _status = null;
              timer.cancel();
            }
          });
        });
      }
    } on PostgrestException catch (error) {
      if (!mounted) return;
      if (error.code == '42501' &&
          error.message == 'Sesi perangkat sudah dicabut') {
        final container = ProviderScope.containerOf(context);
        try {
          await container.read(deviceStorageProvider).clearToken();
        } catch (_) {
          // Still sign out. A revoked device token cannot fetch the roster.
        }
        container.invalidate(deviceTokenProvider);
        await _switchUser(revoked: true);
      } else {
        setState(() => _status = 'Tidak dapat memeriksa PIN. Coba lagi.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _status = 'Tidak dapat memeriksa PIN. Periksa koneksi.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _switchUser({bool revoked = false}) async {
    if (!mounted ||
        (!revoked &&
            (_loading ||
                ref.read(isOfflineProvider) ||
                ref.read(deviceTokenProvider).asData?.value == null))) {
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(authNotifierProvider.notifier).signOut();
      if (mounted) widget.onUnlocked();
    } catch (_) {
      if (mounted) setState(() => _status = 'Tidak dapat keluar. Coba lagi.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = ref.watch(profileProvider).value?.fullName ?? 'Pengguna';
    final offline = ref.watch(isOfflineProvider);
    final canSwitch = ref.watch(deviceTokenProvider).asData?.value != null;
    final until = _lockedUntil;
    final seconds = until?.difference(DateTime.now()).inSeconds ?? 0;

    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline_rounded, size: 36),
                const SizedBox(height: 12),
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Layar terkunci. Masukkan PIN untuk melanjutkan.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                if (offline)
                  const Text('Sambungkan ke internet untuk membuka layar.')
                else if (until != null)
                  Text(
                    'PIN terkunci. Coba lagi dalam ${(seconds / 60).ceil()} menit.',
                  )
                else
                  PinPad(
                    onPinSubmitted: _unlock,
                    submitOnComplete: true,
                    isLoading: _loading,
                    statusMessage: _status,
                  ),
                if (_status != null && (offline || until != null))
                  Text(_status!, textAlign: TextAlign.center),
                if (canSwitch) ...[
                  const SizedBox(height: 12),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: offline || _loading ? null : _switchUser,
                    child: const Text('Ganti pengguna'),
                  ),
                  if (offline)
                    const Text(
                      'Ganti pengguna butuh koneksi.',
                      textAlign: TextAlign.center,
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
