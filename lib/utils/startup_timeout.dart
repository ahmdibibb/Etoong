import 'dart:async';

import 'app_logger.dart';

const _startupTimeout = Duration(seconds: 10);

Future<T> withStartupTimeout<T>(String stage, Future<T> operation) =>
    operation.timeout(
      _startupTimeout,
      onTimeout: () {
        AppLogger.warning('$stage timed out', tag: 'Startup');
        throw TimeoutException(stage, _startupTimeout);
      },
    );
