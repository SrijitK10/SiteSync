import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class StepperCounterTile extends StatefulWidget {
  final double value;
  final String unit;
  final double min;
  final double? max;
  final double step;
  final ValueChanged<double> onChanged;
  final String? label;

  const StepperCounterTile({
    super.key,
    required this.value,
    required this.unit,
    this.min = 0,
    this.max,
    this.step = 1,
    required this.onChanged,
    this.label,
  });

  @override
  State<StepperCounterTile> createState() => _StepperCounterTileState();
}

class _StepperCounterTileState extends State<StepperCounterTile> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _formatValue(widget.value));
  }

  @override
  void didUpdateWidget(covariant StepperCounterTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      final currentParsed = double.tryParse(_controller.text) ?? 0;
      if ((currentParsed - widget.value).abs() > 0.001) {
        _controller.text = _formatValue(widget.value);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatValue(double v) {
    if (v == v.roundToDouble()) {
      return v.toInt().toString();
    }
    return v.toStringAsFixed(1);
  }

  void _update(double newValue) {
    double clamped = newValue < widget.min ? widget.min : newValue;
    if (widget.max != null && clamped > widget.max!) {
      clamped = widget.max!;
    }
    _controller.text = _formatValue(clamped);
    widget.onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label != null) ...[
          Text(
            widget.label!,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
        ],
        // Main Stepper Control Container (Min 56px height)
        Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
          ),
          child: Row(
            children: [
              // Minus Button (Circle min 48x48)
              SizedBox(
                width: 48,
                height: 48,
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    shape: const CircleBorder(),
                    padding: EdgeInsets.zero,
                  ),
                  onPressed: widget.value <= widget.min
                      ? null
                      : () => _update(widget.value - widget.step),
                  child: const Icon(Icons.remove, size: 24),
                ),
              ),
              const SizedBox(width: 8),

              // Center editable quantity & unit
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: IntrinsicWidth(
                        child: TextField(
                          controller: _controller,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.5,
                          ),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                            isDense: true,
                          ),
                          onChanged: (text) {
                            final parsed = double.tryParse(text);
                            if (parsed != null) {
                              widget.onChanged(parsed < widget.min ? widget.min : parsed);
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        widget.unit,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Plus Button (Circle min 48x48)
              SizedBox(
                width: 48,
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    shape: const CircleBorder(),
                    padding: EdgeInsets.zero,
                  ),
                  onPressed: widget.max != null && widget.value >= widget.max!
                      ? null
                      : () => _update(widget.value + widget.step),
                  child: const Icon(Icons.add, size: 24, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Quick Increment Pills
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [5, 10, 25, 50, 100].map((inc) {
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ActionChip(
                  label: Text('+$inc', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                  onPressed: () => _update(widget.value + inc),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}
