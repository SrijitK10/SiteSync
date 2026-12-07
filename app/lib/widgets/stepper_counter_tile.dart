import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Accessible numeric stepper field with `-` / `+` buttons, optional quick
/// increment chips, tabular digits, and `min`/`max` clamping.
class StepperCounterTile extends StatefulWidget {
  final double value;
  final String unit;
  final double min;
  final double? max;
  final double step;
  final ValueChanged<double> onChanged;
  final String? label;
  final List<int> quickIncrements;

  const StepperCounterTile({
    super.key,
    required this.value,
    required this.unit,
    this.min = 0,
    this.max,
    this.step = 1,
    required this.onChanged,
    this.label,
    this.quickIncrements = const [5, 10, 25, 50],
  });

  @override
  State<StepperCounterTile> createState() => _StepperCounterTileState();
}

class _StepperCounterTileState extends State<StepperCounterTile> {
  late TextEditingController _controller;

  String _formatVal(double v) {
    return v == v.truncateToDouble() ? v.toInt().toString() : v.toString();
  }

  double _clampVal(double raw) {
    var v = raw;
    if (v < widget.min) v = widget.min;
    if (widget.max != null && v > widget.max!) v = widget.max!;
    return v;
  }

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _formatVal(widget.value));
  }

  @override
  void didUpdateWidget(StepperCounterTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      final parsed = double.tryParse(_controller.text) ?? 0;
      if ((parsed - widget.value).abs() > 0.001) {
        _controller.text = _formatVal(widget.value);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _update(double nextVal) {
    final clamped = _clampVal(nextVal);
    _controller.text = _formatVal(clamped);
    widget.onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final canDecrement = widget.value > widget.min;
    final canIncrement = widget.max == null || widget.value < widget.max!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label != null) ...[
          Text(
            widget.label!,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
        ],
        Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: AppTheme.cardDecoration(context),
          child: Row(
            children: [
              IconButton.filledTonal(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed:
                    canDecrement ? () => _update(widget.value - widget.step) : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IntrinsicWidth(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 52),
                        child: TextField(
                          controller: _controller,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          textAlign: TextAlign.center,
                          style: AppTheme.tabular(
                            Theme.of(context).textTheme.titleLarge!.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(horizontal: 4),
                          ),
                          onChanged: (text) {
                            final parsed = double.tryParse(text.trim());
                            if (parsed != null) {
                              final clamped = _clampVal(parsed);
                              widget.onChanged(clamped);
                            }
                          },
                        ),
                      ),
                    ),
                    if (widget.unit.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.secondarySurfaceColor(context),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          widget.unit,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton.filled(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed:
                    canIncrement ? () => _update(widget.value + widget.step) : null,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        ),
        if (widget.quickIncrements.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: widget.quickIncrements.map((inc) {
              return ActionChip(
                label: Text(
                  '+$inc',
                  style: AppTheme.tabular(
                    const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                onPressed: canIncrement ? () => _update(widget.value + inc) : null,
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}
