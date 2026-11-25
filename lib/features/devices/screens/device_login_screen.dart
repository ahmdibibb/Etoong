import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../providers/auth_epoch_provider.dart';
import '../../../providers/connectivity_provider.dart';
import '../models/device_models.dart';
import '../providers/device_providers.dart';
import '../../pin/widgets/pin_pad.dart';

/// Masuk dengan nama + PIN pada perangkat yang sudah terdaftar.
class DeviceLoginScreen extends ConsumerStatefulWidget {
  const DeviceLoginScreen({super.key});

  @override
  ConsumerState<DeviceLoginScreen> createState() => _DeviceLoginScreenState();
}

class _DeviceLoginScreenState extends ConsumerState<DeviceLoginScreen> {
  DeviceEmployee? _selected;
  String? _status;
  bool _loading = false;

  Future<void> _submitPin(String pin) async {
    final employee = _selected;
    final token = ref.read(deviceTokenProvider).value;
    if (_loading || employee == null || token == null) return;

    setState(() {
      _loading = true;
      _status = null;
    });
    final service = ref.read(deviceServiceProvider);
    final authEpoch = ref.read(authEpochProvider.notifier);
    try {
      await service.login(
        token: token,
        employeeId: employee.employeeId,
        pin: pin,
      );
      authEpoch.bump();
    } on DeviceApiException catch (error) {
      if (!mounted) return;
      setState(
        () => _status = error.unauthorized
            ? 'PIN atau akun tidak dapat diverifikasi.'
            : error.message,
      );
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
    final employees = ref.watch(deviceEmployeesProvider);
    ref.listen(deviceEmployeesProvider, (_, next) {
      final error = next.error;
      if (error is DeviceApiException && error.unauthorized) _forgetDevice();
    });

    return Scaffold(
      appBar: AppBar(title: const Text('Masuk')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  employees.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (error, _) => _buildError(error),
                    data: (list) => _selected == null
                        ? _buildNames(list)
                        : _buildPinPad(_selected!),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _loading ? null : () => context.go('/login'),
                    child: const Text('Masuk dengan email'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNames(List<DeviceEmployee> list) {
    if (list.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 32),
        child: Text(
          'Belum ada karyawan aktif di perangkat ini. Minta Pemilik '
          'mengaktifkan karyawan di menu Karyawan.',
          textAlign: TextAlign.center,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Pilih nama Anda',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 16),
        for (final employee in list)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: employee.locked
                  ? null
                  : () => setState(() {
                      _selected = employee;
                      _status = null;
                    }),
              child: Row(
                children: [
                  Expanded(child: Text(employee.name)),
                  if (employee.locked) const Text('Terkunci'),
                ],
              ),
            ),
          ),
        if (list.any((employee) => employee.locked))
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => ref.invalidate(deviceEmployeesProvider),
            child: const Text('Muat ulang daftar'),
          ),
      ],
    );
  }

  Widget _buildPinPad(DeviceEmployee employee) {
    final offline = ref.watch(isOfflineProvider);
    return Column(
      children: [
        Text(
          employee.name,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        if (employee.pinIsDefault)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('PIN awal: 123456', textAlign: TextAlign.center),
          ),
        const SizedBox(height: 16),
        if (offline)
          const Text('Sambungkan perangkat ke internet untuk masuk.')
        else
          PinPad(
            onPinSubmitted: _submitPin,
            isLoading: _loading,
            statusMessage: _status,
            onStatusShown: () => setState(() => _status = null),
          ),
        const SizedBox(height: 12),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _loading
              ? null
              : () => setState(() {
                  _selected = null;
                  _status = null;
                }),
          child: const Text('Pilih nama lain'),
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
            onPressed: () => ref.invalidate(deviceEmployeesProvider),
            child: const Text('Coba lagi'),
          ),
      ],
    );
  }
}
