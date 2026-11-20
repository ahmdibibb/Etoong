import 'package:flutter/material.dart';

/// Keadaan galat muat untuk layar onboarding: pesan sebab dan satu aksi ulang
/// dengan target sentuh 48 dp.
class OnboardingLoadFailure extends StatelessWidget {
  const OnboardingLoadFailure({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: onRetry,
              child: const Text('Coba lagi'),
            ),
          ),
        ],
      ),
    ),
  );
}