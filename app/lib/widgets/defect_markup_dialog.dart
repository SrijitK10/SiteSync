import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class DefectMarkupDialog extends StatefulWidget {
  final File imageFile;

  const DefectMarkupDialog({super.key, required this.imageFile});

  static Future<File?> show(BuildContext context, {required File imageFile}) {
    return showDialog<File>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => DefectMarkupDialog(imageFile: imageFile),
    );
  }

  @override
  State<DefectMarkupDialog> createState() => _DefectMarkupDialogState();
}

class _DefectMarkupDialogState extends State<DefectMarkupDialog> {
  final List<List<Offset>> _circles = [];
  List<Offset>? _currentCircle;
  ui.Image? _decodedUiImage;
  bool _isLoading = true;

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
    if (_decodedUiImage == null || _circles.isEmpty) {
      return widget.imageFile;
    }

    final origW = _decodedUiImage!.width.toDouble();
    final origH = _decodedUiImage!.height.toDouble();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, origW, origH));

    // 1. Draw base image
    canvas.drawImage(_decodedUiImage!, Offset.zero, Paint());

    // 2. Draw scaled red defect circles
    final paint = Paint()
      ..color = Colors.red
      ..style = PaintingStyle.stroke
      ..strokeWidth = (origW * 0.008).clamp(4.0, 14.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final circle in _circles) {
      if (circle.length < 2) continue;
      final path = Path();
      path.moveTo(circle[0].dx * origW, circle[0].dy * origH);
      for (int i = 1; i < circle.length; i++) {
        path.lineTo(circle[i].dx * origW, circle[i].dy * origH);
      }
      canvas.drawPath(path, paint);
    }

    final picture = recorder.endRecording();
    final markedImg = await picture.toImage(origW.toInt(), origH.toInt());
    final byteData = await markedImg.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return widget.imageFile;

    final targetPath = widget.imageFile.path.replaceAll(
      RegExp(r'\.[a-zA-Z]+$'),
      '_markup.png',
    );
    final targetFile = File(targetPath);
    await targetFile.writeAsBytes(byteData.buffer.asUint8List());
    return targetFile;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.background,
      title: Row(
        children: [
          const Icon(Icons.highlight_alt_rounded, color: Colors.red, size: 22),
          const SizedBox(width: 8),
          const Text('Circle Site Defect (Optional)', style: TextStyle(fontSize: 16)),
        ],
      ),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: _isLoading
          ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Draw with your finger to highlight cracked plaster, exposed wires, or defects.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: AspectRatio(
                    aspectRatio: (_decodedUiImage!.width / _decodedUiImage!.height).clamp(0.6, 1.8),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final boxW = constraints.maxWidth;
                        final boxH = constraints.maxHeight;

                        return GestureDetector(
                          onPanStart: (details) {
                            setState(() {
                              _currentCircle = [
                                Offset(
                                  details.localPosition.dx / boxW,
                                  details.localPosition.dy / boxH,
                                ),
                              ];
                              _circles.add(_currentCircle!);
                            });
                          },
                          onPanUpdate: (details) {
                            if (_currentCircle == null) return;
                            setState(() {
                              _currentCircle!.add(
                                Offset(
                                  (details.localPosition.dx / boxW).clamp(0.0, 1.0),
                                  (details.localPosition.dy / boxH).clamp(0.0, 1.0),
                                ),
                              );
                            });
                          },
                          onPanEnd: (_) => _currentCircle = null,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.file(widget.imageFile, fit: BoxFit.fill),
                              CustomPaint(
                                painter: _DefectMarkupPainter(
                                  circles: _circles,
                                  width: boxW,
                                  height: boxH,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (_circles.isNotEmpty)
                      TextButton.icon(
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: () {
                          setState(() {
                            if (_circles.isNotEmpty) _circles.removeLast();
                          });
                        },
                        icon: const Icon(Icons.undo, size: 14),
                        label: const Text('Undo', style: TextStyle(fontSize: 12)),
                      ),
                    if (_circles.isNotEmpty)
                      TextButton.icon(
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: () => setState(() => _circles.clear()),
                        icon: const Icon(Icons.clear_all, size: 14),
                        label: const Text('Clear', style: TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
              ],
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, widget.imageFile),
          child: const Text('Skip Markup'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppTheme.primary),
          onPressed: () async {
            final exported = await _exportMarkedUpImage();
            if (context.mounted) Navigator.pop(context, exported);
          },
          child: Text(_circles.isEmpty ? 'Continue' : 'Apply Markup (${_circles.length})'),
        ),
      ],
    );
  }
}

class _DefectMarkupPainter extends CustomPainter {
  final List<List<Offset>> circles;
  final double width;
  final double height;

  _DefectMarkupPainter({
    required this.circles,
    required this.width,
    required this.height,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.red
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final circle in circles) {
      if (circle.length < 2) continue;
      final path = Path();
      path.moveTo(circle[0].dx * width, circle[0].dy * height);
      for (int i = 1; i < circle.length; i++) {
        path.lineTo(circle[i].dx * width, circle[i].dy * height);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DefectMarkupPainter oldDelegate) => true;
}
