import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../config/app_theme.dart';
import '../../../providers/auth_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/app_logger.dart';
import '../providers/pin_providers.dart';
import 'pin_pad.dart';

/// Ganti PIN sendiri: PIN lama, PIN baru, konfirmasi.
Future<void> showChangePinSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _ChangePinSheet(),
  );
}

/// Lupa PIN: PIN baru, konfirmasi, lalu masuk ulang dengan kata sandi.
Future<void> showForgotPinSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _ForgotPinSheet(),
  );
}

enum _Step { oldPin, newPin, confirmPin, password }

class _ChangePinSheet extends ConsumerStatefulWidget {
  const _ChangePinSheet();

  @override
  ConsumerState<_ChangePinSheet> createState() => _ChangePinSheetState();
}

class _ChangePinSheetState extends ConsumerState<_ChangePinSheet> {
  _Step _step = _Step.oldPin;
  String? _oldPin;
  String? _newPin;
  String? _status;
  bool _loading = false;

  String get _title => switch (_step) {
    _Step.oldPin => 'PIN Lama',
    _Step.newPin => 'PIN Baru',
    _ => 'Ulangi PIN Baru',
  };

  Future<void> _handlePin(String pin) async {
    switch (_step) {
      case _Step.oldPin:
        setState(() {
          _loading = true;
          _status = null;
        });
        try {
          final result = await ref.read(pinRepositoryProvider).verify(pin);
          if (!mounted) return;
          if (!result.ok) {
            setState(() {
              _loading = false;
              _status = result.message;
            });
            return;
          }
          setState(() {
            _loading = false;
            _oldPin = pin;
            _step = _Step.newPin;
          });
        } catch (e, stackTrace) {
          _fail(e, stackTrace);
        }
      case _Step.newPin:
        setState(() {
          _newPin = pin;
          _step = _Step.confirmPin;
        });
      case _Step.confirmPin:
        if (pin != _newPin) {
          setState(() {
            _newPin = null;
            _step = _Step.newPin;
            _status = 'PIN tidak cocok. Ulangi PIN baru.';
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
              .changePin(_oldPin!, pin);
          if (!mounted) return;
          if (!result.ok) {
            setState(() {
              _loading = false;
              _oldPin = null;
              _newPin = null;
              _step = _Step.oldPin;
              _status = result.message;
            });
            return;
          }
          ref.invalidate(myPinStatusProvider);
          if (mounted) Navigator.of(context).pop();
        } catch (e, stackTrace) {
          _fail(e, stackTrace);
        }
      case _Step.password:
        break;
    }
  }

  void _fail(Object e, StackTrace stackTrace) {
    AppLogger.error(
      'Error ganti PIN',
      tag: 'ChangePinSheet',
      error: e,
      stackTrace: stackTrace,
    );
    if (mounted) {
      setState(() {
        _loading = false;
        _status = userMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SheetShell(
      title: 'Ganti PIN',
      subtitle: _title,
      child: PinPad(
        onPinSubmitted: _handlePin,
        isLoading: _loading,
        statusMessage: _status,
        onStatusShown: () {
          if (mounted) setState(() => _status = null);
        },
      ),
    );
  }
}

class _ForgotPinSheet extends ConsumerStatefulWidget {
  const _ForgotPinSheet();

  @override
  ConsumerState<_ForgotPinSheet> createState() => _ForgotPinSheetState();
}

class _ForgotPinSheetState extends ConsumerState<_ForgotPinSheet> {
  _Step _step = _Step.newPin;
  String? _newPin;
  String? _status;
  bool _loading = false;
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handlePin(String pin) async {
    if (_step == _Step.newPin) {
      setState(() {
        _newPin = pin;
        _step = _Step.confirmPin;
        _status = null;
      });
      return;
    }
    if (pin != _newPin) {
      setState(() {
        _newPin = null;
        _step = _Step.newPin;
        _status = 'PIN tidak cocok. Ulangi PIN baru.';
      });
      return;
    }
    setState(() {
      _step = _Step.password;
      _status = null;
    });
  }

  Future<void> _recover() async {
    final email = ref.read(currentUserProvider)?.email;
    if (email == null) {
      setState(() => _status = 'Email akun tidak ditemukan.');
      return;
    }
    final password = _passwordController.text;
    if (password.isEmpty) {
      setState(() => _status = 'Kata sandi wajib diisi.');
      return;
    }

    setState(() {
      _loading = true;
      _status = null;
    });

    try {
      await ref
          .read(authServiceProvider)
          .signIn(email: email, password: password);
      await ref.read(pinRepositoryProvider).recover(_newPin!);
      ref.invalidate(myPinStatusProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error lupa PIN',
        tag: 'ForgotPinSheet',
        error: e,
        stackTrace: stackTrace,
      );
      if (mounted) {
        setState(() {
          _loading = false;
          _status = userMessage(e);
          if (errorCode(e) == '23514') {
            _newPin = null;
            _step = _Step.newPin;
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SheetShell(
      title: 'Lupa PIN',
      subtitle: switch (_step) {
        _Step.newPin => 'Masukkan PIN baru',
        _Step.confirmPin => 'Ulangi PIN baru',
        _ => 'Masuk ulang dengan kata sandi akun',
      },
      child: _step == _Step.password
          ? Column(
              children: [
                TextField(
                  key: const Key('forgot-pin-password'),
                  controller: _passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Kata Sandi',
                    prefixIcon: Icon(Icons.password),
                  ),
                ),
                if (_status != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _status!,
                        style: const TextStyle(color: AppColors.onErrorSurface),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const Key('forgot-pin-submit'),
                    onPressed: _loading ? null : _recover,
                    child: _loading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Pulihkan PIN'),
                  ),
                ),
              ],
            )
          : PinPad(
              onPinSubmitted: _handlePin,
              isLoading: _loading,
              statusMessage: _status,
              onStatusShown: () {
                if (mounted) setState(() => _status = null);
              },
            ),
    );
  }
}

class _SheetShell extends StatelessWidget {
  const _SheetShell({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: GoogleFonts.inter(
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 20),
            child,
          ],
        ),
      ),
    );
  }
}
