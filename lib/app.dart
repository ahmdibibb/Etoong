import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'config/app_access.dart';
import 'config/app_theme.dart';
import 'config/app_router.dart';
import 'features/lock/widgets/lock_host.dart';
import 'features/pin/widgets/default_pin_reminder.dart';
import 'providers/saved_order_provider.dart';
import 'services/saved_order_sync_lifecycle.dart';
import 'widgets/permission_refresh_host.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> {
  late final SavedOrderSyncLifecycleObserver _savedOrderSyncLifecycle;
  GoRouterDelegate? _routeDelegate;
  String? _landscapeRoute;

  @override
  void initState() {
    super.initState();
    final connectivity = Connectivity().onConnectivityChanged.map(
      (results) => !results.contains(ConnectivityResult.none),
    );
    _savedOrderSyncLifecycle = SavedOrderSyncLifecycleObserver(
      connectivity: connectivity,
      onTrigger: () => ref.read(savedOrdersProvider.notifier).retrySync(),
    )..start();
  }

  @override
  void dispose() {
    _routeDelegate?.removeListener(_onRouteChanged);
    _savedOrderSyncLifecycle.dispose();
    super.dispose();
  }

  void _onRouteChanged() {
    // GoRouter can notify its listeners while Flutter builds the first route.
    scheduleMicrotask(() {
      if (!mounted) return;
      final path = _routeDelegate?.currentConfiguration.uri.path;
      final landscapeRoute = switch (path) {
        '/device-login' ||
        '/device-pair' ||
        '/onboarding' ||
        '/settings/perangkat' ||
        '/settings/karyawan' => path,
        _ => null,
      };
      if (_landscapeRoute != landscapeRoute) {
        setState(() => _landscapeRoute = landscapeRoute);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final access = ref.watch(appAccessProvider);
    final delegate = router.routerDelegate;
    if (_routeDelegate != delegate) {
      _routeDelegate?.removeListener(_onRouteChanged);
      _routeDelegate = delegate..addListener(_onRouteChanged);
      _onRouteChanged();
    }

    return PermissionRefreshHost(
      child: MaterialApp.router(
        title: 'Etoong',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        routerConfig: router,
        builder: (_, child) => DefaultPinReminder(
          navigatorKey: delegate.navigatorKey,
          child: LockHost(
            enabled: access.value == AppAccessState.ready,
            allowManualLock:
                access.hasError ||
                access.value == AppAccessState.needsPinChange,
            guardRestoredSession: true,
            accessCheckFailed: access.hasError && !access.isLoading,
            backButtonDispatcher: router.backButtonDispatcher,
            deviceLoginVisible: _landscapeRoute == '/device-login',
            wideLayoutVisible:
                _landscapeRoute != null && _landscapeRoute != '/device-login',
            child: child!,
          ),
        ),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('id', 'ID'), Locale('en', 'US')],
        locale: const Locale('id', 'ID'),
      ),
    );
  }
}
