import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../providers/auth_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/app_logger.dart';
import '../../pin/providers/pin_providers.dart';
import '../../pin/widgets/pin_pad.dart';
import '../../../config/app_access.dart';

/// Gerbang setelah masuk: akun email wajib membuat PIN 6 digit.
class SetPinScreen extends ConsumerStatefulWidget {
  const SetPinScreen({super.key});

  @override
  ConsumerState<SetPinScreen> createState() => _SetPinScreenState();
}

class _SetPinScreenState extends ConsumerState<SetPinScreen> {
  String? _firstPin;
  String? _status;
  bool _loading = false;

  Future<void> _handlePin(String pin) async {
    if (_firstPin == null) {
      setState(() => _firstPin = pin);
      return;
    }

    if (pin != _firstPin) {
      setState(() {
        _firstPin = null;
        _status = 'PIN tidak cocok. Ulangi dari awal.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _status = null;
    });

    try {
      await ref.read(pinRepositoryProvider).setPin(pin);
      ref.invalidate(myPinStatusProvider);
      ref.invalidate(appAccessProvider);
      if (mounted) context.go('/dashboard');
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error membuat PIN',
        tag: 'SetPinScreen',
        error: e,
        stackTrace: stackTrace,
      );
      if (mounted) {
        setState(() {
          _loading = false;
          _firstPin = null;
          _status = userMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isConfirm = _firstPin != null;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const Key('set-pin-logout'),
                  onPressed: () =>
                      ref.read(authNotifierProvider.notifier).signOut(),
                  child: const Text('Keluar'),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                isConfirm ? 'Ulangi PIN Baru' : 'Buat PIN',
                style: GoogleFonts.inter(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isConfirm
                    ? 'Masukkan PIN yang sama sekali lagi.'
                    : 'PIN 6 digit dipakai untuk konfirmasi tindakan dan absensi.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 20),
              PinPad(
                key: const Key('set-pin-pad'),
                onPinSubmitted: _handlePin,
                isLoading: _loading,
                statusMessage: _status,
                onStatusShown: () {
                  if (mounted) setState(() => _status = null);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
