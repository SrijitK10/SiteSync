import 'package:flutter/material.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';

enum AppCardAccentSide { top, left }

/// Unified flat-surface item card with smooth desktop hover feedback,
/// optional project accent band, selection state, and keyboard focus styling.
class AppCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final Color? accentBandColor;
  final AppCardAccentSide accentBandSide;
  final bool selected;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.onLongPress,
    this.color,
    this.borderColor,
    this.radius = 12,
    this.accentBandColor,
    this.accentBandSide = AppCardAccentSide.top,
    this.selected = false,
  });

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _hovered = false;
  bool _focused = false;

  bool get _isInteractive => widget.onTap != null || widget.onLongPress != null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final baseSurface = widget.color ?? cs.surface;
    final baseOutline = widget.borderColor ?? AppTheme.outlineColor(context);

    final effectiveSurface = widget.selected
        ? Color.alphaBlend(
            cs.primary.withValues(alpha: isDark ? 0.14 : 0.05),
            baseSurface,
          )
        : (_isInteractive && _hovered)
            ? Color.alphaBlend(
                cs.primary.withValues(alpha: isDark ? 0.08 : 0.025),
                baseSurface,
              )
            : baseSurface;

    final effectiveBorder = widget.selected || _focused
        ? cs.primary.withValues(alpha: 0.85)
        : (_isInteractive && _hovered)
            ? cs.primary.withValues(alpha: isDark ? 0.55 : 0.38)
            : baseOutline;

    final borderWidth = (widget.selected || _focused) ? 1.5 : 1.0;

    final List<BoxShadow>? shadows;
    if (_isInteractive && _hovered && !isDark) {
      shadows = [
        BoxShadow(
          color: cs.primary.withValues(alpha: 0.07),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ];
    } else if (_isInteractive && _hovered && isDark) {
      shadows = [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.28),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ];
    } else {
      shadows = null;
    }

    final paddedContent = Padding(padding: widget.padding, child: widget.child);

    Widget body;
    if (widget.accentBandColor != null &&
        widget.accentBandSide == AppCardAccentSide.top) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(height: 4, color: widget.accentBandColor),
          paddedContent,
        ],
      );
    } else if (widget.accentBandColor != null &&
        widget.accentBandSide == AppCardAccentSide.left) {
      body = IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: widget.accentBandColor),
            Expanded(child: paddedContent),
          ],
        ),
      );
    } else {
      body = paddedContent;
    }

    final borderRadius = BorderRadius.circular(widget.radius);

    return MouseRegion(
      cursor: _isInteractive ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: _isInteractive ? (_) => setState(() => _hovered = true) : null,
      onExit: _isInteractive ? (_) => setState(() => _hovered = false) : null,
      child: AnimatedContainer(
        duration: AppMotion.resolve(context, AppMotion.fast),
        curve: AppMotion.decelerate,
        decoration: BoxDecoration(
          color: effectiveSurface,
          borderRadius: borderRadius,
          border: Border.all(color: effectiveBorder, width: borderWidth),
          boxShadow: shadows,
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: _isInteractive
              ? InkWell(
                  onTap: widget.onTap,
                  onLongPress: widget.onLongPress,
                  onFocusChange: (f) => setState(() => _focused = f),
                  borderRadius: borderRadius,
                  hoverColor: Colors.transparent,
                  focusColor: cs.primary.withValues(alpha: 0.06),
                  splashColor: cs.primary.withValues(alpha: 0.08),
                  highlightColor: cs.primary.withValues(alpha: 0.04),
                  child: body,
                )
              : body,
        ),
      ),
    );
  }
}
