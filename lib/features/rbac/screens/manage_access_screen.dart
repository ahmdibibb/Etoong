import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../config/permissions.dart';
import '../../../models/store_member.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/rbac_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../utils/responsive.dart';
import '../../../widgets/app_bar_navigation_lead.dart';
import '../../../widgets/app_page.dart';

/// Kelola akses staf: menetapkan peran anggota toko.
///
/// Tombol di layar ini hanya tampil bila pengguna memegang `staff.manage`.
/// Server tetap menolak perubahan dari peran lain (termasuk manajer).
/// Peran yang boleh ditawarkan aktor. Manajer tidak dapat menetapkan Manajer.
List<String> _assignableRoles(String actorRole) {
  if (actorRole == StoreRole.owner) return StoreRole.assignable;
  if (actorRole == StoreRole.manager) {
    return StoreRole.assignable
        .where((role) => role != StoreRole.manager)
        .toList();
  }
  return const [];
}

/// D-08: target baris yang boleh diubah aktor.
bool _canEditMember({
  required String actorRole,
  required String actorUserId,
  required StoreMember member,
}) {
  if (member.role == StoreRole.owner) return false;
  if (member.userId == actorUserId) return false;
  if (!member.isActive) return false;
  if (actorRole == StoreRole.owner) return true;
  if (actorRole == StoreRole.manager) {
    return member.role == StoreRole.cashier ||
        member.role == StoreRole.warehouse ||
        member.role == StoreRole.staff;
  }
  return false;
}

String? _lockedReason({
  required bool canManage,
  required String actorRole,
  required String actorUserId,
  required StoreMember member,
}) {
  if (!canManage) return 'Anda tidak memiliki izin mengelola akses.';
  if (member.userId == actorUserId) {
    return 'Anda tidak dapat mengubah akses sendiri.';
  }
  if (member.role == StoreRole.owner) {
    return 'Akun Pemilik tidak dapat diubah dari layar ini.';
  }
  if (!member.isActive) return 'Akses anggota ini sudah nonaktif.';
  if (actorRole == StoreRole.manager && member.role == StoreRole.manager) {
    return 'Hanya Pemilik yang dapat mengubah Manajer.';
  }
  return null;
}

class ManageAccessScreen extends ConsumerWidget {
  const ManageAccessScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final membersAsync = ref.watch(storeMembersProvider);
    final canManage = canWidget(ref, Perm.staffManage);
    final myRole = ref.watch(currentRoleProvider);
    final myUserId = ref.watch(currentUserIdProvider) ?? '';

    void addMember() => showDialog<void>(
      context: context,
      builder: (context) => _MemberDialog(actorRole: myRole),
    );
    final refresh = IconButton(
      tooltip: 'Muat ulang',
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
      icon: const Icon(Icons.refresh),
      onPressed: () => ref.read(storeMembersProvider.notifier).refresh(),
    );

    final page = Scaffold(
      appBar: AppBar(
        leading: appBarNavigationLead(context),
        automaticallyImplyLeading: false,
        title: const Text('Akun Email'),
        actions: [refresh],
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: addMember,
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Tambah Anggota'),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: context.isTablet
                  ? AppTheme.kMaxPageWidth
                  : double.infinity,
            ),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  margin: embedded
                      ? const EdgeInsets.only(bottom: 8)
                      : const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.accentSurface,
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
                              : 'Anda tidak memiliki izin mengelola akses staf.',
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
                        child: Text(userMessage(error)),
                      ),
                    ),
                    data: (members) {
                      if (members.isEmpty) {
                        return const Center(
                          child: Text('Belum ada anggota terdaftar'),
                        );
                      }
                      return ListView.separated(
                        padding: embedded
                            ? const EdgeInsets.only(top: 8, bottom: 24)
                            : const EdgeInsets.fromLTRB(16, 12, 16, 96),
                        itemCount: members.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) => _MemberTile(
                          member: members[index],
                          canManage: canManage,
                          actorRole: myRole,
                          actorUserId: myUserId,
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
    if (!embedded) return page;
    return AppPage(
      title: 'Akun Email',
      embedded: true,
      scrollable: false,
      actions: [
        refresh,
        if (canManage)
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: addMember,
            icon: const Icon(Icons.person_add_alt),
            label: const Text('Tambah Anggota'),
          ),
      ],
      child: page.body!,
    );
  }
}

class _MemberTile extends ConsumerWidget {
  const _MemberTile({
    required this.member,
    required this.canManage,
    required this.actorRole,
    required this.actorUserId,
  });

  final StoreMember member;
  final bool canManage;
  final String actorRole;
  final String actorUserId;

  void _openMenu(BuildContext tileContext) {
    void visit(Element element) {
      if (element is StatefulElement &&
          element.state is PopupMenuButtonState<String>) {
        (element.state as PopupMenuButtonState<String>).showButtonMenu();
        return;
      }
      element.visitChildren(visit);
    }

    tileContext.visitChildElements(visit);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOwner = member.role == StoreRole.owner;
    final isLegacyStaff = member.role == StoreRole.staff;
    final editable = _canEditMember(
      actorRole: actorRole,
      actorUserId: actorUserId,
      member: member,
    );
    final lockedReason = _lockedReason(
      canManage: canManage,
      actorRole: actorRole,
      actorUserId: actorUserId,
      member: member,
    );
    final assignableRoles = _assignableRoles(actorRole);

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
                        : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  member.email ?? '',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (isLegacyStaff) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        StoreRole.labelOf(member.role),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.onWarningSurface,
                        ),
                      ),
                      if (editable)
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: () => _openMenu(context),
                          child: const Text('Ganti peran'),
                        ),
                    ],
                  ),
                ],
                if (lockedReason != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    lockedReason,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (editable)
            PopupMenuButton<String>(
              key: ValueKey('member-menu-${member.userId}'),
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
                for (final role in assignableRoles)
                  PopupMenuItem(
                    value: role,
                    child: Text(StoreRole.labelOf(role)),
                  ),
                if (assignableRoles.isNotEmpty) const PopupMenuDivider(),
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
                    ? AppColors.accentSurface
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
  const _MemberDialog({required this.actorRole});

  final String actorRole;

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
                for (final role in _assignableRoles(widget.actorRole))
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
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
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
