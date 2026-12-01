import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/app_access.dart';
import '../../../models/branch.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/branch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../business_onboarding/providers/business_onboarding_provider.dart';
import '../../employees/services/employee_service.dart';
import '../models/device_models.dart';
import '../providers/device_connect_provider.dart';
import '../providers/device_providers.dart';
import '../widgets/make_cashier_device_action.dart';

enum _Phase { connecting, choice, password, error }

/// Menyambungkan perangkat ini setelah Owner Masuk atau menyelesaikan setup.
///
/// Semua kegagalan punya jalan keluar: sesi email tetap berjalan dan perangkat
/// dapat dihubungkan nanti di Pengaturan > Perangkat.
class DeviceConnectScreen extends ConsumerStatefulWidget {
  const DeviceConnectScreen({super.key});

  @override
  ConsumerState<DeviceConnectScreen> createState() =>
      _DeviceConnectScreenState();
}

class _DeviceConnectScreenState extends ConsumerState<DeviceConnectScreen> {
  final _password = TextEditingController();

  _Phase _phase = _Phase.connecting;
  String? _errorText;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  String _branchName() {
    final branches = ref.read(branchesProvider).value ?? const <Branch>[];
    for (final branch in branches) {
      if (branch.isCurrent) return branch.name;
    }
    final onboarding = ref.read(businessOnboardingProvider).value;
    if (onboarding != null && onboarding.storeName.isNotEmpty) {
      return onboarding.storeName;
    }
    return 'cabang ini';
  }

  Future<void> _start() async {
    if (!mounted) return;
    final state = ref.read(deviceConnectProvider);
    if (!state.pending) {
      await _leave();
      return;
    }
    if (!state.setup && !state.branchChosen) {
      final active = await _activeBranches();
      if (!mounted) return;
      if (active.length > 1) {
        setState(() => _phase = _Phase.choice);
        return;
      }
    }
    if (state.requirePassword) {
      setState(() {
        _phase = _Phase.password;
        _errorText =
            'Masukkan kata sandi Pemilik untuk menjadikan perangkat ini '
            'kasir outlet ${_branchName()}.';
      });
      return;
    }
    await _register();
  }

