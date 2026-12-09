import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import 'assignee_selector.dart';

class DesktopNavItemData {
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool isSelected;
  final int unreadCount;
  final String? shortcutHint;
  final VoidCallback onTap;

  const DesktopNavItemData({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.isSelected,
    required this.onTap,
    this.unreadCount = 0,
    this.shortcutHint,
  });
}

/// Persistent desktop navigation sidebar shared by the top-level shell and the
/// project workspace so Windows and macOS users always know where they are.
class DesktopSidebar extends StatelessWidget {
  final Widget header;
  final List<DesktopNavItemData> primaryItems;
  final List<DesktopNavItemData> secondaryItems;
  final bool expanded;
  final VoidCallback? onToggleExpand;
  final Color? accentColor;
  final String? userName;
  final String? userRoleRaw;
  final ThemeMode? themeMode;
  final VoidCallback? onCycleTheme;
  final VoidCallback? onLogout;

  const DesktopSidebar({
    super.key,
    required this.header,
    required this.primaryItems,
    this.secondaryItems = const [],
    required this.expanded,
    this.onToggleExpand,
    this.accentColor,
    this.userName,
    this.userRoleRaw,
    this.themeMode,
    this.onCycleTheme,
    this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l = AppLocalizations.of(context)!;
    final outline = AppTheme.outlineColor(context);
    final effectiveAccent = accentColor ?? cs.primary;
    final width = expanded ? 232.0 : 74.0;

    return AnimatedContainer(
      duration: AppMotion.resolve(context, AppMotion.standard),
      curve: AppMotion.decelerate,
      width: width,
      decoration: BoxDecoration(
        color: AppTheme.sidebarSurfaceColor(context),
        border: Border(right: BorderSide(color: outline, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              expanded ? 14 : 12,
              14,
              expanded ? 10 : 12,
              12,
            ),
            child: Row(
              children: [
                Expanded(child: header),
                if (onToggleExpand != null && expanded)
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded, size: 20),
                    tooltip: l.closeBtn,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: onToggleExpand,
                  ),
              ],
            ),
          ),
          if (onToggleExpand != null && !expanded)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Center(
                child: IconButton(
                  icon: const Icon(Icons.chevron_right_rounded, size: 20),
                  tooltip: l.moreActionsLabel,
                  constraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 36,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: onToggleExpand,
                ),
              ),
            ),
          Divider(height: 1, color: outline),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              children: [
                for (final item in primaryItems) ...[
                  _SidebarTile(
                    item: item,
                    expanded: expanded,
                    accentColor: effectiveAccent,
                  ),
                  const SizedBox(height: 4),
                ],
                if (secondaryItems.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 6,
                    ),
                    child: Divider(height: 1, color: outline),
                  ),
                  for (final item in secondaryItems) ...[
                    _SidebarTile(
                      item: item,
                      expanded: expanded,
                      accentColor: effectiveAccent,
                    ),
                    const SizedBox(height: 4),
                  ],
                ],
              ],
            ),
          ),
          if (userName != null && userName!.trim().isNotEmpty) ...[
            Divider(height: 1, color: outline),
            _SidebarUserDock(
              expanded: expanded,
              userName: userName!,
              userRoleRaw: userRoleRaw ?? '',
              themeMode: themeMode,
              onCycleTheme: onCycleTheme,
              onLogout: onLogout,
            ),
          ],
        ],
      ),
    );
  }
}

class _SidebarTile extends StatefulWidget {
  final DesktopNavItemData item;
  final bool expanded;
  final Color accentColor;

  const _SidebarTile({
    required this.item,
    required this.expanded,
    required this.accentColor,
  });

  @override
  State<_SidebarTile> createState() => _SidebarTileState();
}

