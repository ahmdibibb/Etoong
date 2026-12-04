import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/app_theme.dart';
import '../../providers/auth_provider.dart';

class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key, required this.email});

  final String email;

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  static const _cooldownSeconds = 60;
  Timer? _timer;
  int _remaining = 0;
  String? _message;

  String get _safeEmail {
    final parts = widget.email.split('@');
    if (parts.length != 2 || parts.first.isEmpty) return widget.email;
    final name = parts.first;
    final visible = name.length <= 2 ? name[0] : name.substring(0, 2);
    final masked = List.filled(name.length - visible.length, '•').join();
    return '$visible$masked@${parts.last}';
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _resend() async {
    if (_remaining > 0 || widget.email.isEmpty) return;
    final error = await ref
        .read(authNotifierProvider.notifier)
        .resendConfirmation(widget.email);
    if (!mounted) return;
    setState(() {
      _message = error ?? 'Tautan konfirmasi baru telah dikirim.';
      if (error == null) _remaining = _cooldownSeconds;
    });
    if (error == null) {
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || _remaining <= 1) {
          timer.cancel();
          if (mounted) setState(() => _remaining = 0);
        } else {
          setState(() => _remaining--);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final loading = ref.watch(authNotifierProvider).isLoading;
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Semantics(
                namesRoute: true,
                label: 'Periksa email Anda',
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 36,
                    ),
                    child: Column(
                      children: [
                        const CircleAvatar(
                          radius: 34,
                          backgroundColor: Color(0xFFEDE9FE),
                          child: Icon(
                            Icons.mark_email_unread_outlined,
                            size: 34,
                            color: Color(0xFF4D3CDD),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Periksa email Anda',
                          style: Theme.of(context).textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Kami mengirim tautan konfirmasi ke $_safeEmail. '
                          'Buka tautan tersebut, lalu kembali dan masuk ke akun.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Tautan dapat kedaluwarsa. Jika tautan tidak valid atau '
                          'sudah digunakan, kirim tautan baru.',
                          textAlign: TextAlign.center,
                        ),
                        if (_message != null) ...[
                          const SizedBox(height: 16),
                          Text(
                            _message!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            onPressed: loading || _remaining > 0
                                ? null
                                : _resend,
                            child: Text(
                              _remaining > 0
                                  ? 'Kirim ulang dalam ${_remaining}d'
                                  : 'Kirim ulang tautan',
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: OutlinedButton(
                            onPressed: () => context.go('/login'),
                            child: const Text('Sudah verifikasi? Masuk'),
                          ),
                        ),
                        TextButton(
                          onPressed: () => context.go('/register'),
                          child: const Text('Ubah email'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
