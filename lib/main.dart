import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'config/supabase_config.dart';
import 'app.dart';
import 'features/lock/providers/lock_provider.dart';
import 'utils/app_logger.dart';
import 'utils/orientation.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  // Ponsel hanya portrait, tablet hanya landscape. Dibaca dari layar fisik
  // (`view.display`), bukan ukuran jendela, agar cold start tablet tidak
  // dianggap ponsel dan multi-window/letterbox tidak mengubah aturan.
  final dispatcher = WidgetsBinding.instance.platformDispatcher;
  if (dispatcher.views.isNotEmpty) {
    await OrientationPolicy.apply(dispatcher.views.first);
  }
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (dispatcher.views.isEmpty) return;
    unawaited(OrientationPolicy.apply(dispatcher.views.first));
  });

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

  final container = ProviderContainer();
  try {
    await SupabaseConfig.initialize(
      onRevokedSession: (accessToken) => lockRevokedDeviceSession(
        container,
        accessToken: accessToken,
        readCurrentAccessToken: () =>
            SupabaseConfig.client.auth.currentSession?.accessToken,
      ),
    );
  } catch (e, stack) {
    container.dispose();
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

  runApp(UncontrolledProviderScope(container: container, child: const App()));
}
