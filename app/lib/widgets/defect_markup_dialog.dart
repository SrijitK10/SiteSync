import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

/// Fullscreen/adaptive photo annotation dialog for circling site defects
/// without aspect-ratio distortion.
class DefectMarkupDialog extends StatefulWidget {
  final File imageFile;

  const DefectMarkupDialog({super.key, required this.imageFile});

  /// Opens the markup dialog and returns the marked-up image file (or the
  /// original file when skipped / left unmarked).
  static Future<File?> show(BuildContext context, {required File imageFile}) {
    return showDialog<File>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DefectMarkupDialog(imageFile: imageFile),
    );
  }

  @override
  State<DefectMarkupDialog> createState() => _DefectMarkupDialogState();
}

class _DefectMarkupDialogState extends State<DefectMarkupDialog> {
  final List<List<Offset>> _strokes = [];
  List<Offset>? _currentStroke;
  ui.Image? _decodedUiImage;
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  Future<void> _loadImage() async {
    final bytes = await widget.imageFile.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    if (mounted) {
      setState(() {
        _decodedUiImage = frame.image;
        _isLoading = false;
      });
    }
  }

  Future<File> _exportMarkedUpImage() async {
    if (_decodedUiImage == null || _strokes.isEmpty) {
      return widget.imageFile;
    }

    final origW = _decodedUiImage!.width.toDouble();
    final origH = _decodedUiImage!.height.toDouble();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, origW, origH));

    canvas.drawImage(_decodedUiImage!, Offset.zero, Paint());

    final paint = Paint()
      ..color = AppTheme.danger
      ..style = PaintingStyle.stroke
      ..strokeWidth = (origW * 0.008).clamp(4.0, 14.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final stroke in _strokes) {
      if (stroke.length < 2) continue;
      final path = Path()
        ..moveTo(stroke[0].dx * origW, stroke[0].dy * origH);
      for (int i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].dx * origW, stroke[i].dy * origH);
      }
      canvas.drawPath(path, paint);
    }

    final picture = recorder.endRecording();
    final markedImg = await picture.toImage(origW.toInt(), origH.toInt());
    final byteData = await markedImg.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return widget.imageFile;

    final dir = widget.imageFile.parent.path;
    final name = widget.imageFile.uri.pathSegments.last;
    final dotIdx = name.lastIndexOf('.');
    final base = dotIdx > 0 ? name.substring(0, dotIdx) : name;
    final targetFile = File('$dir/${base}_markup.png');
    await targetFile.writeAsBytes(byteData.buffer.asUint8List());
    return targetFile;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);
    final isWide = size.width >= 640;

    return Dialog(
      insetPadding: isWide
          ? const EdgeInsets.all(24)
          : const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 720,
          maxHeight: size.height * 0.9,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.gesture_rounded, color: cs.error, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l.markDefectTitle,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                    icon: const Icon(Icons.close_rounded),
                    tooltip: l.closeBtn,
                    onPressed: _isSaving
                        ? null
                        : () => Navigator.pop(context, widget.imageFile),
                  ),
                ],
              ),
              Text(
                l.markDefectInstruction,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: _isLoading || _decodedUiImage == null
                    ? const SizedBox(
                        height: 220,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : Center(
                        child: AspectRatio(
                          aspectRatio:
                              _decodedUiImage!.width / _decodedUiImage!.height,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final boxW = constraints.maxWidth;
                              final boxH = constraints.maxHeight;

                              return GestureDetector(
                                onPanStart: (details) {
                                  if (boxW <= 0 || boxH <= 0) return;
                                  setState(() {
                                    _currentStroke = [
                                      Offset(
                                        (details.localPosition.dx / boxW)
                                            .clamp(0.0, 1.0),
                                        (details.localPosition.dy / boxH)
                                            .clamp(0.0, 1.0),
                                      ),
                                    ];
                                    _strokes.add(_currentStroke!);
                                  });
                                },
                                onPanUpdate: (details) {
                                  if (_currentStroke == null ||
                                      boxW <= 0 ||
                                      boxH <= 0) {
                                    return;
                                  }
                                  setState(() {
                                    _currentStroke!.add(
                                      Offset(
                                        (details.localPosition.dx / boxW)
                                            .clamp(0.0, 1.0),
                                        (details.localPosition.dy / boxH)
                                            .clamp(0.0, 1.0),
                                      ),
                                    );
                                  });
                                },
                                onPanEnd: (_) => _currentStroke = null,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.file(
                                        widget.imageFile,
                                        fit: BoxFit.contain,
                                      ),
                                      CustomPaint(
                                        painter: _DefectMarkupPainter(
                                          strokes: _strokes,
                                          width: boxW,
                                          height: boxH,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_strokes.isNotEmpty) ...[
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          onPressed: _isSaving
                              ? null
                              : () => setState(() => _strokes.removeLast()),
                          icon: const Icon(Icons.undo_rounded, size: 18),
                          label: Text(l.undoBtn),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          onPressed: _isSaving
                              ? null
                              : () => setState(() => _strokes.clear()),
                          icon: const Icon(Icons.clear_all_rounded, size: 18),
                          label: Text(l.clearBtn),
                        ),
                      ],
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: _isSaving
                            ? null
                            : () => Navigator.pop(context, widget.imageFile),
                        child: Text(l.skipBtn),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: _isSaving
                            ? null
                            : () async {
                                setState(() => _isSaving = true);
                                final exported = await _exportMarkedUpImage();
                                if (context.mounted) {
                                  Navigator.pop(context, exported);
                                }
                              },
                        child: Text(
                          _strokes.isEmpty
                              ? l.continueBtn
                              : l.applyMarkupCountBtn(_strokes.length),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DefectMarkupPainter extends CustomPainter {
  final List<List<Offset>> strokes;
  final double width;
  final double height;

  _DefectMarkupPainter({
    required this.strokes,
    required this.width,
    required this.height,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppTheme.danger
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final stroke in strokes) {
      if (stroke.length < 2) continue;
      final path = Path()
        ..moveTo(stroke[0].dx * width, stroke[0].dy * height);
      for (int i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].dx * width, stroke[i].dy * height);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DefectMarkupPainter oldDelegate) => true;
}
