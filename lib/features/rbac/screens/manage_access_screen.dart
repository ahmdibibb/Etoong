import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../models/store_member.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/responsive.dart';

/// Kelola akses staf: menetapkan peran anggota toko.
///
/// Tombol di layar ini hanya tampil bila pengguna memegang `staff.manage`.
/// Server tetap menolak perubahan dari peran lain (termasuk manajer).
class ManageAccessScreen extends ConsumerWidget {
  const ManageAccessScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final membersAsync = ref.watch(storeMembersProvider);
    final canManage = canWidget(ref, Perm.staffManage);
    final myRole = ref.watch(currentRoleProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Akses'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.read(storeMembersProvider.notifier).refresh(),
          ),
        ],
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => const _MemberDialog(),
              ),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Tambah Anggota'),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: context.isTablet ? 900 : double.infinity,
            ),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.accentContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        size: 18,
                        color: AppColors.accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          canManage
                              ? 'Peran Anda: ${StoreRole.labelOf(myRole)}. '
                                    'Perubahan peran berlaku seketika di server.'
                              : 'Hanya pemilik toko yang dapat mengubah akses staf.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: membersAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, _) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text('Gagal memuat anggota: $error'),
                      ),
                    ),
                    data: (members) {
                      if (members.isEmpty) {
                        return const Center(
                          child: Text('Belum ada anggota terdaftar'),
                        );
                      }
                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                        itemCount: members.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) => _MemberTile(
                          member: members[index],
                          canManage: canManage,
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MemberTile extends ConsumerWidget {
  const _MemberTile({required this.member, required this.canManage});

  final StoreMember member;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOwner = member.role == StoreRole.owner;
    final editable = canManage && !isOwner && member.isActive;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
        color: member.isActive ? AppColors.surface : AppColors.surfaceLight,
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.surfaceLight,
            child: Text(
              member.displayName.substring(0, 1).toUpperCase(),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.displayName,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: member.isActive
                        ? AppColors.textPrimary
                        : AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  member.email ?? '',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (editable)
            PopupMenuButton<String>(
              tooltip: 'Ubah peran',
              onSelected: (role) async {
                if (role == member.role) return;
                final error = role == '__deactivate__'
                    ? await ref
                          .read(storeMembersProvider.notifier)
                          .deactivate(member.userId)
                    : await ref
                          .read(storeMembersProvider.notifier)
                          .setRole(email: member.email ?? '', role: role);
                if (!context.mounted) return;
                if (error != null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(error),
                      backgroundColor: AppColors.error,
                    ),
                  );
                }
              },
              itemBuilder: (context) => [
                for (final role in StoreRole.assignable)
                  PopupMenuItem(
                    value: role,
                    child: Text(StoreRole.labelOf(role)),
                  ),
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: '__deactivate__',
                  child: Text(
                    'Nonaktifkan akses',
                    style: TextStyle(color: AppColors.error),
                  ),
                ),
              ],
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isOwner
                    ? AppColors.accentContainer
                    : AppColors.surfaceLight,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                StoreRole.labelOf(member.role),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          if (!member.isActive)
            const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Text(
                'Nonaktif',
                style: TextStyle(fontSize: 10, color: AppColors.error),
              ),
            ),
        ],
      ),
    );
  }
}

class _MemberDialog extends ConsumerStatefulWidget {
  const _MemberDialog();

  @override
  ConsumerState<_MemberDialog> createState() => _MemberDialogState();
}

class _MemberDialogState extends ConsumerState<_MemberDialog> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  String _role = StoreRole.cashier;
  bool _saving = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah / Ubah Anggota'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Email pengguna',
                helperText: 'Pengguna harus sudah memiliki akun',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final text = value?.trim() ?? '';
                if (!text.contains('@')) return 'Email tidak valid';
                return null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _role,
              decoration: const InputDecoration(
                labelText: 'Peran',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final role in StoreRole.assignable)
                  DropdownMenuItem(
                    value: role,
                    child: Text(StoreRole.labelOf(role)),
                  ),
              ],
              onChanged: (value) =>
                  setState(() => _role = value ?? StoreRole.cashier),
            ),
            const SizedBox(height: 8),
            Text(
              StoreRole.descriptions[_role] ?? '',
              style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Menyimpan...' : 'Simpan'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final error = await ref
        .read(storeMembersProvider.notifier)
        .setRole(email: _emailController.text.trim(), role: _role);

    if (!mounted) return;
    setState(() => _saving = false);

    if (error == null) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Peran anggota disimpan')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    }
  }
}
