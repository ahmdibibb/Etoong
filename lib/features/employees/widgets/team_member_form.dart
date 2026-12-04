import 'dart:math';

import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/indonesian_phone.dart';
import '../../../widgets/anchored_select.dart';
import '../../../widgets/sheet_surface.dart';
import '../models/team_member.dart';
import '../services/employee_service.dart';
import 'pin_pad_sheet.dart';

const teamRoleLabels = <String, String>{
  'owner': 'Pemilik',
  'manager': 'Manajer',
  'cashier': 'Kasir',
  'warehouse': 'Gudang',
  'staff': 'Staf (tidak dipakai lagi)',
};

class TeamMemberFormValues {
  const TeamMemberFormValues({
    required this.employeeId,
    required this.name,
    required this.role,
    required this.branchIds,
    required this.initialPin,
    required this.actorPin,
    this.storeId,
    this.position,
    this.phone,
    this.employeeNumber,
    this.contactEmail,
  });

  final String employeeId;
  final String name;
  final String role;
  final String? storeId;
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
    this.initialStoreId,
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
       initialStoreId = null,
       lockedName = member.name,
       withAccessFields = false;

  final TeamMember? _member;
  final String title;
  final String submitLabel;
  final Map<String, String> branches;
  final String actorRole;
  final String? initialStoreId;
  final String? lockedName;
  final bool withAccessFields;
  final Future<void> Function(TeamMemberFormValues)? onSubmit;

  @override
  State<TeamMemberForm> createState() => _TeamMemberFormState();
}

