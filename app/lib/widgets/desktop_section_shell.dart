import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Clean section container with a lightweight 1-row header on wide screens.
class DesktopSectionShell extends StatelessWidget {
  const DesktopSectionShell({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
    this.eyebrow,
    this.actions,
    this.padding = const EdgeInsets.fromLTRB(24, 16, 24, 24),
  });

  final String? eyebrow;
  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget>? actions;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 640;
    if (!isWide) {
      return child;
    }

    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.displayLarge,
                  ),
                ),
                if (actions != null && actions!.isNotEmpty) ...[
                  const SizedBox(width: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: actions!,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class DesktopSurfaceCard extends StatelessWidget {
  const DesktopSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 12,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: AppTheme.cardDecoration(
        context,
        radius: radius > 16 ? 16 : radius,
      ),
      child: child,
    );
  }
}
