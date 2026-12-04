import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_access.dart';
import '../../../config/app_theme.dart';
import '../../../providers/connectivity_provider.dart';
import '../models/device_models.dart';
import '../providers/device_providers.dart';

class DevicePairingCodeEntryScreen extends ConsumerStatefulWidget {
  const DevicePairingCodeEntryScreen({super.key});

  @override
  ConsumerState<DevicePairingCodeEntryScreen> createState() =>
      _DevicePairingCodeEntryScreenState();
}

class _DevicePairingCodeEntryScreenState
    extends ConsumerState<DevicePairingCodeEntryScreen> {
  final _code = TextEditingController();
  final _focus = FocusNode();
  Timer? _wait;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _wait?.cancel();
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!mounted || _busy || text == null) return;
    final code = _CodeFormatter.clean(text);
    _code.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
    _changed();
  }

  void _changed() {
    if (_wait == null && _error != null) setState(() => _error = null);
  }

  Future<void> _pair() async {
    if (_busy || _wait != null || _code.text.length != 6) return;
    if (ref.read(isOfflineProvider)) {
      setState(() => _error = const DevicePairingException(0).message);
      return;
    }
    _focus.unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(deviceServiceProvider).pairDevice(_code.text);
      if (!mounted) return;
      ref.invalidate(deviceTokenProvider);
      await ref.read(appAccessProvider.future);
      if (mounted) context.go('/device-login');
    } on DeviceApiException catch (error) {
      if (!mounted) return;
      if (error.throttled) {
        _wait = Timer(Duration(seconds: error.retrySeconds.clamp(1, 900)), () {
          setState(() {
            _wait = null;
            _error = null;
          });
        });
      }
      setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = const DevicePairingException(500).message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final copy = TextStyle(color: theme.colorScheme.onSurface);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pasang perangkat'),
          leading: BackButton(
            onPressed: () {
              if (_busy) return;
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/onboarding');
              }
            },
          ),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Kode pasang', style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    Text(
                      'Masukkan 6 karakter dari Pemilik usaha.',
                      style: copy,
                    ),
                    const SizedBox(height: 16),
                    ListenableBuilder(
                      listenable: Listenable.merge([_code, _focus]),
                      builder: (context, _) {
                        final code = _code.text;
                        final active = _focus.hasFocus
                            ? _code.selection.extentOffset.clamp(0, 5)
                            : -1;
                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            ExcludeSemantics(
                              child: Row(
                                children: [
                                  for (var i = 0; i < 6; i++) ...[
                                    if (i == 3)
                                      SizedBox(
                                        width: 16,
                                        child: Text(
                                          '-',
                                          textAlign: TextAlign.center,
                                          style: copy,
                                        ),
                                      )
                                    else if (i > 0)
                                      const SizedBox(width: 4),
                                    Expanded(
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          minHeight: 56,
                                        ),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme.surface,
                                          border: Border.all(
                                            color: active == i
                                                ? theme.colorScheme.primary
                                                : theme.colorScheme.outline,
                                            width: active == i ? 2 : 1,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Text(
                                          i < code.length ? code[i] : ' ',
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 22,
                                            color: theme.colorScheme.onSurface,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Positioned.fill(
                              child: Semantics(
                                label: 'Kode pasang, 6 karakter',
                                child: TextField(
                                  key: const Key('pairing-code-input'),
                                  controller: _code,
                                  focusNode: _focus,
                                  readOnly: _busy,
                                  showCursor: false,
                                  textAlignVertical: TextAlignVertical.center,
                                  style: const TextStyle(
                                    color: Colors.transparent,
                                  ),
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  inputFormatters: const [_CodeFormatter()],
                                  onChanged: (_) => _changed(),
                                  decoration: null,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    if (_error case final error?)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            error,
                            style: const TextStyle(color: AppColors.onErrorSurface),
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Text('0, O, 1, I, dan L tidak dipakai.', style: copy),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: _busy ? null : _paste,
                        icon: const Icon(Icons.content_paste),
                        label: const Text('Tempel'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ValueListenableBuilder(
                      valueListenable: _code,
                      builder: (_, value, _) => FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed:
                            !_busy && _wait == null && value.text.length == 6
                            ? _pair
                            : null,
                        child: Text(_busy ? 'Memasang…' : 'Pasang'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CodeFormatter extends TextInputFormatter {
  const _CodeFormatter();

  static final _invalid = RegExp(
    '[^$pairingCodeAlphabet]',
    caseSensitive: false,
  );

  static String clean(String input) {
    final code = input.replaceAll(_invalid, '').toUpperCase();
    return code.length > 6 ? code.substring(0, 6) : code;
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final code = clean(newValue.text);
    if (code == newValue.text) return newValue;
    final offset = newValue.selection.extentOffset.clamp(
      0,
      newValue.text.length,
    );
    return TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(
        offset: clean(newValue.text.substring(0, offset)).length,
      ),
    );
  }
}
