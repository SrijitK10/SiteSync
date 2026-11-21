import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../state/auth_provider.dart';
import '../theme/app_theme.dart';

class AudioReadAloudButton extends ConsumerStatefulWidget {
  final String text;
  final Map<String, dynamic>? translations;
  final double iconSize;

  const AudioReadAloudButton({
    super.key,
    required this.text,
    this.translations,
    this.iconSize = 18,
  });

  @override
  ConsumerState<AudioReadAloudButton> createState() => _AudioReadAloudButtonState();
}

class _AudioReadAloudButtonState extends ConsumerState<AudioReadAloudButton> {
  static final FlutterTts _tts = FlutterTts();
  bool _isPlaying = false;

  @override
  void initState() {
    super.initState();
    _tts.setCompletionHandler(() {
      if (mounted) setState(() => _isPlaying = false);
    });
    _tts.setErrorHandler((_) {
      if (mounted) setState(() => _isPlaying = false);
    });
  }

  Future<void> _speak() async {
    if (_isPlaying) {
      await _tts.stop();
      if (mounted) setState(() => _isPlaying = false);
      return;
    }

    final user = ref.read(authProvider).currentUser;
    final lang = user?.preferredLang ?? 'en';

    String textToRead = widget.text;
    String ttsLocale = 'en-US';

    if (lang == 'bn') {
      ttsLocale = 'bn-IN';
      if (widget.translations != null && widget.translations!['bn'] != null) {
        textToRead = widget.translations!['bn'].toString();
      }
    } else if (lang == 'hi') {
      ttsLocale = 'hi-IN';
      if (widget.translations != null && widget.translations!['hi'] != null) {
        textToRead = widget.translations!['hi'].toString();
      }
    }

    try {
      setState(() => _isPlaying = true);
      await _tts.setLanguage(ttsLocale);
      await _tts.setSpeechRate(0.5);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _tts.speak(textToRead);
    } catch (e) {
      debugPrint('TTS Error: $e');
      if (mounted) setState(() => _isPlaying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
      iconSize: widget.iconSize,
      icon: Icon(
        _isPlaying ? Icons.volume_up_rounded : Icons.volume_down_rounded,
        color: _isPlaying ? AppTheme.accent : AppTheme.textSecondary,
      ),
      tooltip: 'Listen aloud',
      onPressed: _speak,
    );
  }
}
