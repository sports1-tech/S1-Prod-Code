// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

import 'package:flutter/foundation.dart';

/// Plays a short chime in the same tap as +1 so the browser allows audio.
class ScoringSound {
  ScoringSound._();

  static final ValueNotifier<bool> muted = ValueNotifier(false);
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
      html.AudioElement()
        ..src = 'assets/assets/sounds/point_win.wav'
        ..volume = 0.45
        ..play();
    } catch (e) {
      debugPrint('sports1: point sound skipped → $e');
    }
  }
}
