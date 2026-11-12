import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/app_logger.dart';
import '../models/employee.dart';
import '../providers/attendance_providers.dart';
import '../widgets/edit_employee_sheet.dart';
import '../../../utils/adaptive_modal.dart';

class ManageEmployeesScreen extends ConsumerStatefulWidget {
  const ManageEmployeesScreen({super.key});

  @override
  ConsumerState<ManageEmployeesScreen> createState() =>
      _ManageEmployeesScreenState();
}

class _ManageEmployeesScreenState extends ConsumerState<ManageEmployeesScreen> {
  @override
  Widget build(BuildContext context) {
    final employeesAsync = ref.watch(allEmployeesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Kelola Karyawan',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
      ),
      body: employeesAsync.when(
        data: (employees) {
          if (employees.isEmpty) {
            return _buildEmptyState();
          }

          return RefreshIndicator(
            onRefresh: () async {
              await ref.read(allEmployeesProvider.notifier).refresh();
            },
            child: ListView.separated(
              padding: const EdgeInsets.all(AppTheme.spacingMd),
              itemCount: employees.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: AppTheme.spacingSm),
              itemBuilder: (context, index) {
                final employee = employees[index];
                return _buildEmployeeItem(employee);
              },
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => _buildError(err),
      ),
      floatingActionButton: canWidget(ref, Perm.attendanceManage)
          ? FloatingActionButton.extended(
              onPressed: () => _showAddEmployeeDialog(),
              icon: const Icon(Icons.person_add),
              label: const Text('Tambah Karyawan'),
              backgroundColor: AppColors.goldBase,
              foregroundColor: Colors.white,
            )
          : null,
    );
  }

  // ══════════════════════════════════════════════
  // EMPLOYEE LIST ITEM
  // ══════════════════════════════════════════════

  Widget _buildEmployeeItem(Employee employee) {
    final avatarColor = _getAvatarColor(employee.name);
    final initials = _getInitials(employee.name);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showEditEmployeeSheet(employee),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spacingMd,
            vertical: 14,
          ),
          decoration: AppColors.cardDecoration(radius: AppTheme.radiusMd),
          child: Row(
            children: [
              // Avatar
              CircleAvatar(
                radius: 22,
                backgroundColor: employee.isActive
                    ? avatarColor.withValues(alpha: 0.15)
                    : AppColors.surfaceLight,
                child: Text(
                  initials,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: employee.isActive
                        ? avatarColor
                        : AppColors.textMuted,
                  ),
                ),
              ),
              const SizedBox(width: 14),

              // Nama
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      employee.name,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: employee.isActive
                            ? AppColors.textPrimary
                            : AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      employee.isActive ? 'Aktif' : 'Nonaktif',
                      style: TextStyle(
                        fontSize: 12,
                        color: employee.isActive
                            ? AppColors.success
                            : AppColors.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),

              // Badge nonaktif
              if (!employee.isActive)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Nonaktif',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.error,
                    ),
                  ),
                ),

              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMuted,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════
  // TAMBAH KARYAWAN DIALOG
  // ══════════════════════════════════════════════

  void _showAddEmployeeDialog() {
    final nameController = TextEditingController();
    final pinController = TextEditingController();
    final confirmPinController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool isSubmitting = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              ),
              title: const Row(
                children: [
                  Icon(Icons.person_add, color: AppColors.goldBase, size: 22),
                  SizedBox(width: 10),
                  Text(
                    'Tambah Karyawan',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Nama
                    TextFormField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Nama Karyawan',
                        hintText: 'Masukkan nama lengkap',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      textCapitalization: TextCapitalization.words,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Nama tidak boleh kosong';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // PIN
                    TextFormField(
                      controller: pinController,
                      decoration: const InputDecoration(
                        labelText: 'PIN (4-6 digit)',
                        hintText: 'Masukkan PIN',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'PIN tidak boleh kosong';
                        }
                        if (value.length < 4) {
                          return 'PIN minimal 4 digit';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Konfirmasi PIN
                    TextFormField(
                      controller: confirmPinController,
                      decoration: const InputDecoration(
                        labelText: 'Konfirmasi PIN',
                        hintText: 'Masukkan PIN lagi',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      validator: (value) {
                        if (value != pinController.text) {
                          return 'PIN tidak cocok';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text(
                    'Batal',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;

                          setDialogState(() => isSubmitting = true);

                          try {
                            final repository = ref.read(
                              attendanceRepositoryProvider,
                            );
                            await repository.addEmployee(
                              name: nameController.text.trim(),
                              pin: pinController.text,
                            );

                            // Refresh lists
                            ref.invalidate(allEmployeesProvider);
                            ref.invalidate(activeEmployeesProvider);

                            if (context.mounted) {
                              Navigator.of(context).pop();
                            }
                            if (!mounted) return;
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  '${nameController.text.trim()} berhasil ditambahkan',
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
                          } catch (e, stackTrace) {
                            AppLogger.error(
                              'Error adding employee',
                              tag: 'ManageEmployeesScreen',
                              error: e,
                              stackTrace: stackTrace,
                            );
                            setDialogState(() => isSubmitting = false);
                            if (!mounted) return;
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Gagal menambahkan karyawan: $e',
                                ),
                                backgroundColor: AppColors.error,
                              ),
                            );
                          }
                        },
                  child: isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Simpan'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ══════════════════════════════════════════════
  // EDIT KARYAWAN BOTTOM SHEET
  // ══════════════════════════════════════════════

  void _showEditEmployeeSheet(Employee employee) {
    showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return EditEmployeeSheet(
          employee: employee,
          onUpdated: () {
            ref.invalidate(allEmployeesProvider);
            ref.invalidate(activeEmployeesProvider);
          },
        );
      },
    );
  }

  // ══════════════════════════════════════════════
  // STATES
  // ══════════════════════════════════════════════

  Widget _buildEmptyState() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(AppTheme.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.people_outline, size: 64, color: AppColors.textMuted),
            SizedBox(height: 16),
            Text(
              'Belum ada karyawan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Tap tombol + untuk menambah karyawan baru',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError(Object error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: AppColors.error),
            const SizedBox(height: 12),
            const Text(
              'Gagal memuat data karyawan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$error',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => ref.invalidate(allEmployeesProvider),
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }

  // ── Helpers ──

  Color _getAvatarColor(String name) {
    const colors = [
      Color(0xFF3B82F6),
      Color(0xFF22C55E),
      Color(0xFFF59E0B),
      Color(0xFFEF4444),
      Color(0xFF8B5CF6),
      Color(0xFFEC4899),
      Color(0xFF14B8A6),
      Color(0xFFF97316),
      Color(0xFF6366F1),
      Color(0xFF06B6D4),
    ];
    final hash = name.codeUnits.fold<int>(0, (sum, c) => sum + c);
    return colors[hash % colors.length];
  }

  String _getInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();
  }
}

