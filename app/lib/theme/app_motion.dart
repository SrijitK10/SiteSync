import 'package:flutter/material.dart';

/// Shared motion tokens and reduced-motion-aware transition widgets for SiteSync.
class AppMotion {
  AppMotion._();

  static const Duration fast = Duration(milliseconds: 140);
  static const Duration standard = Duration(milliseconds: 220);
  static const Duration dialogEnter = Duration(milliseconds: 220);
  static const Duration dialogExit = Duration(milliseconds: 160);
  static const Duration expand = Duration(milliseconds: 220);

  /// Natural deceleration curve (cubic-bezier(0.16, 1, 0.3, 1)).
  static const Curve decelerate = Cubic(0.16, 1.0, 0.3, 1.0);
  static const Curve exitCurve = Cubic(0.4, 0.0, 1.0, 1.0);

  static bool reduceMotion(BuildContext context) {
    final mq = MediaQuery.maybeOf(context);
    return (mq?.disableAnimations ?? false) ||
        (mq?.accessibleNavigation ?? false);
  }

  static Duration resolve(BuildContext context, Duration normal) {
    return reduceMotion(context) ? Duration.zero : normal;
  }
}

/// Crisp crossfade + subtle vertical micro-slide between tabs or view modes.
class SmoothTabSwitcher extends StatelessWidget {
  final Widget child;
  final Duration duration;

  const SmoothTabSwitcher({
    super.key,
    required this.child,
    this.duration = AppMotion.standard,
  });

  @override
  Widget build(BuildContext context) {
    final reduce = AppMotion.reduceMotion(context);
    final resolved = reduce ? const Duration(milliseconds: 60) : duration;

    return AnimatedSwitcher(
      duration: resolved,
      reverseDuration: AppMotion.resolve(
        context,
        const Duration(milliseconds: 150),
      ),
      switchInCurve: AppMotion.decelerate,
      switchOutCurve: AppMotion.exitCurve,
      layoutBuilder: (currentChild, previousChildren) {
        return Stack(
          fit: StackFit.passthrough,
          alignment: Alignment.topCenter,
          children: [
            ...previousChildren,
            ?currentChild,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        if (reduce) {
          return FadeTransition(opacity: animation, child: child);
        }
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.012),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: slide, child: child),
        );
      },
      child: child,
    );
  }
}

/// Smooth height + fade reveal for collapsible panels and cards.
class SmoothExpandable extends StatelessWidget {
  final bool expanded;
  final Widget child;

  const SmoothExpandable({
    super.key,
    required this.expanded,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.resolve(context, AppMotion.expand);
    return AnimatedSize(
      duration: duration,
      curve: AppMotion.decelerate,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.hardEdge,
      child: expanded
          ? AnimatedOpacity(
              opacity: 1,
              duration: duration,
              curve: AppMotion.decelerate,
              child: child,
            )
          : const SizedBox.shrink(),
    );
  }
}

/// Subtle capped-stagger entrance for initial item sets without blocking scroll.
class StaggeredEntrance extends StatefulWidget {
  final int index;
  final Widget child;

  const StaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
  });

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.standard,
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.decelerate,
    );
    _opacity = curved;
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.025),
      end: Offset.zero,
    ).animate(curved);

    final delayMs = (widget.index.clamp(0, 6)) * 26;
    if (delayMs == 0) {
      _controller.forward();
    } else {
      Future<void>.delayed(Duration(milliseconds: delayMs), () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduceMotion(context)) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

/// Desktop page transitions that feel native on Windows and macOS (subtle
/// fade + micro-translate instead of mobile full-width slide).
class DesktopPageTransitionsBuilder extends PageTransitionsBuilder {
  const DesktopPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (AppMotion.reduceMotion(context)) {
      return FadeTransition(opacity: animation, child: child);
    }
    final curved = CurvedAnimation(
      parent: animation,
      curve: AppMotion.decelerate,
      reverseCurve: AppMotion.exitCurve,
    );
    final slide = Tween<Offset>(
      begin: const Offset(0, 0.014),
      end: Offset.zero,
    ).animate(curved);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(position: slide, child: child),
    );
  }
}
