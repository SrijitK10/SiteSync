import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import 'app_text_field.dart';

/// Multi-assignee selector strip with localized role labels and an adaptive
/// searchable team picker sheet.
class AssigneeSelector extends StatelessWidget {
  final List<dynamic> users;
  final List<String> selectedUserIds;
  final ValueChanged<List<String>> onChanged;
  final String? label;

  const AssigneeSelector({
    super.key,
    required this.users,
    required this.selectedUserIds,
    required this.onChanged,
    this.label,
  });

  static const List<Color> _avatarColors = [
    Color(0xFF1E56A0),
    Color(0xFF0E7490),
    Color(0xFF15803D),
    Color(0xFFB45309),
    Color(0xFF6D28D9),
    Color(0xFFB91C1C),
  ];

  static Color getUserColor(String idOrName) {
    if (idOrName.isEmpty) return _avatarColors[0];
    final hash = idOrName.codeUnits.fold(0, (prev, elem) => prev + elem);
    return _avatarColors[hash % _avatarColors.length];
  }

  static String getUserId(dynamic u) {
    if (u is Map) return (u['id'] ?? u['_id'] ?? '').toString();
    return '';
  }

  static String getUserName(dynamic u, [AppLocalizations? l]) {
    if (u is Map) {
      final name = (u['name'] ?? '').toString().trim();
      if (name.isNotEmpty) return name;
      final email = (u['email'] ?? '').toString().trim();
      if (email.isNotEmpty) return email;
    }
    return l?.unknownUser ?? 'Team member';
  }

  static String getUserRole(dynamic u) {
    if (u is Map) return (u['role'] ?? '').toString().trim();
    return '';
  }

  static String formatRole(BuildContext context, String rawRole) {
    final l = AppLocalizations.of(context)!;
    switch (rawRole) {
      case 'super_admin':
        return l.roleSuperAdmin;
      case 'admin':
        return l.roleAdmin;
      case 'site_manager':
        return l.roleSiteManager;
      case 'viewer':
        return l.roleViewer;
      default:
        return rawRole;
    }
  }

