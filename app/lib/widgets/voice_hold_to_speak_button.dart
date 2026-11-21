import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class VoiceHoldToSpeakButton extends StatefulWidget {
  final Future<void> Function(String filePath) onRecordingComplete;
  final VoidCallback? onRecordingCancel;
  final double size;

  const VoiceHoldToSpeakButton({
    super.key,
    required this.onRecordingComplete,
    this.onRecordingCancel,
    this.size = 52.0,
  });

  @override
  State<VoiceHoldToSpeakButton> createState() => _VoiceHoldToSpeakButtonState();
}

class _VoiceHoldToSpeakButtonState extends State<VoiceHoldToSpeakButton>
    with SingleTickerProviderStateMixin {
  late final AudioRecorder _audioRecorder;
  StreamSubscription<Amplitude>? _amplitudeSub;
  Timer? _timer;

  bool _isRecording = false;
  int _recordDurationSeconds = 0;
  double _currentAmplitude = 0.2; // 0.1 to 1.0
  Offset _startPosition = Offset.zero;
  bool _isCancelled = false;

  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _audioRecorder = AudioRecorder();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _amplitudeSub?.cancel();
    _timer?.cancel();
    _audioRecorder.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    try {
      final hasPermission = await _audioRecorder.hasPermission();
      if (!hasPermission) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Microphone permission required for voice notes.')),
          );
        }
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final path = '${tempDir.path}/site_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      _isCancelled = false;
      _recordDurationSeconds = 0;

      await _audioRecorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000),
        path: path,
      );

      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) {
          setState(() => _recordDurationSeconds++);
        }
      });

      _amplitudeSub?.cancel();
      _amplitudeSub = _audioRecorder
          .onAmplitudeChanged(const Duration(milliseconds: 120))
          .listen((amp) {
        if (mounted) {
          // amp.current is in dB, typically -60 to 0
          final db = amp.current.clamp(-50.0, 0.0);
          final norm = (db + 50.0) / 50.0; // 0.0 to 1.0
          setState(() {
            _currentAmplitude = (norm * 0.8 + 0.2).clamp(0.2, 1.0);
          });
        }
      });

      setState(() => _isRecording = true);
    } catch (e) {
      debugPrint('Error starting audio recorder: $e');
    }
  }

  Future<void> _stopRecording() async {
    if (!_isRecording) return;
    _timer?.cancel();
    _amplitudeSub?.cancel();

    final path = await _audioRecorder.stop();
    final duration = _recordDurationSeconds;
    final cancelled = _isCancelled;

    setState(() {
      _isRecording = false;
      _recordDurationSeconds = 0;
      _currentAmplitude = 0.2;
    });

    if (cancelled) {
      if (path != null) {
        final f = File(path);
        if (await f.exists()) await f.delete();
      }
      widget.onRecordingCancel?.call();
      return;
    }

    if (duration < 1 && path != null) {
      // Too short, disregard tap
      final f = File(path);
      if (await f.exists()) await f.delete();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Hold to speak, release when done!'),
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    if (path != null) {
      widget.onRecordingComplete(path);
    }
  }

  void _cancelRecording() {
    _isCancelled = true;
    _stopRecording();
  }

  String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Live recording waveform overlay & duration when active
        if (_isRecording)
          Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: isDark ? 0.25 : 0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.red.withValues(alpha: 0.4)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _formatDuration(_recordDurationSeconds),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
                const SizedBox(width: 8),
                // 5-bar live waveform
                SizedBox(
                  height: 18,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _buildWaveBar(0.4),
                      _buildWaveBar(0.7),
                      _buildWaveBar(1.0),
                      _buildWaveBar(0.6),
                      _buildWaveBar(0.3),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'Slide ← to cancel',
                  style: TextStyle(
                    fontSize: 10,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ],
            ),
          ),

        // Hold-to-Speak Microphone Target
        GestureDetector(
          onLongPressStart: (details) {
            _startPosition = details.globalPosition;
            _startRecording();
          },
          onLongPressMoveUpdate: (details) {
            if (_isRecording) {
              final diff = details.globalPosition.dx - _startPosition.dx;
              if (diff < -80) {
                // Slid far left -> Cancel
                _cancelRecording();
              }
            }
          },
          onLongPressEnd: (_) => _stopRecording(),
          onLongPressCancel: () => _cancelRecording(),
          child: AnimatedBuilder(
            animation: _pulseController,
            builder: (ctx, child) {
              final scale = _isRecording ? (1.0 + _pulseController.value * 0.12) : 1.0;
              return Transform.scale(
                scale: scale,
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    gradient: _isRecording
                        ? const LinearGradient(
                            colors: [Color(0xFFE53935), Color(0xFFC62828)],
                          )
                        : LinearGradient(
                            colors: [
                              theme.colorScheme.primary,
                              theme.colorScheme.primary.withValues(alpha: 0.85),
                            ],
                          ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (_isRecording ? Colors.red : theme.colorScheme.primary)
                            .withValues(alpha: 0.4),
                        blurRadius: _isRecording ? 14 : 6,
                        spreadRadius: _isRecording ? 2 : 0,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Icon(
                      _isRecording ? Icons.mic_rounded : Icons.mic_none_rounded,
                      color: Colors.white,
                      size: widget.size * 0.52,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildWaveBar(double heightFactor) {
    final effectiveHeight = 16.0 * (_currentAmplitude * heightFactor).clamp(0.25, 1.0);
    return Container(
      width: 3,
      height: effectiveHeight,
      margin: const EdgeInsets.symmetric(horizontal: 1.5),
      decoration: BoxDecoration(
        color: Colors.red.shade400,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
