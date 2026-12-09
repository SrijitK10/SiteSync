import 'package:flutter/material.dart';
import '../theme/app_motion.dart';
import 'app_card.dart';

class DesktopAuthShell extends StatefulWidget {
  const DesktopAuthShell({
    super.key,
    required this.title,
    required this.subtitle,
    required this.form,
    this.logoAsset,
    this.footer,
    this.leadingAction,
  });

  final String title;
  final String subtitle;
  final Widget form;
  final String? logoAsset;
  final Widget? footer;
  final Widget? leadingAction;

  @override
  State<DesktopAuthShell> createState() => _DesktopAuthShellState();
}

class _DesktopAuthShellState extends State<DesktopAuthShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.decelerate,
    );
    _fade = curved;
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.02),
      end: Offset.zero,
    ).animate(curved);
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final reduce = AppMotion.reduceMotion(context);

    final card = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: AppCard(
        radius: 14,
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.leadingAction != null) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: widget.leadingAction!,
              ),
              const SizedBox(height: 8),
            ],
            if (widget.logoAsset != null) ...[
              Center(
                child: Container(
                  padding: isDark
                      ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
                      : EdgeInsets.zero,
                  decoration: isDark
                      ? BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(10),
                        )
                      : null,
                  child: Image.asset(
                    widget.logoAsset!,
                    height: 60,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
            Text(
              widget.title,
              style: theme.textTheme.displayLarge,
            ),
            if (widget.subtitle.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                widget.subtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.textTheme.bodySmall?.color,
                ),
              ),
            ],
            const SizedBox(height: 24),
            widget.form,
            if (widget.footer != null) ...[
              const SizedBox(height: 20),
              widget.footer!,
            ],
          ],
        ),
      ),
    );

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: reduce
                ? card
                : FadeTransition(
                    opacity: _fade,
                    child: SlideTransition(position: _slide, child: card),
                  ),
          ),
        ),
      ),
    );
  }
}
