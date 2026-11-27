import 'dart:math';

import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../utils/app_error_message.dart';
import '../../../widgets/sheet_surface.dart';
import '../models/team_member.dart';
import '../services/employee_service.dart';
import 'pin_pad_sheet.dart';

const teamRoleLabels = <String, String>{
  'owner': 'Pemilik',
  'manager': 'Manajer',
  'cashier': 'Kasir',
  'warehouse': 'Gudang',
  'staff': 'Staf',
};

class TeamMemberFormValues {
  const TeamMemberFormValues({
    required this.employeeId,
    required this.name,
    required this.role,
    required this.branchIds,
    required this.initialPin,
    required this.actorPin,
    this.position,
    this.phone,
    this.employeeNumber,
    this.contactEmail,
  });

  final String employeeId;
  final String name;
  final String role;
  final List<String> branchIds;
  final String? initialPin;
  final String? actorPin;
  final String? position;
  final String? phone;
  final String? employeeNumber;
  final String? contactEmail;
}

/// Form tambah atau ubah data karyawan, serta buat akun untuk karyawan lama.
class TeamMemberForm extends StatefulWidget {
  const TeamMemberForm({
    super.key,
    required this.title,
    required this.submitLabel,
    required this.branches,
    required this.actorRole,
    this.lockedName,
    this.withAccessFields = true,
    this.onSubmit,
  }) : _member = null;

  TeamMemberForm.edit({
    super.key,
    required TeamMember member,
    required this.onSubmit,
  }) : _member = member,
       title = 'Ubah data ${member.name}',
       submitLabel = 'Simpan',
       branches = const {},
       actorRole = '',
       lockedName = member.name,
       withAccessFields = false;

  final TeamMember? _member;
  final String title;
  final String submitLabel;
  final Map<String, String> branches;
  final String actorRole;
  final String? lockedName;
  final bool withAccessFields;
  final Future<void> Function(TeamMemberFormValues)? onSubmit;

  @override
  State<TeamMemberForm> createState() => _TeamMemberFormState();
}

