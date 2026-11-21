import 'dart:math';

import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../widgets/sheet_surface.dart';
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
  });

  final String employeeId;
  final String name;
  final String role;
  final List<String> branchIds;
  final String initialPin;
  final String actorPin;
}

/// Form tambah karyawan / buat akun. PIN diisi lewat [PinPad], bukan kolom teks.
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
  });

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
  final _nameController = TextEditingController();
  // Satu id per isian; server memakainya sebagai kunci idempotensi.
  final String _employeeId = uuidV4();
  var _role = 'staff';
  final _branchIds = <String>{};
  String? _initialPin;
  String? _actorPin;
  String? _error;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.lockedName != null) _nameController.text = widget.lockedName!;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  List<MapEntry<String, String>> get _roles => teamRoleLabels.entries
      .where((entry) => entry.key != 'owner')
      // D-08: Manajer hanya boleh membuat/mengelola Kasir, Gudang, Staf.
      .where((entry) => widget.actorRole != 'manager' || entry.key != 'manager')
      .toList();

  Future<void> _pickPin({required bool initial}) async {
    final pin = await showPinPadSheet(
      context: context,
      title: initial ? 'PIN awal karyawan' : 'PIN Anda',
      subtitle: initial ? '6 digit, diminta saat absen' : 'Konfirmasi tindakan',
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
    final name = widget.lockedName ?? _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Nama karyawan wajib diisi');
      return;
    }
    if (name.length > 100) {
      setState(() => _error = 'Nama karyawan maksimal 100 karakter');
      return;
    }
    if (_initialPin == null) {
      setState(() => _error = 'PIN awal belum diisi');
      return;
    }
    if (_actorPin == null) {
      setState(() => _error = 'PIN Anda belum diisi');
      return;
    }
    final values = TeamMemberFormValues(
      employeeId: _employeeId,
      name: name,
      role: _role,
      branchIds: _branchIds.toList(),
      initialPin: _initialPin!,
      actorPin: _actorPin!,
    );
    final submit = widget.onSubmit;
    if (submit == null) {
      Navigator.pop(context, values);
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await submit(values);
      if (mounted) Navigator.pop(context, values);
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error =
              'Karyawan belum dapat disimpan. Periksa isian dan coba lagi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetSurface(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppTheme.spacingLg,
          right: AppTheme.spacingLg,
          top: AppTheme.spacingLg,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppTheme.spacingLg,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppTheme.spacingMd),
              if (widget.lockedName == null)
                TextField(
                  key: const Key('team-form-name'),
                  controller: _nameController,
                  enabled: !_submitting,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Nama karyawan'),
                ),
              if (widget.withAccessFields) ...[
                const SizedBox(height: AppTheme.spacingSm),
                DropdownButtonFormField<String>(
                  key: const Key('team-form-role'),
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
                      : (value) => setState(() {
                          _role = value ?? 'staff';
                          if (_role == 'cashier') _branchIds.clear();
                        }),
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
                          onSelected: _role == 'cashier' || _submitting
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
              ],
              const SizedBox(height: AppTheme.spacingMd),
              OutlinedButton.icon(
                key: const Key('team-form-initial-pin'),
                onPressed: _submitting ? null : () => _pickPin(initial: true),
                icon: const Icon(Icons.pin_outlined),
                label: Text(
                  _initialPin == null
                      ? 'Atur PIN awal'
                      : 'PIN awal sudah diisi',
                ),
              ),
              const SizedBox(height: AppTheme.spacingSm),
              OutlinedButton.icon(
                key: const Key('team-form-actor-pin'),
                onPressed: _submitting ? null : () => _pickPin(initial: false),
                icon: const Icon(Icons.lock_outline),
                label: Text(
                  _actorPin == null ? 'Isi PIN Anda' : 'PIN Anda sudah diisi',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppTheme.spacingSm),
                Text(
                  _error!,
                  key: const Key('team-form-error'),
                  style: const TextStyle(
                    color: Color(0xFFB91C1C),
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: AppTheme.spacingMd),
              FilledButton(
                key: const Key('team-form-submit'),
                onPressed: _submitting ? null : _submit,
                child: Text(_submitting ? 'Menyimpan…' : widget.submitLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String uuidV4() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
