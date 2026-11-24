import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../utils/app_error_message.dart';
import '../../../providers/auth_provider.dart';
import '../models/business_onboarding.dart';
import 'business_onboarding_provider.dart';
import '../services/bootstrap_service.dart';

enum BootstrapTaskStatus { pending, running, complete, failed }

class BootstrapTaskState {
  const BootstrapTaskState({
    required this.id,
    required this.label,
    this.status = BootstrapTaskStatus.pending,
    this.error,
  });

  final String id;
  final String label;
  final BootstrapTaskStatus status;
  final String? error;

  BootstrapTaskState copyWith({
    BootstrapTaskStatus? status,
    String? error,
    bool clearError = false,
  }) {
    return BootstrapTaskState(
      id: id,
      label: label,
      status: status ?? this.status,
      error: clearError ? null : error ?? this.error,
    );
  }
}

class BootstrapState {
  const BootstrapState({
    required this.tasks,
    this.isRunning = false,
    this.isComplete = false,
  });

  final List<BootstrapTaskState> tasks;
  final bool isRunning;
  final bool isComplete;

  double get progress {
    if (tasks.isEmpty) return 0;
    final complete = tasks
        .where((task) => task.status == BootstrapTaskStatus.complete)
        .length;
    return complete / tasks.length;
  }

  bool get hasFailure =>
      tasks.any((task) => task.status == BootstrapTaskStatus.failed);

  BootstrapState copyWith({
    List<BootstrapTaskState>? tasks,
    bool? isRunning,
    bool? isComplete,
  }) {
    return BootstrapState(
      tasks: tasks ?? this.tasks,
      isRunning: isRunning ?? this.isRunning,
      isComplete: isComplete ?? this.isComplete,
    );
  }
}

final bootstrapServiceProvider = Provider<BootstrapService>(
  (ref) => BootstrapService(),
);

const _initialBootstrapState = BootstrapState(
  tasks: [
    BootstrapTaskState(
      id: BootstrapService.taskProfile,
      label: 'Memvalidasi profil pemilik',
    ),
    BootstrapTaskState(
      id: BootstrapService.taskStore,
      label: 'Menyinkronkan konfigurasi usaha',
    ),
  ],
);

class BootstrapNotifier extends Notifier<BootstrapState> {
  /// Pengguna dan toko yang dilayani [state] saat ini.
  ///
  /// Provider ini hidup selama aplikasi berjalan, sedangkan hasil tahap
  /// disimpan per pengguna dan toko di [BootstrapService]. Tanpa kunci ini,
  /// tahap yang selesai untuk cabang sebelumnya terbawa ke cabang berikutnya:
  /// `markReady` lalu gagal karena cache toko baru belum lengkap, dan tombol
  /// ulang hanya menjalankan tahap yang gagal sehingga tidak pernah pulih.
  String? _scope;

  @override
  BootstrapState build() => _initialBootstrapState;

  Future<bool> run({bool failedOnly = false}) async {
    if (state.isRunning) return false;
    final user = ref.read(currentUserProvider);
    final onboarding = ref.read(businessOnboardingProvider).value;
    if (user == null || onboarding == null) return false;

    final scope = '${user.id}:${onboarding.storeId}';
    if (_scope != scope) {
      _scope = scope;
      state = _initialBootstrapState;
      failedOnly = false;
    }

    final selected = state.tasks.where((task) {
      if (!failedOnly) {
        return task.status != BootstrapTaskStatus.complete;
      }
      return task.status == BootstrapTaskStatus.failed;
    }).toList();
    if (selected.isEmpty &&
        state.tasks.every(
          (task) => task.status == BootstrapTaskStatus.complete,
        )) {
      return _finish(user.id, onboarding.storeId);
    }

    state = state.copyWith(isRunning: true);
    for (final task in selected) {
      _setTask(task.id, BootstrapTaskStatus.running, clearError: true);
      try {
        await ref
            .read(bootstrapServiceProvider)
            .runTask(
              taskId: task.id,
              userId: user.id,
              storeId: onboarding.storeId,
            );
        _setTask(task.id, BootstrapTaskStatus.complete, clearError: true);
      } catch (error) {
        _setTask(
          task.id,
          BootstrapTaskStatus.failed,
          error: _safeMessage(error),
        );
      }
    }
    state = state.copyWith(isRunning: false);
    if (state.hasFailure) return false;
    return _finish(user.id, onboarding.storeId);
  }

  Future<bool> _finish(String userId, String storeId) async {
    try {
      await ref.read(bootstrapServiceProvider).markReady(userId, storeId);
      final onboarding = ref.read(businessOnboardingProvider).value;
      if (onboarding?.step == BusinessSetupStep.ready) {
        // Toko sudah selesai onboarding (akun lama atau perangkat baru). Server
        // tidak perlu diubah, dan RPC penyelesaian hanya boleh dipanggil
        // pemilik; cukup muat ulang status supaya akses dihitung ulang.
        ref.invalidate(businessOnboardingProvider);
        state = state.copyWith(isComplete: true, isRunning: false);
        return true;
      }
      final completed = await ref
          .read(businessOnboardingProvider.notifier)
          .complete();
      if (!completed) {
        // Tanpa penanda gagal layar tampak selesai 100% tanpa tombol ulang.
        _setTask(
          state.tasks.last.id,
          BootstrapTaskStatus.failed,
          error: 'Penyelesaian belum berhasil. Periksa koneksi lalu ulangi.',
        );
        state = state.copyWith(isRunning: false);
        return false;
      }
      state = state.copyWith(isComplete: true, isRunning: false);
      return true;
    } catch (error) {
      final last = state.tasks.last;
      _setTask(last.id, BootstrapTaskStatus.failed, error: _safeMessage(error));
      state = state.copyWith(isRunning: false);
      return false;
    }
  }

  void _setTask(
    String id,
    BootstrapTaskStatus status, {
    String? error,
    bool clearError = false,
  }) {
    state = state.copyWith(
      tasks: [
        for (final task in state.tasks)
          if (task.id == id)
            task.copyWith(status: status, error: error, clearError: clearError)
          else
            task,
      ],
    );
  }

  String _safeMessage(Object error) => userMessage(error);
}

final bootstrapProvider = NotifierProvider<BootstrapNotifier, BootstrapState>(
  BootstrapNotifier.new,
);
