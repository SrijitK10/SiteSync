import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

/// Accessible voice recorder button supporting BOTH single-tap start/stop AND
/// press-and-hold recording, without squeezing sibling input fields.
class VoiceHoldToSpeakButton extends StatefulWidget {
  final Future<void> Function(String filePath) onRecordingComplete;
  final VoidCallback? onRecordingCancel;
  final ValueChanged<bool>? onRecordingStateChanged;
  final double size;

  const VoiceHoldToSpeakButton({
    super.key,
    required this.onRecordingComplete,
    this.onRecordingCancel,
    this.onRecordingStateChanged,
    this.size = 48.0,
  });

  @override
  State<VoiceHoldToSpeakButton> createState() =>
      _VoiceHoldToSpeakButtonState();
}

class _VoiceHoldToSpeakButtonState extends State<VoiceHoldToSpeakButton> {
  late final AudioRecorder _audioRecorder;
  bool _isRecording = false;
  bool _isCancelled = false;
  int _recordDurationSeconds = 0;
  Timer? _timer;
  Offset _startPosition = Offset.zero;
  OverlayEntry? _statusOverlay;

  @override
  void initState() {
    super.initState();
    _audioRecorder = AudioRecorder();
  }

  @override
  void dispose() {
    _removeOverlay();
    _timer?.cancel();
    _audioRecorder.dispose();
    super.dispose();
  }

  void _removeOverlay() {
    _statusOverlay?.remove();
    _statusOverlay = null;
  }

  void _showStatusOverlay() {
    _removeOverlay();
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    _statusOverlay = OverlayEntry(
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        final l = AppLocalizations.of(ctx)!;
        final danger = AppTheme.statusDanger(ctx);
        final m = (_recordDurationSeconds ~/ 60).toString().padLeft(2, '0');
        final s = (_recordDurationSeconds % 60).toString().padLeft(2, '0');

        return Positioned(
          left: 16,
          right: 16,
          bottom: MediaQuery.viewInsetsOf(ctx).bottom + 80,
          child: Material(
            color: Colors.transparent,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: AppTheme.cardDecoration(
                    ctx,
                    color: cs.surface,
                    borderColor: danger,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.mic_rounded, color: danger, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        '$m:$s',
                        style: AppTheme.tabular(
                          TextStyle(
                            color: danger,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          l.tapToStopRecording,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () {
                          _isCancelled = true;
                          _stopRecording();
                        },
                        child: Text(l.cancel),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(_statusOverlay!);
  }

  Future<void> _startRecording() async {
    final l = AppLocalizations.of(context)!;
    try {
      final hasPermission = await _audioRecorder.hasPermission();
      if (!hasPermission) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l.micPermissionDenied)),
          );
        }
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final path =
          '${tempDir.path}/site_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _audioRecorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000),
        path: path,
      );

      if (!mounted) return;
      setState(() {
        _isRecording = true;
        _isCancelled = false;
        _recordDurationSeconds = 0;
      });
      widget.onRecordingStateChanged?.call(true);
      _showStatusOverlay();

      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_isRecording) return;
        setState(() => _recordDurationSeconds++);
        _statusOverlay?.markNeedsBuild();
      });
    } catch (_) {
      if (mounted) {
        setState(() => _isRecording = false);
        widget.onRecordingStateChanged?.call(false);
        _removeOverlay();
      }
    }
  }

  Future<void> _stopRecording() async {
    _timer?.cancel();
    _removeOverlay();
    if (!_isRecording) return;

    final path = await _audioRecorder.stop();
    final cancelled = _isCancelled;
    final duration = _recordDurationSeconds;

    if (mounted) {
      setState(() {
        _isRecording = false;
        _recordDurationSeconds = 0;
      });
      widget.onRecordingStateChanged?.call(false);
    }

    if (cancelled || duration < 1) {
      if (path != null) {
        try {
          final f = File(path);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      widget.onRecordingCancel?.call();
      return;
    }

    if (path != null) {
      final f = File(path);
      if (await f.exists() && await f.length() > 0) {
        await widget.onRecordingComplete(path);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final bg = _isRecording ? AppTheme.statusDanger(context) : cs.primary;

    return Tooltip(
      message: l.holdToSpeakHint,
      child: GestureDetector(
        onTap: () {
          if (_isRecording) {
            _stopRecording();
          } else {
            _startRecording();
          }
        },
        onLongPressStart: (details) {
          if (_isRecording) return;
          _startPosition = details.globalPosition;
          _startRecording();
        },
        onLongPressMoveUpdate: (details) {
          final diff = details.globalPosition.dx - _startPosition.dx;
          if (diff < -60 && !_isCancelled) {
            _isCancelled = true;
            _statusOverlay?.markNeedsBuild();
          }
        },
        onLongPressEnd: (_) {
          if (_isRecording) _stopRecording();
        },
        child: Material(
          color: bg,
          shape: const CircleBorder(),
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: Icon(
              _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),
        ),
      ),
    );
  }
}
