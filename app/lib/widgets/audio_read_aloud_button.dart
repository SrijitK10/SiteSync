import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../l10n/app_localizations.dart';
import '../state/settings_provider.dart';

/// Tracks which [AudioReadAloudButton] key is currently speaking via a single
/// shared [FlutterTts] instance so callbacks never overwrite each other.
class TtsSpeakerNotifier extends Notifier<String?> {
  late final FlutterTts _tts;
  bool _initialized = false;

  @override
  String? build() {
    if (!_initialized) {
      _initialized = true;
      _tts = FlutterTts();
      _tts.setCompletionHandler(() => state = null);
      _tts.setCancelHandler(() => state = null);
      _tts.setErrorHandler((_) => state = null);
      ref.onDispose(() {
        _tts.stop();
      });
    }
    return null;
  }

  /// Toggles playback for [key]. Stops playback if [key] is already speaking.
  Future<void> toggleSpeak({
    required String key,
    required String text,
    required String locale,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final wasSame = state == key;
    await _tts.stop();
    if (wasSame) {
      state = null;
      return;
    }

    state = key;
    try {
      await _tts.setLanguage(locale);
      await _tts.setSpeechRate(0.5);
      await _tts.speak(trimmed);
    } catch (_) {
      if (state == key) {
        state = null;
      }
    }
  }

  /// Stops playback only if [key] is the currently active speaker.
  void stopIfOwned(String key) {
    if (state == key) {
      state = null;
      _tts.stop();
    }
  }
}

final ttsSpeakerProvider = NotifierProvider<TtsSpeakerNotifier, String?>(
  TtsSpeakerNotifier.new,
);

/// Accessible button that reads a short message or task aloud in the active
/// app language (falling back to translated text when provided).
class AudioReadAloudButton extends ConsumerStatefulWidget {
  final String text;
  final Map<String, dynamic>? translations;
  final double iconSize;

  const AudioReadAloudButton({
    super.key,
    required this.text,
    this.translations,
    this.iconSize = 20,
  });

  @override
  ConsumerState<AudioReadAloudButton> createState() =>
      _AudioReadAloudButtonState();
}

class _AudioReadAloudButtonState extends ConsumerState<AudioReadAloudButton> {
  final String _instanceKey = UniqueKey().toString();
  TtsSpeakerNotifier? _notifier;

  @override
  void dispose() {
    _notifier?.stopIfOwned(_instanceKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _notifier = ref.read(ttsSpeakerProvider.notifier);
    final activeKey = ref.watch(ttsSpeakerProvider);
    final isSpeaking = activeKey == _instanceKey;

    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final lang = ref.watch(appSettingsProvider).locale.languageCode;

    return IconButton(
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      padding: EdgeInsets.zero,
      tooltip: isSpeaking ? l.stopReadingTooltip : l.readAloudTooltip,
      onPressed: () {
        var textToRead = widget.text;
        var ttsLocale = 'en-IN';
        if (lang == 'bn') {
          ttsLocale = 'bn-IN';
          final tr = widget.translations?['bn']?.toString().trim();
          if (tr != null && tr.isNotEmpty) textToRead = tr;
        } else if (lang == 'hi') {
          ttsLocale = 'hi-IN';
          final tr = widget.translations?['hi']?.toString().trim();
          if (tr != null && tr.isNotEmpty) textToRead = tr;
        }

        ref
            .read(ttsSpeakerProvider.notifier)
            .toggleSpeak(key: _instanceKey, text: textToRead, locale: ttsLocale);
      },
      icon: Icon(
        isSpeaking ? Icons.stop_circle_rounded : Icons.volume_up_rounded,
        size: widget.iconSize,
        color: isSpeaking ? cs.primary : cs.onSurfaceVariant,
      ),
    );
  }
}