class _TeamMemberFormState extends State<TeamMemberForm> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  late final _position = TextEditingController(text: widget._member?.position);
  late final _phone = TextEditingController(text: widget._member?.phone);
  late final _employeeNumber = TextEditingController(
    text: widget._member?.employeeNumber,
  );
  late final _contactEmail = TextEditingController(
    text: widget._member?.contactEmail,
  );
  // Satu id per isian; server memakainya sebagai kunci idempotensi.
  late final String _employeeId = widget._member?.employeeId ?? uuidV4();
  bool get _editing => widget._member != null;
  var _role = 'staff';
  final _branchIds = <String>{};
  String? _initialPin;
  String? _actorPin;
  String? _error;
  bool _submitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _position.dispose();
    _phone.dispose();
    _employeeNumber.dispose();
    _contactEmail.dispose();
    super.dispose();
  }

  List<MapEntry<String, String>> get _roles => teamRoleLabels.entries
      .where((entry) => entry.key != 'owner')
      // D-08: Manajer hanya boleh membuat/mengelola Kasir, Gudang, Staf.
      .where((entry) => widget.actorRole != 'manager' || entry.key != 'manager')
      .toList();

  Future<void> _pickPin({required bool initial}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final pin = await showPinPadSheet(
      submitOnComplete: !initial,
      context: context,
      title: initial ? 'PIN awal karyawan' : 'PIN Anda',
      subtitle: initial ? 'Masukkan 6 digit.' : 'Konfirmasi tindakan',
    );
    if (pin == null || !mounted) return;
    setState(() {
      if (initial) {
        _initialPin = pin;
      } else {
        _actorPin = pin;
      }
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final name = widget.lockedName ?? _nameController.text.trim();
    if (!_editing && name.isEmpty) {
      setState(() => _error = 'Nama karyawan wajib diisi');
      return;
    }
    if (!_editing && name.length > 100) {
      setState(() => _error = 'Nama karyawan maksimal 100 karakter');
      return;
    }
    final invalidFields = _formKey.currentState!.validateGranularly();
    if (invalidFields.isNotEmpty) {
      setState(() => _error = null);
      final field = invalidFields.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (field.mounted) Scrollable.ensureVisible(field.context);
      });
      return;
    }
    if (!_editing && _actorPin == null) {
      setState(() => _error = 'PIN Anda belum diisi');
      return;
    }
    final values = TeamMemberFormValues(
      employeeId: _employeeId,
      name: name,
      role: _role,
      branchIds: _branchIds.toList(),
      initialPin: _initialPin,
      actorPin: _actorPin,
      position: _blankToNull(_position.text.trim()),
      phone: _blankToNull(_normalizePhone(_phone.text)),
      employeeNumber: _blankToNull(_employeeNumber.text.trim().toUpperCase()),
      contactEmail: _blankToNull(_contactEmail.text.trim().toLowerCase()),
    );
    final submit = widget.onSubmit;
    if (submit == null) {
      Navigator.pop(context, values);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await submit(values);
      if (mounted) Navigator.pop(context, values);
    } catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = error is EmployeeBranchAccessException
              ? error.message
              : userMessage(
                  error,
                  fallback:
                      'Karyawan belum dapat disimpan. Periksa isian dan coba lagi.',
                );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SheetSurface(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppTheme.spacingLg),
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: AppTheme.spacingMd),
                if (widget.lockedName == null)
                  TextField(
                    key: const Key('team-form-name'),
                    controller: _nameController,
                    enabled: !_submitting,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Nama karyawan',
                    ),
                  ),
                if (widget.withAccessFields || _editing) ..._profileFields(),
                if (widget.withAccessFields) ...[
                  const SizedBox(height: AppTheme.spacingSm),
                  DropdownButtonFormField<String>(
                    key: const Key('team-form-role'),
                    isExpanded: true,
                    initialValue: _role,
                    decoration: const InputDecoration(labelText: 'Peran'),
                    items: _roles
                        .map(
                          (entry) => DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                        )
                        .toList(),
                    onChanged: _submitting
                        ? null
                        : (value) => setState(() => _role = value ?? 'staff'),
                  ),
                  const SizedBox(height: AppTheme.spacingMd),
                  const Text(
                    'Cabang aktif',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: AppTheme.spacingSm),
                  Wrap(
                    spacing: AppTheme.spacingSm,
                    runSpacing: AppTheme.spacingSm,
                    children: widget.branches.entries
                        .map(
                          (entry) => FilterChip(
                            key: Key('team-form-branch-${entry.key}'),
                            label: Text(entry.value),
                            selected: _branchIds.contains(entry.key),
                            onSelected: _submitting
                                ? null
                                : (selected) => setState(() {
                                    if (selected) {
                                      _branchIds.add(entry.key);
                                    } else {
                                      _branchIds.remove(entry.key);
                                    }
                                  }),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: AppTheme.spacingSm),
                  const Text(
                    'Satu PIN berlaku di semua cabang yang dipilih.',
                    key: Key('team-form-branch-helper'),
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                ],
                if (!_editing) ...[
                  const SizedBox(height: AppTheme.spacingMd),
                  Text(
                    _initialPin == null
                        ? 'PIN awal: 123456'
                        : 'PIN pilihan sudah diisi',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppTheme.spacingSm),
                  OutlinedButton.icon(
                    key: const Key('team-form-initial-pin'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _submitting
                        ? null
                        : () => _pickPin(initial: true),
                    icon: const Icon(Icons.pin_outlined),
                    label: const Text('Pakai PIN lain'),
                  ),
                  if (_initialPin != null)
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: _submitting
                          ? null
                          : () => setState(() {
                              _initialPin = null;
                              _error = null;
                            }),
                      child: const Text('Pakai 123456'),
                    ),
                  const SizedBox(height: AppTheme.spacingSm),
                  OutlinedButton.icon(
                    key: const Key('team-form-actor-pin'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _submitting
                        ? null
                        : () => _pickPin(initial: false),
                    icon: const Icon(Icons.lock_outline),
                    label: Text(
                      _actorPin == null
                          ? 'Isi PIN Anda'
                          : 'PIN Anda sudah diisi',
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: AppTheme.spacingSm),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      key: const Key('team-form-error'),
                      style: const TextStyle(
                        color: AppColors.errorText,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppTheme.spacingMd),
                FilledButton(
                  key: const Key('team-form-submit'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: _submitting ? null : _submit,
                  child: Text(_submitting ? 'Menyimpan…' : widget.submitLabel),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _profileFields() => [
    const SizedBox(height: AppTheme.spacingSm),
    TextFormField(
      key: const Key('team-form-position'),
      controller: _position,
      enabled: !_submitting,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.next,
      decoration: const InputDecoration(
        labelText: 'Posisi',
        hintText: 'Pekerja Lepas',
        floatingLabelBehavior: FloatingLabelBehavior.always,
        errorMaxLines: 3,
      ),
      validator: (value) => value!.trim().runes.length > 60
          ? 'Posisi maksimal 60 karakter.'
          : null,
    ),
    const SizedBox(height: AppTheme.spacingSm),
    TextFormField(
      key: const Key('team-form-phone'),
      controller: _phone,
      enabled: !_submitting,
      keyboardType: TextInputType.phone,
      textInputAction: TextInputAction.next,
      decoration: const InputDecoration(
        labelText: 'No ponsel',
        hintText: '08, 62, atau +62',
        errorMaxLines: 4,
      ),
      validator: (value) {
        final phone = _normalizePhone(value!);
        return phone.isEmpty || _phoneFormat.hasMatch(phone)
            ? null
            : 'No ponsel harus diawali 08, 62, atau +62 dan berisi 10–15 digit.';
      },
    ),
    const SizedBox(height: AppTheme.spacingSm),
    TextFormField(
      key: const Key('team-form-employee-number'),
      controller: _employeeNumber,
      enabled: !_submitting,
      textCapitalization: TextCapitalization.characters,
      textInputAction: TextInputAction.next,
      autocorrect: false,
      decoration: InputDecoration(
        labelText: 'NIP',
        floatingLabelBehavior: FloatingLabelBehavior.always,
        hintText: _editing
            ? 'Kosongkan untuk mempertahankan NIP'
            : 'Kosongkan untuk nomor otomatis',
        hintMaxLines: 2,
        errorMaxLines: 3,
      ),
      validator: (value) {
        final employeeNumber = value!.trim();
        return employeeNumber.isEmpty ||
                _employeeNumberFormat.hasMatch(employeeNumber)
            ? null
            : 'NIP harus berisi 4–20 huruf A–Z atau angka.';
      },
    ),
    const SizedBox(height: AppTheme.spacingSm),
    TextFormField(
      key: const Key('team-form-contact-email'),
      controller: _contactEmail,
      enabled: !_submitting,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.done,
      autocorrect: false,
      decoration: const InputDecoration(
        labelText: 'Email',
        helperText: 'Hanya untuk kontak, tidak dipakai untuk masuk',
        helperMaxLines: 3,
        errorMaxLines: 3,
      ),
      validator: (value) {
        final email = value!.trim().toLowerCase();
        if (email.runes.length > 254) return 'Email maksimal 254 karakter.';
        return email.isEmpty || _emailFormat.hasMatch(email)
            ? null
            : 'Masukkan alamat email yang valid.';
      },
    ),
  ];
}

final _phoneSeparators = RegExp(r'[\s-]');
final _phoneFormat = RegExp(r'^(?:08|\+?62)[0-9]{8,13}$');
final _employeeNumberFormat = RegExp(r'^[A-Za-z0-9]{4,20}$');
final _emailFormat = RegExp(r'^[^@\s]+@[^@\s.]+(?:\.[^@\s.]+)+$');

String _normalizePhone(String value) =>
    value.trim().replaceAll(_phoneSeparators, '');

String? _blankToNull(String value) => value.isEmpty ? null : value;

String uuidV4() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
