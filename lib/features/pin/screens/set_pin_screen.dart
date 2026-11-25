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

/// Mengisi PIN bawaan Pemilik sebelum menampilkan form PIN cadangan.
class SetPinScreen extends ConsumerStatefulWidget {
  const SetPinScreen({super.key});

  @override
  ConsumerState<SetPinScreen> createState() => _SetPinScreenState();
}

class _SetPinScreenState extends ConsumerState<SetPinScreen> {
  String? _firstPin;
  String? _status;
  String? _setupError;
  bool _checkingDefault = true;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _ensureDefault();
  }

  Future<void> _ensureDefault() async {
    final repository = ref.read(pinRepositoryProvider);
    String error;
    try {
      await repository.ensureOwnerDefaultPin();
      // Jangan memicu redirect router sebelum tahu bahwa PIN sudah ada.
      final status = await repository.getStatus();
      if (!mounted) return;
      if (status.hasPin) {
        ref.invalidate(myPinStatusProvider);
        return;
      }
      error = 'PIN bawaan belum tersedia. Buat PIN sendiri atau coba lagi.';
    } catch (failure) {
      error = userMessage(
        failure,
        permissionDenied: 'PIN bawaan hanya untuk Pemilik. Buat PIN sendiri.',
        fallback:
            'PIN bawaan tidak dapat disiapkan. Buat PIN sendiri atau coba lagi.',
      );
    }
    if (!mounted) return;
    setState(() {
      _setupError = error;
      _checkingDefault = false;
    });
  }

  void _retryDefault() {
    setState(() {
      _checkingDefault = true;
      _firstPin = null;
      _status = null;
    });
    _ensureDefault();
  }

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
      if (!mounted) return;
      ref.invalidate(myPinStatusProvider);
      ref.invalidate(appAccessProvider);
      context.go('/dashboard');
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
    if (_checkingDefault) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(semanticsLabel: 'Menyiapkan PIN'),
        ),
      );
    }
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
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () =>
                      ref.read(authNotifierProvider.notifier).signOut(),
                  child: const Text('Keluar'),
                ),
              ),
              const SizedBox(height: 12),
              if (_setupError != null) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(_setupError!, textAlign: TextAlign.center),
                ),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: _loading ? null : _retryDefault,
                  child: const Text('Coba lagi'),
                ),
                const SizedBox(height: 12),
              ],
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
