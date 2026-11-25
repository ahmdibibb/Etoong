import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../devices/providers/device_connect_provider.dart';
import '../../devices/providers/device_providers.dart';
import '../models/business_onboarding.dart';
import '../providers/bootstrap_provider.dart';
import '../providers/business_onboarding_provider.dart';

/// Persiapan sistem otomatis: dua tahap bootstrap yang sudah ada, tanpa tombol
/// mulai. Tombol hanya muncul bila ada tahap yang gagal.
class SystemPreparationScreen extends ConsumerStatefulWidget {
  const SystemPreparationScreen({super.key});

  @override
  ConsumerState<SystemPreparationScreen> createState() =>
      _SystemPreparationScreenState();
}

class _SystemPreparationScreenState
    extends ConsumerState<SystemPreparationScreen> {
  /// Toko sudah selesai onboarding; hanya perangkat ini yang belum memuat
  /// data (akun lama, perangkat baru, atau pasang ulang). Dibaca sekali di
  /// awal karena status onboarding berubah selama persiapan berjalan.
  bool? _deviceOnlyValue;

  bool get _deviceOnly => _deviceOnlyValue ?? false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  /// Wizard menutup dengan layar sukses; router lalu memindahkan ke sambung
  /// perangkat. Perangkat saja langsung masuk ke aplikasi.
  void _finished() {
    if (_deviceOnly) return;
    _openDeviceConnect();
  }

  Future<void> _openDeviceConnect() async {
    final token = await ref.read(deviceTokenProvider.future);
    if (!mounted) return;
    final connect = ref.read(deviceConnectProvider.notifier);
    if (token == null) {
      connect.start(setup: true);
    } else {
      connect.clear();
    }
    context.go('/setup-complete');
  }

  Future<void> _run({bool failedOnly = false}) async {
    // Status diambil sebelum persiapan berjalan: selama persiapan status
    // onboarding sempat dimuat ulang dan nilainya tidak tersedia sesaat.
    final onboarding = await ref.read(businessOnboardingProvider.future);
    _deviceOnlyValue ??= onboarding?.step == BusinessSetupStep.ready;
    if (!mounted) return;
    final complete = await ref
        .read(bootstrapProvider.notifier)
        .run(failedOnly: failedOnly);
    if (!mounted) return;
    if (complete) _finished();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(bootstrapProvider, (_, next) {
      if (next.isComplete && mounted) _finished();
    });
    final step = ref.watch(businessOnboardingProvider).value?.step;
    if (step != null) _deviceOnlyValue ??= step == BusinessSetupStep.ready;
    final state = ref.watch(bootstrapProvider);
    final percent = (state.progress * 100).round();
    final completeCount = state.tasks
        .where((task) => task.status == BootstrapTaskStatus.complete)
        .length;

    return Scaffold(
      body: SafeArea(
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
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Card(
                    child: Padding(
                      padding: EdgeInsets.all(wide ? 32 : 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!_deviceOnly) ...[
                            Text(
                              'Langkah 2 dari 2',
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(color: AppColors.textSecondary),
                            ),
                            const SizedBox(height: 4),
                          ],
                          Text(
                            _deviceOnly
                                ? 'Menyiapkan perangkat ini'
                                : 'Persiapan sistem',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _deviceOnly
                                ? 'Data usaha Anda sudah tersimpan. Aplikasi '
                                      'hanya mengunduhnya ke perangkat ini, lalu '
                                      'masuk sendiri setelah selesai.'
                                : 'Data wajib disinkronkan untuk perangkat ini. '
                                      'Halaman berpindah sendiri setelah selesai.',
                          ),
                          const SizedBox(height: 24),
                          Semantics(
                            label: 'Progres persiapan $percent persen',
                            value: '$percent%',
                            child: LinearProgressIndicator(
                              value: state.progress,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '$percent% • $completeCount dari ${state.tasks.length} tahap',
                          ),
                          const SizedBox(height: 16),
                          for (final task in state.tasks)
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _statusIcon(task.status),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(task.label),
                                          if (task.error != null)
                                            Text(
                                              task.error!,
                                              style: const TextStyle(
                                                color: AppColors.error,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (state.hasFailure) ...[
                            const SizedBox(height: 16),
                            const Text(
                              'Sebagian tahap belum selesai. Periksa koneksi '
                              'lalu ulangi tahap yang gagal.',
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 48,
                              child: ElevatedButton.icon(
                                onPressed: state.isRunning
                                    ? null
                                    : () => _run(failedOnly: true),
                                icon: const Icon(Icons.refresh),
                                label: const Text('Ulangi tahap yang gagal'),
                              ),
                            ),
                          ],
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
    );
  }

  Widget _statusIcon(BootstrapTaskStatus status) => switch (status) {
    BootstrapTaskStatus.pending => const Icon(Icons.radio_button_unchecked),
    BootstrapTaskStatus.running => const Padding(
      padding: EdgeInsets.only(top: 4),
      child: SizedBox.square(
        dimension: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
    BootstrapTaskStatus.complete => const Icon(
      Icons.check_circle,
      color: AppColors.success,
    ),
    BootstrapTaskStatus.failed => const Icon(
      Icons.error_outline,
      color: AppColors.error,
    ),
  };
}
