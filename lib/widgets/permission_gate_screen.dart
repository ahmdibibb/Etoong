import 'package:flutter/material.dart';

class PermissionGateScreen extends StatelessWidget {
  const PermissionGateScreen.loading({super.key})
    : isLoading = true,
      onRetry = null;

  const PermissionGateScreen.error({super.key, required this.onRetry})
    : isLoading = false;

  final bool isLoading;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isLoading)
                  const CircularProgressIndicator()
                else
                  const Icon(Icons.lock_clock_outlined, size: 52),
                const SizedBox(height: 16),
                Text(
                  isLoading
                      ? 'Memuat izin akses...'
                      : 'Izin akses belum dapat dimuat. Periksa koneksi dan coba lagi.',
                  textAlign: TextAlign.center,
                ),
                if (!isLoading) ...[
                  const SizedBox(height: 16),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: ElevatedButton(
                      onPressed: onRetry,
                      child: const Text('Coba lagi'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
