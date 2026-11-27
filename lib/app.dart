import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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
    _savedOrderSyncLifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final access = ref.watch(appAccessProvider);

    return PermissionRefreshHost(
      child: MaterialApp.router(
        title: 'Etoong',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        routerConfig: router,
        builder: (_, child) => DefaultPinReminder(
          navigatorKey: router.routerDelegate.navigatorKey,
          child: ListenableBuilder(
            listenable: router.routerDelegate,
            builder: (_, _) => LockHost(
              enabled: access.value == AppAccessState.ready,
              allowManualLock:
                  access.hasError ||
                  access.value == AppAccessState.needsPinChange,
              guardRestoredSession: true,
              backButtonDispatcher: router.backButtonDispatcher,
              deviceLoginVisible:
                  router.routerDelegate.currentConfiguration.uri.path ==
                  '/device-login',
              wideLayoutVisible:
                  router.routerDelegate.currentConfiguration.uri.path ==
                  '/settings/karyawan',
              child: child!,
            ),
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