class _TeamMemberFormState extends State<TeamMemberForm> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _nameFocus = FocusNode();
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
  var _role = 'cashier';
  late String? _storeId = widget.initialStoreId;
  final _additionalStores = <String>{};
  bool get _isOwner => widget.actorRole == 'owner';
  String? get _origin =>
      widget.branches.containsKey(_storeId) ? _storeId : null;
  bool _originSaved = false;
  String? _initialPin;
  String? _error;
  bool _submitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocus.dispose();
    _position.dispose();
    _phone.dispose();
    _employeeNumber.dispose();
    _contactEmail.dispose();
    super.dispose();
  }

  List<MapEntry<String, String>> get _roles => teamRoleLabels.entries
      .where((entry) => entry.key != 'owner' && entry.key != 'staff')
      // D-08 & K50: Manajer hanya boleh membuat/mengelola Kasir dan Gudang.
      .where((entry) => widget.actorRole != 'manager' || entry.key != 'manager')
      .toList();

  Future<void> _pickInitialPin() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final pin = await showPinPadSheet(
      context: context,
      title: 'PIN awal karyawan',
      subtitle: 'Masukkan 6 digit.',
    );
    if (pin == null || !mounted) return;
    setState(() {
      _initialPin = pin;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final origin = _origin;
    if (_submitting || (widget.withAccessFields && origin == null)) return;
    final name = widget.lockedName ?? _nameController.text.trim();
    final invalidFields = _formKey.currentState!.validateGranularly();
    if (invalidFields.isNotEmpty) {
      setState(() => _error = null);
      final field = invalidFields.first;
      if (field.widget.key == const Key('team-form-name')) {
        _nameFocus.requestFocus();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (field.mounted) Scrollable.ensureVisible(field.context);
      });
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final actorPin = _editing
          ? null
          : await showPinPadSheet(
              context: context,
              title: 'Konfirmasi dengan PIN Anda',
              subtitle: widget.withAccessFields
                  ? 'Untuk keamanan, masukkan PIN Anda sebelum menambah karyawan.'
                  : 'Untuk keamanan, masukkan PIN Anda sebelum membuat akun karyawan.',
              submitOnComplete: true,
            );
      if (!mounted) return;
      if (!_editing && actorPin == null) {
        setState(() => _submitting = false);
        return;
      }
      final values = TeamMemberFormValues(
        employeeId: _employeeId,
        name: name,
        role: _role,
        storeId: origin,
        branchIds: [
          ?origin,
          if (_isOwner)
            ..._additionalStores.where(
              (id) => id != origin && widget.branches.containsKey(id),
            ),
        ],
        initialPin: _initialPin,
        actorPin: actorPin,
        position: _blankToNull(_position.text.trim()),
        phone: _blankToNull(stripPhoneSeparators(_phone.text)),
        employeeNumber: _blankToNull(_employeeNumber.text.trim().toUpperCase()),
        contactEmail: _blankToNull(_contactEmail.text.trim().toLowerCase()),
      );
      await widget.onSubmit?.call(values);
      if (mounted) Navigator.pop(context, values);
    } catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          if (error is EmployeeBranchAccessException) _originSaved = true;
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
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .9,
        ),
        child: SheetSurface(
          child: Theme(
            data: theme.copyWith(
              inputDecorationTheme: theme.inputDecorationTheme.copyWith(
                border:
                    theme.inputDecorationTheme.border ??
                    const OutlineInputBorder(),
                floatingLabelBehavior: FloatingLabelBehavior.auto,
                constraints: const BoxConstraints(minHeight: 48),
              ),
            ),
            child: Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AppTheme.spacingLg,
                        AppTheme.spacingLg,
                        AppTheme.spacingLg,
                        AppTheme.spacingSm,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            widget.title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: AppTheme.spacingMd),
                          if (widget.lockedName == null)
                            TextFormField(
                              key: const Key('team-form-name'),
                              controller: _nameController,
                              focusNode: _nameFocus,
                              enabled: !_submitting,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Nama karyawan *',
                                errorMaxLines: 2,
                              ),
                              validator: (value) {
                                final name = value!.trim();
                                if (name.isEmpty) {
                                  return 'Nama karyawan wajib diisi';
                                }
                                if (name.length > 100) {
                                  return 'Nama karyawan maksimal 100 karakter';
                                }
                                return null;
                              },
                            ),
                          if (widget.withAccessFields || _editing)
                            ..._profileFields(),
                          if (widget.withAccessFields) ...[
                            const SizedBox(height: AppTheme.spacingSm),
                            DropdownButtonFormField<String>(
                              key: const Key('team-form-role'),
                              isExpanded: true,
                              initialValue: _role,
                              decoration: const InputDecoration(
                                labelText: 'Peran *',
                              ),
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
                                  : (value) => setState(
                                      () => _role = value ?? 'cashier',
                                    ),
                            ),
                            const SizedBox(height: AppTheme.spacingMd),
                            AnchoredSelect<String>(
                              key: const Key('team-form-origin'),
                              label: 'Outlet asal *',
                              placeholder: 'Pilih outlet',
                              value: _origin,
                              options: [
                                for (final entry in widget.branches.entries)
                                  AnchoredSelectOption(
                                    value: entry.key,
                                    label: entry.value,
                                  ),
                              ],
                              enabled:
                                  _isOwner && !_submitting && !_originSaved,
                              onChanged: (id) => setState(() {
                                _storeId = id;
                                _additionalStores.remove(id);
                              }),
                            ),
                            if (_isOwner &&
                                widget.branches.keys.any(
                                  (id) => id != _origin,
                                )) ...[
                              const SizedBox(height: AppTheme.spacingMd),
                              Text(
                                'Juga bertugas di',
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                              const SizedBox(height: AppTheme.spacingSm),
                              Wrap(
                                spacing: AppTheme.spacingSm,
                                runSpacing: AppTheme.spacingSm,
                                children: [
                                  for (final entry in widget.branches.entries)
                                    if (entry.key != _origin)
                                      FilterChip(
                                        key: Key(
                                          'team-form-branch-${entry.key}',
                                        ),
                                        label: Text(entry.value),
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.padded,
                                        selected: _additionalStores.contains(
                                          entry.key,
                                        ),
                                        onSelected: _submitting
                                            ? null
                                            : (selected) => setState(() {
                                                if (selected) {
                                                  _additionalStores.add(
                                                    entry.key,
                                                  );
                                                } else {
                                                  _additionalStores.remove(
                                                    entry.key,
                                                  );
                                                }
                                              }),
                                      ),
                                ],
                              ),
                              const SizedBox(height: AppTheme.spacingSm),
                              const Text(
                                'Satu PIN berlaku di semua outlet yang dipilih.',
                                key: Key('team-form-branch-helper'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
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
                              onPressed: _submitting ? null : _pickInitialPin,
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
                          ],
                          if (!_editing) ...[
                            const SizedBox(height: AppTheme.spacingMd),
                            const Text(
                              'Anda akan diminta PIN Anda untuk konfirmasi.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppTheme.spacingLg,
                      AppTheme.spacingSm,
                      AppTheme.spacingLg,
                      AppTheme.spacingMd,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_error != null) ...[
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              _error!,
                              key: const Key('team-form-error'),
                              style: const TextStyle(
                                color: AppColors.onErrorSurface,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppTheme.spacingSm),
                        ],
                        FilledButton(
                          key: const Key('team-form-submit'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed:
                              _submitting ||
                                  (widget.withAccessFields && _origin == null)
                              ? null
                              : _submit,
                          child: Text(
                            _submitting ? 'Menyimpan…' : widget.submitLabel,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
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
        helperText: 'Contoh: Pekerja Lepas',
        helperMaxLines: 2,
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
        final phone = stripPhoneSeparators(value!);
        return phone.isEmpty || isIndonesianPhone(phone)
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
        helperText: _editing
            ? 'Kosongkan untuk mempertahankan NIP'
            : 'Kosongkan untuk nomor otomatis',
        helperMaxLines: 3,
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

final _employeeNumberFormat = RegExp(r'^[A-Za-z0-9]{4,20}$');
final _emailFormat = RegExp(r'^[^@\s]+@[^@\s.]+(?:\.[^@\s.]+)+$');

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
