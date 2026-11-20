import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../devices/providers/device_providers.dart';

/// Layar sukses: pengalihan otomatis dibatalkan oleh interaksi apa pun dan
/// tombol lanjut tetap tersedia supaya tidak bergantung pada waktu.
class SetupCompleteScreen extends ConsumerStatefulWidget {
  const SetupCompleteScreen({super.key, this.onNavigate});

  /// Pengait uji: menerima tujuan alih-alih memanggil router langsung.
  final void Function(String location)? onNavigate;

  static const autoRedirect = Duration(milliseconds: 2500);

  @override
  ConsumerState<SetupCompleteScreen> createState() =>
      _SetupCompleteScreenState();
}

class _SetupCompleteScreenState extends ConsumerState<SetupCompleteScreen> {
  Timer? _timer;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(SetupCompleteScreen.autoRedirect, _goToDashboard);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _goTo(String location) {
    if (_navigated || !mounted) return;
    _navigated = true;
    final handler = widget.onNavigate;
    if (handler != null) {
      handler(location);
      return;
    }
    context.go(location);
  }

  void _goToDashboard() => _goTo('/dashboard');

  void _openDevices() {
    _cancelTimer();
    _goTo('/settings/perangkat');
  }

  bool _showDeviceButton() {
    if (!canWidget(ref, Perm.storeSettings)) return false;
    final devices = ref.watch(registeredDevicesProvider).value;
    return devices != null && devices.isEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final showDevice = _showDeviceButton();
    return Scaffold(
      body: SafeArea(
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _cancelTimer(),
          onPointerSignal: (_) => _cancelTimer(),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 760;
              return Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 40 : 20,
                    24,
                    wide ? 40 : 20,
                    32,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Card(
                      child: Padding(
                        padding: EdgeInsets.all(wide ? 32 : 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Icon(
                              Icons.check_circle_rounded,
                              color: AppColors.success,
                              size: 64,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Sistem siap dipakai',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Profil usaha dan data wajib sudah tersimpan. '
                              'Anda dapat mulai menambahkan produk pertama.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 24),
                            SizedBox(
                              height: 50,
                              child: ElevatedButton(
                                onPressed: () {
                                  _cancelTimer();
                                  _goToDashboard();
                                },
                                child: const Text('Lanjut ke dashboard'),
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (showDevice) ...[
                              SizedBox(
                                height: 48,
                                child: OutlinedButton.icon(
                                  onPressed: _openDevices,
                                  icon: const Icon(
                                    Icons.phonelink_lock_outlined,
                                    size: 20,
                                  ),
                                  label: const Text(
                                    'Daftarkan perangkat ini',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                            SizedBox(
                              height: 48,
                              child: TextButton(
                                onPressed: () {
                                  _cancelTimer();
                                  _goToDashboard();
                                },
                                child: const Text('Lewati'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}