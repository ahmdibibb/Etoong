import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../providers/bootstrap_provider.dart';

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
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run({bool failedOnly = false}) async {
    final complete = await ref
        .read(bootstrapProvider.notifier)
        .run(failedOnly: failedOnly);
    if (!mounted) return;
    if (complete) context.go('/setup-complete');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(bootstrapProvider, (_, next) {
      if (next.isComplete && mounted) context.go('/setup-complete');
    });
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
                padding: EdgeInsets.fromLTRB(wide ? 40 : 20, 24, wide ? 40 : 20, 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Card(
                    child: Padding(
                      padding: EdgeInsets.all(wide ? 32 : 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Langkah 2 dari 2',
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(color: AppColors.textSecondary),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Persiapan sistem',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Data wajib disinkronkan untuk perangkat ini. '
                            'Halaman berpindah sendiri setelah selesai.',
                          ),
                          const SizedBox(height: 24),
                          Semantics(
                            label: 'Progres persiapan $percent persen',
                            value: '$percent%',
                            child: LinearProgressIndicator(value: state.progress),
                          ),
                          const SizedBox(height: 8),
                          Text('$percent% • $completeCount dari ${state.tasks.length} tahap'),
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