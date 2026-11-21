// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import '../services/platform_utils.dart';
import '../theme/app_theme.dart';

class AssigneeSelector extends StatelessWidget {
  final List<dynamic> users;
  final List<String> selectedUserIds;
  final ValueChanged<List<String>> onChanged;
  final String label;

  const AssigneeSelector({
    super.key,
    required this.users,
    required this.selectedUserIds,
    required this.onChanged,
    this.label = 'Assign To User(s)',
  });

  static const List<Color> _avatarColors = [
    Color(0xFF2563EB), // Blue
    Color(0xFF7C3AED), // Purple
    Color(0xFF059669), // Green
    Color(0xFFD97706), // Amber
    Color(0xFFDC2626), // Red
    Color(0xFF0891B2), // Cyan
    Color(0xFFDB2777), // Pink
    Color(0xFF4F46E5), // Indigo
  ];

  static Color getUserColor(String idOrName) {
    if (idOrName.isEmpty) return _avatarColors[0];
    final hash = idOrName.codeUnits.fold(0, (prev, elem) => prev + elem);
    return _avatarColors[hash % _avatarColors.length];
  }

  static String getUserId(dynamic u) {
    if (u is Map) {
      return (u['id'] ?? u['_id'] ?? '').toString();
    }
    return '';
  }

  static String getUserName(dynamic u) {
    if (u is Map) {
      final name = (u['name'] ?? '').toString().trim();
      if (name.isNotEmpty) return name;
      final email = (u['email'] ?? '').toString().trim();
      if (email.isNotEmpty) return email;
    }
    return 'User';
  }

  static String getUserRole(dynamic u) {
    if (u is Map) {
      return (u['role'] ?? '').toString().trim();
    }
    return '';
  }

  static Future<List<String>?> showPicker(
    BuildContext context, {
    required List<dynamic> users,
    required List<String> initialSelectedIds,
    String title = 'Assign Team Members',
  }) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isWindows = isWindowsDesktop;

    final tempSelected = List<String>.from(initialSelectedIds);
    final searchController = TextEditingController();

    return showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isWindows ? Colors.transparent : (isDark ? const Color(0xFF0D1829) : Colors.white),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        String searchQuery = '';

