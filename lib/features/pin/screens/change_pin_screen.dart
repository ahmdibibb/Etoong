import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../utils/app_error_message.dart';
import '../../cash_shift/widgets/cash_register_actions.dart';
import '../../devices/providers/device_providers.dart';
import '../providers/pin_providers.dart';
import '../widgets/pin_pad.dart';

/// Ganti PIN wajib sebelum memakai aplikasi bila `must_change` aktif.
class ChangePinScreen extends ConsumerStatefulWidget {
  const ChangePinScreen({super.key});

  @override
  ConsumerState<ChangePinScreen> createState() => _ChangePinScreenState();
}

class _ChangePinScreenState extends ConsumerState<ChangePinScreen> {
  String? _oldPin;
  String? _newPin;
  String? _status;
  bool _loading = false;

  Future<void> _handlePin(String pin) async {
    if (_oldPin == null) {
      setState(() => _oldPin = pin);
      return;
    }
    if (_newPin == null) {
      setState(() => _newPin = pin);
      return;
    }
    if (pin != _newPin) {
      setState(() {
        _newPin = null;
        _status = 'PIN baru tidak cocok. Ulangi.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _status = null;
    });
    try {
      final result = await ref
          .read(pinRepositoryProvider)
          .changePin(_oldPin!, _newPin!);
      if (!mounted) return;
      if (!result.ok) {
        setState(() {
          _oldPin = null;
          _newPin = null;
          _status = result.message;
        });
        return;
      }
      ref.invalidate(myPinStatusProvider);
    } catch (error) {
      if (mounted) {
        setState(() {
          _newPin = null;
          _status = userMessage(
            error,
            fallback: 'PIN tidak dapat diganti. Coba lagi.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _prompt {
    if (_oldPin == null) return 'Masukkan PIN lama';
    if (_newPin == null) return 'Masukkan PIN baru';
    return 'Ulangi PIN baru';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ganti PIN')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _prompt,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                PinPad(
                  onPinSubmitted: _handlePin,
                  isLoading: _loading,
                  statusMessage: _status,
                  onStatusShown: () => setState(() => _status = null),
                ),
                if (ref.watch(deviceTokenProvider).asData?.value != null)
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _loading
                        ? null
                        : () => leaveCashier(context, ref),
                    child: const Text('Keluar Kasir'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