class _SidebarTileState extends State<_SidebarTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final selected = widget.item.isSelected;

    final bgColor = selected
        ? widget.accentColor.withValues(alpha: isDark ? 0.18 : 0.10)
        : _hovered
            ? cs.onSurface.withValues(alpha: isDark ? 0.06 : 0.04)
            : Colors.transparent;

    final fgColor = selected
        ? (isDark ? cs.primary : widget.accentColor)
        : _hovered
            ? cs.onSurface
            : cs.onSurface.withValues(alpha: 0.72);

    Widget iconWidget = Icon(
      selected ? widget.item.selectedIcon : widget.item.icon,
      size: 20,
      color: fgColor,
    );

    if (widget.item.unreadCount > 0) {
      final badgeLabel = widget.item.unreadCount > 99
          ? '99+'
          : widget.item.unreadCount.toString();
      iconWidget = Badge(
        label: Text(badgeLabel),
        backgroundColor: AppTheme.statusDanger(context),
        child: iconWidget,
      );
    }

    final tooltipText = widget.item.shortcutHint != null
        ? '${widget.item.label} (${widget.item.shortcutHint})'
        : widget.item.label;

    final tile = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: AppMotion.resolve(context, AppMotion.fast),
        curve: AppMotion.decelerate,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.item.onTap,
            borderRadius: BorderRadius.circular(10),
            hoverColor: Colors.transparent,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.expanded ? 10 : 0,
                  vertical: 9,
                ),
                child: widget.expanded
                    ? Row(
                        children: [
                          AnimatedContainer(
                            duration: AppMotion.resolve(
                              context,
                              AppMotion.fast,
                            ),
                            width: 3,
                            height: selected ? 18 : 0,
                            margin: const EdgeInsets.only(right: 9),
                            decoration: BoxDecoration(
                              color: selected
                                  ? (isDark ? cs.primary : widget.accentColor)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          iconWidget,
                          const SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              widget.item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: fgColor,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Center(child: iconWidget),
              ),
            ),
          ),
        ),
      ),
    );

    if (!widget.expanded || widget.item.shortcutHint != null) {
      return Tooltip(message: tooltipText, waitDuration: const Duration(milliseconds: 350), child: tile);
    }
    return tile;
  }
}

class _SidebarUserDock extends StatelessWidget {
  final bool expanded;
  final String userName;
  final String userRoleRaw;
  final ThemeMode? themeMode;
  final VoidCallback? onCycleTheme;
  final VoidCallback? onLogout;

  const _SidebarUserDock({
    required this.expanded,
    required this.userName,
    required this.userRoleRaw,
    this.themeMode,
    this.onCycleTheme,
    this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l = AppLocalizations.of(context)!;
    final initial = userName.trim().isNotEmpty
        ? userName.trim()[0].toUpperCase()
        : 'U';
    final roleLabel = AssigneeSelector.formatRole(context, userRoleRaw);

    final themeIcon = switch (themeMode) {
      ThemeMode.light => Icons.light_mode_outlined,
      ThemeMode.dark => Icons.dark_mode_outlined,
      _ => Icons.brightness_auto_outlined,
    };

    if (!expanded) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: '$userName · $roleLabel',
              child: CircleAvatar(
                radius: 17,
                backgroundColor: AssigneeSelector.getUserColor(userName),
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if (onCycleTheme != null) ...[
              const SizedBox(height: 6),
              IconButton(
                icon: Icon(themeIcon, size: 18),
                tooltip: l.appearance,
                onPressed: onCycleTheme,
              ),
            ],
            if (onLogout != null)
              IconButton(
                icon: const Icon(Icons.logout_rounded, size: 18),
                tooltip: l.logOut,
                onPressed: onLogout,
              ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 12),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: AssigneeSelector.getUserColor(userName),
            child: Text(
              initial,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge,
                ),
                Text(
                  roleLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (onCycleTheme != null)
            IconButton(
              icon: Icon(themeIcon, size: 18),
              tooltip: l.appearance,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              padding: EdgeInsets.zero,
              onPressed: onCycleTheme,
            ),
          if (onLogout != null)
            IconButton(
              icon: const Icon(Icons.logout_rounded, size: 18),
              tooltip: l.logOut,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              padding: EdgeInsets.zero,
              onPressed: onLogout,
            ),
        ],
      ),
    );
  }
}
