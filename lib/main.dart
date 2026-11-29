import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'config/supabase_config.dart';
import 'app.dart';
import 'utils/app_logger.dart';
import 'utils/orientation.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Ponsel hanya portrait, tablet hanya landscape. Dibaca dari ukuran fisik
  // layar, bukan viewport, karena belum ada widget yang bisa ditanyai.
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  await OrientationPolicy.apply(view);

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    // Log lewat AppLogger supaya error tak tertangani juga tercatat di
    // log perangkat, bukan hanya di stdout debug.
    AppLogger.error(
      'Flutter error: ${details.exceptionAsString()}',
      tag: 'FlutterError',
      error: details.exception,
      stackTrace: details.stack,
    );
    debugPrint('Flutter Error: ${details.exceptionAsString()}');
  };

  try {
    await SupabaseConfig.initialize();
  } catch (e, stack) {
    debugPrint('Supabase initialization failed: $e\n$stack');
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Text(
                'Aplikasi gagal dimulai. Tutup lalu buka lagi.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red, fontSize: 14),
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }

  runApp(const ProviderScope(child: App()));
}
