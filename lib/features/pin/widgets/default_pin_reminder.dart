import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/app_access.dart';
import '../../../providers/auth_provider.dart';
import '../../lock/providers/lock_provider.dart';
import '../providers/pin_providers.dart';
import 'pin_settings_sheets.dart';

class DefaultPinReminder extends ConsumerStatefulWidget {
  const DefaultPinReminder({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  ConsumerState<DefaultPinReminder> createState() => _DefaultPinReminderState();
}

typedef _SessionKey = ({String userId, String id, int createdAt});

class _DefaultPinReminderState extends ConsumerState<DefaultPinReminder> {
  final _sessions = <(String, String), _SessionKey>{};
  _SessionKey? _session;
  bool _observedAuth = false;
  bool _pending = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(authStateProvider, (_, next) {
      final auth = next.value;
      if (auth == null) return;
      final hadAuthEvent = _observedAuth;
      _observedAuth = true;
      if (auth.event == AuthChangeEvent.signedOut) {
        _session = null;
        _pending = false;
        return;
      }
      final key = _sessionKey(auth.session);
      if (key == null) return;
      final id = (key.userId, key.id);
      final known = _sessions[id];
      if (known != null) {
        if (_session != known) {
          _session = known;
          _pending = false;
        }
        return;
      }
      _sessions[id] = key;
      _session = key;
      // Masuk perangkat memasang sesi baru lewat refresh token, bukan signedIn.
      _pending =
          auth.event == AuthChangeEvent.signedIn ||
          (hadAuthEvent && auth.event == AuthChangeEvent.tokenRefreshed);
      _schedule();
    }, fireImmediately: true);
    ref.listenManual(
      appAccessProvider,
      (_, _) => _schedule(),
      fireImmediately: true,
    );
  }

  void _schedule() {
    if (!_pending) return;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) => _showWhenReady());
    binding.ensureVisualUpdate();
  }

  Future<void> _showWhenReady() async {
    final session = _session;
    if (!mounted || !_pending || session == null) return;
    final access = ref.read(appAccessProvider);
    if (access.isLoading || access.hasError) return;
    if (access.value == AppAccessState.needsPinChange) {
      _pending = false;
      return;
    }
    if (access.value != AppAccessState.ready ||
        session.userId != ref.read(currentUserIdProvider)) {
      return;
    }
    final pin = ref.read(myPinStatusProvider);
    if (pin.isLoading) return;
    final context = widget.navigatorKey.currentContext;
    if (context == null) return;
    _pending = false;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (pin.hasError ||
        pin.value?.hasPin != true ||
        pin.value?.isDefault != true ||
        pin.value?.mustChange != false ||
        ref.read(lockProvider) ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
      return;
    }

    final change = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        content: const Text('PIN Anda masih 123456. Ganti sekarang?'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Nanti'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ganti'),
          ),
        ],
      ),
    );
    if (change == true && mounted && context.mounted && session == _session) {
      await showChangePinSheet(context);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

_SessionKey? _sessionKey(Session? session) {
  if (session == null) return null;
  final parts = session.accessToken.split('.');
  if (parts.length != 3) return null;
  try {
    final claims = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    if (claims is! Map || claims['session_id'] is! String) return null;
    final id = claims['session_id'] as String;
    int? createdAt;
    if (claims['amr'] case final List methods) {
      for (final method in methods) {
        final time = method is Map ? method['timestamp'] : null;
        if (time is int && (createdAt == null || time < createdAt)) {
          createdAt = time;
        }
      }
    }
    createdAt ??= claims['iat'] is int ? claims['iat'] as int : null;
    if (id.isEmpty || createdAt == null) return null;
    return (userId: session.user.id, id: id, createdAt: createdAt);
  } on FormatException {
    return null;
  }
}
