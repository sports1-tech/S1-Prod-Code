import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Mobile / test fallback. Web uses [scoring_sound_web.dart].
class ScoringSound {
  ScoringSound._();

  static final ValueNotifier<bool> muted = ValueNotifier(false);
  static final AudioPlayer _player = AudioPlayer();
  static DateTime? _lastPlay;

  static void toggleMute() => muted.value = !muted.value;

  static void unlock() {}

  static void playPoint() {
    if (muted.value) return;
    final now = DateTime.now();
    if (_lastPlay != null &&
        now.difference(_lastPlay!) < const Duration(milliseconds: 220)) {
      return;
    }
    _lastPlay = now;
    try {
      _player.play(
        AssetSource('sounds/point_win.wav'),
        volume: 0.5,
      );
    } catch (e) {
      debugPrint('sports1: point sound skipped → $e');
    }
  }
}
