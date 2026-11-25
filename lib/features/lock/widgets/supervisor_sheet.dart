import 'package:flutter/material.dart';

import '../../devices/models/device_models.dart';
import '../../pin/widgets/pin_pad.dart';

class SupervisorSheet extends StatefulWidget {
  const SupervisorSheet({
    super.key,
    required this.people,
    required this.loginWithPin,
    required this.loginWithEmail,
  });

  final List<DeviceEmployee> people;
  final Future<String?> Function(DeviceEmployee person, String pin)
  loginWithPin;
  final Future<String?> Function(String email, String password) loginWithEmail;

  @override
  State<SupervisorSheet> createState() => _SupervisorSheetState();
}

class _SupervisorSheetState extends State<SupervisorSheet> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  DeviceEmployee? _person;
  bool _useEmail = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit(Future<String?> Function() login) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await login();
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final minimum = TextButton.styleFrom(minimumSize: const Size(48, 48));
    final person = _person;
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            8,
            24,
            24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    person?.name ??
                        (_useEmail
                            ? 'Masuk sebagai Pemilik'
                            : 'Pilih pengawas'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  if (person != null)
                    PinPad(
                      isLoading: _busy,
                      onPinSubmitted: (pin) =>
                          _submit(() => widget.loginWithPin(person, pin)),
                    )
                  else if (_useEmail) ...[
                    TextField(
                      controller: _email,
                      enabled: !_busy,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.username],
                      decoration: const InputDecoration(
                        labelText: 'Email Pemilik',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _password,
                      enabled: !_busy,
                      obscureText: true,
                      autofillHints: const [AutofillHints.password],
                      decoration: const InputDecoration(
                        labelText: 'Kata sandi',
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: _busy
                          ? null
                          : () {
                              if (_email.text.trim().isEmpty ||
                                  _password.text.isEmpty) {
                                setState(
                                  () => _error = 'Isi email dan kata sandi.',
                                );
                                return;
                              }
                              _submit(
                                () => widget.loginWithEmail(
                                  _email.text,
                                  _password.text,
                                ),
                              );
                            },
                      child: Text(_busy ? 'Memeriksa…' : 'Masuk'),
                    ),
                  ] else if (widget.people.isEmpty) ...[
                    const Text(
                      'Tidak ada Manajer atau Pemilik di daftar perangkat ini.',
                    ),
                    TextButton(
                      style: minimum,
                      onPressed: () => setState(() => _useEmail = true),
                      child: const Text('Masuk dengan email'),
                    ),
                  ] else
                    for (final option in widget.people)
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: option.locked
                            ? null
                            : () => setState(() => _person = option),
                        child: Text(
                          option.locked
                              ? '${option.name} (PIN terkunci)'
                              : option.name,
                        ),
                      ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ),
                  if (person != null)
                    TextButton(
                      style: minimum,
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _person = null;
                              _error = null;
                            }),
                      child: const Text('Pilih nama lain'),
                    ),
                  TextButton(
                    style: minimum,
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    child: const Text('Batal'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