  Future<List<Branch>> _activeBranches() async {
    try {
      final branches = await ref.read(branchesProvider.future);
      return branches.where((branch) => branch.isActive).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _register({String? password}) async {
    if (!mounted || _busy) return;
    if (ref.read(isOfflineProvider)) {
      setState(() {
        _phase = _Phase.error;
        _errorText = 'Sambungkan internet untuk menghubungkan perangkat ini.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _phase = _Phase.connecting;
      _errorText = null;
    });
    try {
      final branches = await ref.read(branchesProvider.future);
      final targetStoreId =
          branches.where((branch) => branch.isCurrent).firstOrNull?.id ??
          ref.read(businessOnboardingProvider).value?.storeId;
      if (targetStoreId != null && targetStoreId.isNotEmpty) {
        final team = await ref
            .read(employeeServiceProvider)
            .listTeam(targetStoreId);
        if (!mounted) return;
        if (!hasEligibleOutletEmployee(team)) {
          setState(() {
            _busy = false;
            _phase = _Phase.password;
            _errorText =
                'Cabang ini belum memiliki karyawan aktif non-Pemilik.';
          });
          final goTeam = await showNoEligibleEmployeeDialog(context);
          if (goTeam && mounted) context.push('/settings/karyawan');
          return;
        }
      }
      await ref.read(deviceServiceProvider).registerDevice(password: password);
      if (!mounted) return;
      final storage = ref.read(deviceStorageProvider);
      try {
        final branches = await ref.read(branchesProvider.future);
        final branch = branches.where((branch) => branch.isCurrent).firstOrNull;
        if (branch != null) {
          await storage.saveBranchLabel(
            branch.id,
            branch.organizationName,
            branch.name,
          );
        }
      } catch (_) {
        // Nama lokal bersifat pelengkap; gagal menyimpan tidak membatalkan daftar.
      }
      if (!mounted) return;
      ref.read(deviceConnectProvider.notifier).clear();
      ref.invalidate(deviceTokenProvider);
      await ref.read(authNotifierProvider.notifier).signOut();
      if (!mounted) return;
      await ref.read(appAccessProvider.future);
      if (!mounted) return;
      context.go('/device-login');
    } on PostgrestException catch (error) {
      if (mounted) _showFailure(error);
    } catch (error) {
      if (mounted) _showFailure(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showFailure(Object error) {
    final code = error is PostgrestException ? error.code : errorCode(error);
    final message = error is PostgrestException ? error.message : '';
    setState(() {
      if (code == '42501' &&
          message.contains('Masuk ulang dengan kata sandi')) {
        _phase = _Phase.password;
        _errorText = 'Masuk ulang dengan kata sandi untuk perangkat ini.';
      } else if (code == '53400') {
        _phase = _Phase.error;
        _errorText = DeviceApiException(
          429,
          retryAfter: int.tryParse(
            '${error is PostgrestException ? error.details : ''}',
          ),
        ).message;
      } else if (isNetworkError(error)) {
        _phase = _Phase.error;
        _errorText = 'Sambungkan internet untuk menghubungkan perangkat ini.';
      } else {
        _phase = _Phase.error;
        _errorText = userMessage(error);
      }
    });
  }

  Future<void> _chooseBranch() async {
    final active = await _activeBranches();
    if (!mounted) return;
    Branch? current;
    for (final branch in active) {
      if (branch.isCurrent) current = branch;
    }
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) =>
          _BranchSheet(branches: active, currentId: current?.id),
    );
    if (selected == null || !mounted) return;
    if (selected == current?.id) {
      ref.read(deviceConnectProvider.notifier).markBranchChosen();
      if (ref.read(deviceConnectProvider).requirePassword) {
        setState(() {
          _phase = _Phase.password;
          _errorText =
              'Masukkan kata sandi Pemilik untuk menjadikan perangkat ini '
              'kasir outlet ${_branchName()}.';
        });
      } else {
        await _register();
      }
      return;
    }

    setState(() {
      _busy = true;
      _errorText = null;
    });
    final failure = await ref
        .read(branchesProvider.notifier)
        .switchBranch(selected);
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _busy = false;
        _phase = _Phase.error;
        _errorText = failure;
      });
      return;
    }
    ref.read(deviceConnectProvider.notifier).markBranchChosen();
    // Router memindahkan ke persiapan data cabang baru, lalu kembali ke sini.
    final access = await ref.read(appAccessProvider.future);
    if (!mounted) return;
    setState(() => _busy = false);
    if (access == AppAccessState.needsDeviceConnect) {
      if (ref.read(deviceConnectProvider).requirePassword) {
        setState(() {
          _phase = _Phase.password;
          _errorText =
              'Masukkan kata sandi Pemilik untuk menjadikan perangkat ini '
              'kasir outlet ${_branchName()}.';
        });
      } else {
        await _register();
      }
    }
  }

  Future<void> _leave() async {
    final setup = ref.read(deviceConnectProvider).setup;
    ref.read(deviceConnectProvider.notifier).clear();
    try {
      await ref.read(appAccessProvider.future);
    } catch (_) {
      // Galat status akun sudah punya layarnya sendiri.
    }
    if (!mounted) return;
    context.go(setup ? '/setup-complete' : '/home');
  }

  @override
  Widget build(BuildContext context) {
    final setup = ref.watch(deviceConnectProvider).setup;
    final branch = _branchName();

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
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Card(
                    child: Padding(
                      padding: EdgeInsets.all(wide ? 32 : 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Icon(Icons.phonelink_lock_outlined, size: 56),
                          const SizedBox(height: 16),
                          Text(
                            setup
                                ? 'Sistem siap'
                                : 'Jadikan perangkat ini kasir outlet',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 8),
                          ..._content(branch),
                          const SizedBox(height: 16),
                          TextButton(
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: _leave,
                            child: const Text('Batal'),
                          ),
                          const Text(
                            'Bila HP ini dipakai untuk memantau semua outlet, tekan Batal.',
                            textAlign: TextAlign.center,
                          ),
                          const Text(
                            'Perangkat ini bisa diubah kapan saja di '
                            'Pengaturan › Perangkat & kode pasang.',
                            textAlign: TextAlign.center,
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
    );
  }

  List<Widget> _content(String branch) {
    switch (_phase) {
      case _Phase.choice:
        return [
          Text(
            'Perangkat ini dipakai di cabang mana?',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text('Cabang aktif sekarang: $branch', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _busy ? null : _chooseBranch,
            child: const Text('Pilih cabang'),
          ),
        ];
      case _Phase.password:
        final explicit = ref.read(deviceConnectProvider).requirePassword;
        return [
          Text(
            _errorText ?? 'Masuk ulang dengan kata sandi.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _password,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (value) => _register(password: value),
            decoration: const InputDecoration(labelText: 'Kata sandi Pemilik'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _busy
                ? null
                : () {
                    final value = _password.text;
                    if (value.isEmpty) return;
                    _register(password: value);
                  },
            child: Text(explicit ? 'Jadikan kasir outlet' : 'Coba lagi'),
          ),
        ];
      case _Phase.error:
        return [
          Text(
            _errorText ?? 'Perangkat belum terhubung.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _busy ? null : () => _register(),
            child: const Text('Coba lagi'),
          ),
        ];
      case _Phase.connecting:
        return [
          Text(
            'Menghubungkan perangkat ini ke $branch...',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          Semantics(
            label: 'Menghubungkan perangkat',
            child: const Center(child: CircularProgressIndicator()),
          ),
        ];
    }
  }
}

/// Lembar pilihan cabang aktif; cabang yang sedang dipakai terpilih.
class _BranchSheet extends StatefulWidget {
  const _BranchSheet({required this.branches, required this.currentId});

  final List<Branch> branches;
  final String? currentId;

  @override
  State<_BranchSheet> createState() => _BranchSheetState();
}

class _BranchSheetState extends State<_BranchSheet> {
  String? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.currentId ?? widget.branches.first.id;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Perangkat ini dipakai di cabang mana?',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              RadioGroup<String>(
                groupValue: _selected,
                onChanged: (value) => setState(() => _selected = value),
                child: Column(
                  children: [
                    for (final branch in widget.branches)
                      RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        value: branch.id,
                        title: Text(branch.name),
                        subtitle: branch.id == widget.currentId
                            ? const Text('Cabang aktif sekarang')
                            : null,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => Navigator.of(context).pop(_selected),
                child: const Text('Pakai cabang ini'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
