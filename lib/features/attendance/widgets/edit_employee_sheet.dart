import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/adaptive_modal.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/app_logger.dart';
import '../models/employee.dart';
import '../providers/attendance_providers.dart';
import 'employee_branch_sheet.dart';

class EditEmployeeSheet extends ConsumerStatefulWidget {
  final Employee employee;
  final VoidCallback onUpdated;

  const EditEmployeeSheet({
    super.key,
    required this.employee,
    required this.onUpdated,
  });

  @override
  ConsumerState<EditEmployeeSheet> createState() => _EditEmployeeSheetState();
}

class _EditEmployeeSheetState extends ConsumerState<EditEmployeeSheet> {
  late final TextEditingController _nameController;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.employee.name);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canEditAttendance = canWidget(ref, Perm.attendanceManage);
    final canManageStaff = canWidget(ref, Perm.staffManage);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.radius2xl),
        ),
      ),
      padding: EdgeInsets.only(
        bottom:
            MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom +
            AppTheme.spacingMd,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle bar
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Judul
            Text(
              'Edit — ${widget.employee.name}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),

            const SizedBox(height: 24),

            if (canEditAttendance) ...[
              // ── Ganti Nama ──
              const Text(
                'Nama Karyawan',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        hintText: 'Nama karyawan',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: _isSubmitting ? null : _updateName,
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Simpan'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ],

            if (canManageStaff) ...[
              // ── Kelola Cabang ──
              _buildActionTile(
                icon: Icons.store_mall_directory_outlined,
                iconColor: AppColors.primary,
                title: 'Cabang Absensi',
                subtitle: 'Atur cabang tempat karyawan boleh absen',
                onTap: _showBranchSheet,
              ),

              const SizedBox(height: 10),

              // ── Reset PIN ──
              _buildActionTile(
                icon: Icons.lock_reset,
                iconColor: AppColors.warning,
                title: 'Reset PIN',
                subtitle: 'Atur ulang PIN karyawan ini',
                onTap: () => _showResetPinDialog(),
              ),

              const SizedBox(height: 10),
            ],

            if (canEditAttendance)
              // ── Aktifkan / Nonaktifkan ──
              _buildActionTile(
                icon: widget.employee.isActive
                    ? Icons.person_off_outlined
                    : Icons.person_outlined,
                iconColor: widget.employee.isActive
                    ? AppColors.error
                    : AppColors.success,
                title: widget.employee.isActive
                    ? 'Nonaktifkan'
                    : 'Aktifkan Kembali',
                subtitle: widget.employee.isActive
                    ? 'Karyawan tidak akan bisa absen lagi'
                    : 'Karyawan bisa kembali absen',
                onTap: () => _confirmToggleActive(),
              ),

            if (!canEditAttendance && !canManageStaff)
              const Text(
                'Anda tidak memiliki izin mengubah karyawan ini.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),

            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _isSubmitting ? null : onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 20, color: iconColor),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Actions ──

  void _showBranchSheet() {
    showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EmployeeBranchSheet(
        employee: widget.employee,
        onUpdated: widget.onUpdated,
      ),
    );
  }

  Future<void> _updateName() async {
    final newName = _nameController.text.trim();
    if (newName.isEmpty || newName == widget.employee.name) return;

    setState(() => _isSubmitting = true);

    try {
      final repository = ref.read(attendanceRepositoryProvider);
      await repository.updateEmployee(widget.employee.id, name: newName);

      widget.onUpdated();

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Nama berhasil diubah menjadi $newName'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            ),
          ),
        );
      }
    } catch (e, stackTrace) {
      AppLogger.error(
        'Error updating employee name',
        tag: 'ManageEmployeesScreen',
        error: e,
        stackTrace: stackTrace,
      );
      setState(() => _isSubmitting = false);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userMessage(e))));
      }
    }
  }

  void _showResetPinDialog() {
    final pinController = TextEditingController();
    final confirmController = TextEditingController();
    final actorPinController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool isResetting = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusXl),
              ),
              title: const Row(
                children: [
                  Icon(Icons.lock_reset, color: AppColors.warning, size: 22),
                  SizedBox(width: 10),
                  Text(
                    'Reset PIN',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Atur PIN baru untuk ${widget.employee.name}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: actorPinController,
                      decoration: const InputDecoration(
                        labelText: 'PIN Anda (6 digit)',
                        prefixIcon: Icon(Icons.verified_user_outlined),
                      ),
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      validator: (v) {
                        if (v == null || v.length != 6) {
                          return 'PIN Anda harus 6 digit';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: pinController,
                      decoration: const InputDecoration(
                        labelText: 'PIN Baru (6 digit)',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      validator: (v) {
                        if (v == null || v.isEmpty) {
                          return 'PIN tidak boleh kosong';
                        }
                        if (v.length != 6) {
                          return 'PIN harus 6 digit';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: confirmController,
                      decoration: const InputDecoration(
                        labelText: 'Konfirmasi PIN Baru',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      validator: (v) {
                        if (v != pinController.text) return 'PIN tidak cocok';
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isResetting
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text(
                    'Batal',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
                ElevatedButton(
                  onPressed: isResetting
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;

                          setDialogState(() => isResetting = true);

                          try {
                            final repository = ref.read(
                              attendanceRepositoryProvider,
                            );
                            await repository.setPin(
                              widget.employee.id,
                              pinController.text,
                              actorPin: actorPinController.text,
                            );

                            if (context.mounted) {
                              Navigator.of(context).pop(); // tutup dialog
                            }
                            if (!mounted) return;
                            Navigator.of(this.context).pop(); // tutup sheet

                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'PIN ${widget.employee.name} berhasil direset',
                                ),
                                backgroundColor: AppColors.success,
                                behavior: SnackBarBehavior.floating,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppTheme.radiusSm,
                                  ),
                                ),
                              ),
                            );
                          } catch (e) {
                            setDialogState(() => isResetting = false);
                            if (!mounted) return;
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(content: Text(userMessage(e))),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.warning,
                  ),
                  child: isResetting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Reset PIN'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _confirmToggleActive() {
    final isCurrentlyActive = widget.employee.isActive;
    final name = widget.employee.name;

    showDialog(
      context: context,
      builder: (dialogContext) {
        bool isProcessing = false;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusXl),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color:
                          (isCurrentlyActive
                                  ? AppColors.error
                                  : AppColors.success)
                              .withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isCurrentlyActive
                          ? Icons.person_off_outlined
                          : Icons.person_outlined,
                      color: isCurrentlyActive
                          ? AppColors.error
                          : AppColors.success,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      isCurrentlyActive
                          ? 'Nonaktifkan $name?'
                          : 'Aktifkan $name?',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              content: Text(
                isCurrentlyActive
                    ? 'Karyawan tidak akan bisa absen lagi.'
                    : 'Karyawan akan bisa kembali absen.',
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isProcessing
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text(
                    'Batal',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
                ElevatedButton(
                  onPressed: isProcessing
                      ? null
                      : () async {
                          setDialogState(() => isProcessing = true);

                          try {
                            final repository = ref.read(
                              attendanceRepositoryProvider,
                            );
                            await repository.updateEmployee(
                              widget.employee.id,
                              isActive: !isCurrentlyActive,
                            );

                            widget.onUpdated();

                            if (context.mounted) {
                              Navigator.of(context).pop(); // dialog
                            }
                            if (!mounted) return;
                            Navigator.of(this.context).pop(); // sheet

                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isCurrentlyActive
                                      ? '$name dinonaktifkan'
                                      : '$name diaktifkan kembali',
                                ),
                                backgroundColor: isCurrentlyActive
                                    ? AppColors.warning
                                    : AppColors.success,
                                behavior: SnackBarBehavior.floating,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppTheme.radiusSm,
                                  ),
                                ),
                              ),
                            );
                          } catch (e) {
                            setDialogState(() => isProcessing = false);
                            if (!mounted) return;
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(content: Text(userMessage(e))),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isCurrentlyActive
                        ? AppColors.error
                        : AppColors.success,
                  ),
                  child: isProcessing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          isCurrentlyActive
                              ? 'Ya, Nonaktifkan'
                              : 'Ya, Aktifkan',
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