        Widget sheetBody = StatefulBuilder(
          builder: (ctx, setModalState) {
            final query = searchQuery.toLowerCase().trim();
            final filtered = users.where((u) {
              if (query.isEmpty) return true;
              final name = getUserName(u).toLowerCase();
              final role = getUserRole(u).toLowerCase();
              final email = (u is Map ? (u['email'] ?? '') : '').toString().toLowerCase();
              return name.contains(query) || role.contains(query) || email.contains(query);
            }).toList();

            final allFilteredSelected = filtered.isNotEmpty &&
                filtered.every((u) => tempSelected.contains(getUserId(u)));

            return SafeArea(
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.78,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Sheet Drag Handle
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: 10, bottom: 6),
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white24 : Colors.black12,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),

                    // Sheet Header
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppTheme.accent.withOpacity(0.15),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.group_add_rounded,
                              size: 20,
                              color: AppTheme.accent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'Select one or multiple members',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? Colors.white60 : Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 20),
                            onPressed: () => Navigator.pop(sheetContext, null),
                          ),
                        ],
                      ),
                    ),

                    // Search Field
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                      child: TextField(
                        controller: searchController,
                        autofocus: false,
                        style: const TextStyle(fontSize: 14),
                        onChanged: (val) {
                          setModalState(() {
                            searchQuery = val;
                          });
                        },
                        decoration: InputDecoration(
                          hintText: 'Search by name or role...',
                          prefixIcon: const Icon(Icons.search, size: 20),
                          suffixIcon: searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () {
                                    searchController.clear();
                                    setModalState(() {
                                      searchQuery = '';
                                    });
                                  },
                                )
                              : null,
                          isDense: true,
                          filled: true,
                          fillColor: isDark
                              ? Colors.white.withOpacity(0.06)
                              : Colors.black.withOpacity(0.04),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(
                              color: isDark ? Colors.white12 : Colors.black12,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(
                              color: isDark ? Colors.white12 : Colors.black12,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(
                              color: AppTheme.primary,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Filter Summary & Quick Toggle Buttons
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                      child: Row(
                        children: [
                          Text(
                            '${filtered.length} team members',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                          const Spacer(),
                          if (filtered.isNotEmpty) ...[
                            TextButton(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              ),
                              onPressed: () {
                                setModalState(() {
                                  if (allFilteredSelected) {
                                    for (var u in filtered) {
                                      tempSelected.remove(getUserId(u));
                                    }
                                  } else {
                                    for (var u in filtered) {
                                      final id = getUserId(u);
                                      if (id.isNotEmpty && !tempSelected.contains(id)) {
                                        tempSelected.add(id);
                                      }
                                    }
                                  }
                                });
                              },
                              child: Text(
                                allFilteredSelected ? 'Deselect All' : 'Select All',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            if (tempSelected.isNotEmpty)
                              TextButton(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                ),
                                onPressed: () {
                                  setModalState(() {
                                    tempSelected.clear();
                                  });
                                },
                                child: const Text(
                                  'Clear',
                                  style: TextStyle(fontSize: 12, color: Colors.redAccent),
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),

                    const Divider(height: 1),

                    // Scrollable User List
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24.0),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.person_search_rounded,
                                      size: 48,
                                      color: isDark ? Colors.white24 : Colors.black26,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'No team members found',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: isDark ? Colors.white70 : Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Try a different name or role search',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isDark ? Colors.white38 : Colors.black45,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) => Divider(
                                height: 1,
                                indent: 56,
                                color: isDark ? Colors.white10 : Colors.black12,
                              ),
                              itemBuilder: (ctx, i) {
                                final u = filtered[i];
                                final uId = getUserId(u);
                                final uName = getUserName(u);
                                final uRole = getUserRole(u);
                                final isSelected = tempSelected.contains(uId);
                                final avatarColor = getUserColor(uName);

                                return InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () {
                                    setModalState(() {
                                      if (isSelected) {
                                        tempSelected.remove(uId);
                                      } else {
                                        if (uId.isNotEmpty) {
                                          tempSelected.add(uId);
                                        }
                                      }
                                    });
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 18,
                                          backgroundColor: avatarColor,
                                          child: Text(
                                            uName.isNotEmpty ? uName[0].toUpperCase() : 'U',
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                uName,
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                                  color: isDark ? Colors.white : Colors.black87,
                                                ),
                                              ),
                                              if (uRole.isNotEmpty) ...[
                                                const SizedBox(height: 3),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: isDark
                                                        ? Colors.white.withOpacity(0.08)
                                                        : Colors.black.withOpacity(0.05),
                                                    borderRadius: BorderRadius.circular(4),
                                                  ),
                                                  child: Text(
                                                    uRole,
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w500,
                                                      color: isDark ? Colors.white70 : Colors.black54,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        Container(
                                          width: 24,
                                          height: 24,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: isSelected ? AppTheme.primary : Colors.transparent,
                                            border: Border.all(
                                              color: isSelected
                                                  ? AppTheme.primary
                                                  : (isDark ? Colors.white38 : Colors.black38),
                                              width: 1.5,
                                            ),
                                          ),
                                          child: isSelected
                                              ? const Icon(
                                                  Icons.check,
                                                  size: 15,
                                                  color: Colors.white,
                                                )
                                              : null,
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),

                    // Bottom Action Bar
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F1B2E) : const Color(0xFFF8FAFC),
                        border: Border(
                          top: BorderSide(
                            color: isDark ? Colors.white12 : Colors.black12,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${tempSelected.length} selected',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: tempSelected.isNotEmpty
                                      ? AppTheme.primary
                                      : (isDark ? Colors.white54 : Colors.black54),
                                ),
                              ),
                              if (tempSelected.isNotEmpty)
                                Text(
                                  'Assigned to this task',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark ? Colors.white38 : Colors.black38,
                                  ),
                                ),
                            ],
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => Navigator.pop(sheetContext, null),
                            child: const Text('Cancel'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            ),
                            icon: const Icon(Icons.check_rounded, size: 16),
                            label: Text(
                              tempSelected.isEmpty ? 'Done' : 'Assign (${tempSelected.length})',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            onPressed: () {
                              Navigator.pop(sheetContext, tempSelected);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );

        if (isWindows) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
              child: Material(
                borderRadius: BorderRadius.circular(16),
                color: isDark ? const Color(0xFF0D1829) : Colors.white,
                child: sheetBody,
              ),
            ),
          );
        }

        return sheetBody;
      },
    );
  }

  void _openPicker(BuildContext context) async {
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
    if (users.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Find the users that are currently selected
    final selectedUsers = users.where((u) {
      final uId = getUserId(u);
      return selectedUserIds.contains(uId);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header Row
        Row(
          children: [
            Icon(Icons.person_add_alt_1_rounded, size: 16, color: AppTheme.accent),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            if (selectedUserIds.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${selectedUserIds.length} assigned',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ],
            const Spacer(),
            if (selectedUserIds.isNotEmpty)
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                ),
                icon: const Icon(Icons.edit_outlined, size: 13),
                label: const Text('Change', style: TextStyle(fontSize: 12)),
                onPressed: () => _openPicker(context),
              ),
          ],
        ),
        const SizedBox(height: 6),

        if (selectedUserIds.isEmpty)
          // Clean empty state trigger bar
          InkWell(
            onTap: () => _openPicker(context),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.03),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? Colors.white12 : Colors.black12,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppTheme.accent.withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.group_add_outlined,
                      size: 18,
                      color: AppTheme.accent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Assign team members (Optional)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                        Text(
                          'Tap to select one or multiple assignees',
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white38 : Colors.black45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                ],
              ),
            ),
          )
        else
          // Compact list of ONLY the selected assignees
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ...selectedUsers.map((u) {
                final uId = getUserId(u);
                final uName = getUserName(u);
                final uRole = getUserRole(u);
                return InputChip(
                  avatar: CircleAvatar(
                    radius: 10,
                    backgroundColor: getUserColor(uName),
                    child: Text(
                      uName.isNotEmpty ? uName[0].toUpperCase() : 'U',
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  label: Text(
                    uRole.isNotEmpty ? '$uName ($uRole)' : uName,
                    style: const TextStyle(fontSize: 11),
                  ),
                  deleteIcon: const Icon(Icons.close, size: 14),
                  onDeleted: () {
                    final updated = List<String>.from(selectedUserIds)..remove(uId);
                    onChanged(updated);
                  },
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                );
              }),
              ActionChip(
                avatar: const Icon(Icons.add, size: 14),
                label: const Text('Add more', style: TextStyle(fontSize: 11)),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                onPressed: () => _openPicker(context),
              ),
            ],
          ),
      ],
    );
  }
}
