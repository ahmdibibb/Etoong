import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers/bootstrap_provider.dart';

class InitialSetupScreen extends ConsumerStatefulWidget {
  const InitialSetupScreen({super.key});

  @override
  ConsumerState<InitialSetupScreen> createState() => _InitialSetupScreenState();
}

class _InitialSetupScreenState extends ConsumerState<InitialSetupScreen> {
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run({bool failedOnly = false}) async {
    final complete = await ref
        .read(bootstrapProvider.notifier)
        .run(failedOnly: failedOnly);
    if (complete && mounted) context.go('/setup-complete');
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bootstrapProvider);
    final percent = (state.progress * 100).round();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Persiapan sistem',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Kami menyinkronkan data wajib untuk perangkat ini. '
                        'Aset gambar yang sudah ada di aplikasi tidak diunduh ulang.',
                      ),
                      const SizedBox(height: 24),
                      Semantics(
                        label: 'Progres persiapan $percent persen',
                        value: '$percent%',
                        child: LinearProgressIndicator(value: state.progress),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '$percent% • ${state.tasks.where((task) => task.status == BootstrapTaskStatus.complete).length}/${state.tasks.length} tahap',
                      ),
                      const SizedBox(height: 20),
                      for (final task in state.tasks)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: _statusIcon(task.status),
                          title: Text(task.label),
                          subtitle: task.error == null
                              ? null
                              : Text(
                                  task.error!,
                                  style: const TextStyle(color: Colors.red),
                                ),
                        ),
                      if (state.hasFailure) ...[
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 48,
                          child: ElevatedButton.icon(
                            onPressed: state.isRunning
                                ? null
                                : () => _run(failedOnly: true),
                            icon: const Icon(Icons.refresh),
                            label: const Text('Coba lagi tahap yang gagal'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusIcon(BootstrapTaskStatus status) => switch (status) {
    BootstrapTaskStatus.pending => const Icon(Icons.radio_button_unchecked),
    BootstrapTaskStatus.running => const SizedBox.square(
      dimension: 24,
      child: CircularProgressIndicator(strokeWidth: 2),
    ),
    BootstrapTaskStatus.complete => const Icon(
      Icons.check_circle,
      color: Colors.green,
    ),
    BootstrapTaskStatus.failed => const Icon(Icons.error, color: Colors.red),
  };
}