  /// Opens a searchable picker and returns the selected user IDs, or `null` if dismissed.
  static Future<List<String>?> showPicker(
    BuildContext context, {
    required List<dynamic> users,
    required List<String> initialSelectedIds,
    String? title,
  }) async {
    final l = AppLocalizations.of(context)!;
    final tempSelected = List<String>.from(initialSelectedIds);
    final searchController = TextEditingController();

    final result = await AppTheme.showAdaptiveSheet<List<String>>(
      context: context,
      maxWidth: 520,
      builder: (sheetContext) {
        String searchQuery = '';
        return ModalDisposeScope(
          disposables: [searchController],
          child: StatefulBuilder(
            builder: (ctx, setModalState) {
              final cs = Theme.of(ctx).colorScheme;
              final query = searchQuery.toLowerCase().trim();
              final filtered = users.where((u) {
                if (query.isEmpty) return true;
                final name = getUserName(u, l).toLowerCase();
                final rawRole = getUserRole(u);
                final roleDisplay = formatRole(ctx, rawRole).toLowerCase();
                final email = (u is Map ? (u['email'] ?? '') : '')
                    .toString()
                    .toLowerCase();
                return name.contains(query) ||
                    rawRole.toLowerCase().contains(query) ||
                    roleDisplay.contains(query) ||
                    email.contains(query);
              }).toList();

              final allSelected =
                  filtered.isNotEmpty &&
                  filtered.every((u) => tempSelected.contains(getUserId(u)));

              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(ctx).height * 0.78,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title ?? l.assignTeamTitle,
                                  style: Theme.of(ctx).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  l.selectMembersSubtitle,
                                  style: Theme.of(ctx).textTheme.bodySmall
                                      ?.copyWith(color: cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(sheetContext, null),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        label: l.searchMembersHint,
                        hint: l.searchMembersHint,
                        controller: searchController,
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded),
                                onPressed: () {
                                  searchController.clear();
                                  setModalState(() => searchQuery = '');
                                },
                              )
                            : null,
                        onChanged: (val) =>
                            setModalState(() => searchQuery = val),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text(
                            l.teamMembersCount(filtered.length),
                            style: AppTheme.tabular(
                              Theme.of(ctx).textTheme.bodySmall!.copyWith(
                                color: cs.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (filtered.isNotEmpty)
                            TextButton(
                              onPressed: () {
                                setModalState(() {
                                  if (allSelected) {
                                    for (final u in filtered) {
                                      tempSelected.remove(getUserId(u));
                                    }
                                  } else {
                                    for (final u in filtered) {
                                      final id = getUserId(u);
                                      if (id.isNotEmpty &&
                                          !tempSelected.contains(id)) {
                                        tempSelected.add(id);
                                      }
                                    }
                                  }
                                });
                              },
                              child: Text(
                                allSelected ? l.deselectAllBtn : l.selectAllBtn,
                              ),
                            ),
                        ],
                      ),
                      const Divider(height: 1),
                      Flexible(
                        child: filtered.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.all(24),
                                child: Center(
                                  child: Text(
                                    l.noMembersMatch,
                                    style: TextStyle(
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              )
                            : ListView.separated(
                                shrinkWrap: true,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                itemCount: filtered.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 4),
                                itemBuilder: (_, index) {
                                  final u = filtered[index];
                                  final id = getUserId(u);
                                  final name = getUserName(u, l);
                                  final role = formatRole(ctx, getUserRole(u));
                                  final selected = tempSelected.contains(id);

                                  return CheckboxListTile(
                                    value: selected,
                                    controlAffinity:
                                        ListTileControlAffinity.trailing,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    secondary: CircleAvatar(
                                      radius: 18,
                                      backgroundColor: getUserColor(name),
                                      child: Text(
                                        name.isNotEmpty
                                            ? name[0].toUpperCase()
                                            : 'U',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    title: Text(
                                      name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                      ),
                                    ),
                                    subtitle: role.isNotEmpty
                                        ? Text(role)
                                        : null,
                                    onChanged: (checked) {
                                      if (id.isEmpty) return;
                                      setModalState(() {
                                        if (checked == true) {
                                          if (!tempSelected.contains(id)) {
                                            tempSelected.add(id);
                                          }
                                        } else {
                                          tempSelected.remove(id);
                                        }
                                      });
                                    },
                                  );
                                },
                              ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 48),
                            ),
                            onPressed: () => Navigator.pop(sheetContext, null),
                            child: Text(l.cancel),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 48),
                            ),
                            onPressed: () =>
                                Navigator.pop(sheetContext, tempSelected),
                            child: Text(l.confirmBtn),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );

    return result;
  }

  Future<void> _openPicker(BuildContext context) async {
    final result = await showPicker(
      context,
      users: users,
      initialSelectedIds: selectedUserIds,
    );
    if (result != null) {
      onChanged(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final selectedUsers = users
        .where((u) => selectedUserIds.contains(getUserId(u)))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label ?? l.assignOptionalLabel,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        if (selectedUsers.isEmpty)
          InkWell(
            onTap: () => _openPicker(context),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: AppTheme.cardDecoration(context),
              child: Row(
                children: [
                  Icon(Icons.group_add_outlined, size: 20, color: cs.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.assignOptionalLabel,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          l.tapToSelectMembers,
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ...selectedUsers.map((u) {
                final uId = getUserId(u);
                final uName = getUserName(u, l);
                final role = formatRole(context, getUserRole(u));
                return InputChip(
                  avatar: CircleAvatar(
                    radius: 11,
                    backgroundColor: getUserColor(uName),
                    child: Text(
                      uName.isNotEmpty ? uName[0].toUpperCase() : 'U',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  label: Text(
                    role.isNotEmpty ? '$uName ($role)' : uName,
                    style: const TextStyle(fontSize: 13),
                  ),
                  onDeleted: () {
                    final updated = List<String>.from(selectedUserIds)
                      ..remove(uId);
                    onChanged(updated);
                  },
                );
              }),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 18),
                label: Text(l.addMoreBtn),
                onPressed: () => _openPicker(context),
              ),
            ],
          ),
      ],
    );
  }
}
