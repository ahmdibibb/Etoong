import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../features/pin/providers/pin_providers.dart';
import '../../../features/pin/widgets/pin_pad.dart';

class VoidPinPrompt extends ConsumerStatefulWidget {
  final VoidCallback onVerified;

  const VoidPinPrompt({super.key, required this.onVerified});

  @override
  ConsumerState<VoidPinPrompt> createState() => _VoidPinPromptState();
}

class _VoidPinPromptState extends ConsumerState<VoidPinPrompt> {
  bool _isLoading = false;
  String? _message;

  Future<void> _verify(String pin) async {
    setState(() {
      _isLoading = true;
      _message = null;
    });

    try {
      final result = await ref
          .read(pinRepositoryProvider)
          .verify(pin, purpose: 'void_transaction');
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (result.ok) {
        widget.onVerified();
      } else {
        setState(() => _message = result.message);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _message = 'Gagal memverifikasi PIN. Periksa koneksi lalu coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Masukkan PIN Anda untuk membatalkan transaksi.',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 12),
        PinPad(
          submitOnComplete: true,
          isLoading: _isLoading,
          statusMessage: _message,
          onStatusShown: () => setState(() => _message = null),
          onPinSubmitted: _verify,
        ),
      ],
    );
  }
}
