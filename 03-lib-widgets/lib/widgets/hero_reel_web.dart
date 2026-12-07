import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// Muted looping reel. Footage is real play, licensed for reuse:
/// Pexels 37318760 (pickleball), Mixkit 43499 (football),
/// Mixkit 869 (tennis), and Pexels 8053484 (bright indoor badminton).
class HeroReel extends StatefulWidget {
  final bool active;
  const HeroReel({super.key, this.active = true});

  static web.HTMLVideoElement? _video;

  static void setPlaying(bool playing) {
    final video = _video;
    if (video == null) return;
    if (playing) {
      video.play().toDart.catchError((Object _) => null);
    } else {
      video.pause();
    }
  }

  @override
  State<HeroReel> createState() => _HeroReelState();
}

class _HeroReelState extends State<HeroReel> {
  static var _ready = false;

  @override
  void initState() {
    super.initState();
    if (_ready) return;
    _ready = true;
    ui_web.platformViewRegistry.registerViewFactory('s1-hero-reel', (int _) {
      final video = web.HTMLVideoElement()
        ..autoplay = true
        ..loop = true
        ..muted = true
        ..defaultMuted = true
        ..controls = false
        ..preload = 'metadata'
        // First frame of the reel — shown until playback has pixels.
        ..poster = 'hero/poster-v6.jpg?v=6'
        ..src = 'hero/sports-reel.mp4?v=6';
      video
        ..playsInline = true
        ..disablePictureInPicture = true;
      video.setAttribute('autoplay', '');
      video.setAttribute('muted', '');
      video.setAttribute('loop', '');
      video.setAttribute('playsinline', '');
      video.setAttribute('webkit-playsinline', '');
      video.setAttribute('poster', 'hero/poster-v6.jpg?v=6');
      video.removeAttribute('controls');
      video.controls = false;
      video.volume = 0;
      HeroReel._video = video;
      final style = video.style;
      style.width = '100%';
      style.height = '100%';
      style.objectFit = 'cover';
      style.pointerEvents = 'none';
      // Opaque so nothing under the platform view shows through.
      style.backgroundColor = '#000';
      style.backgroundImage = 'url(hero/poster-v6.jpg?v=6)';
      style.backgroundSize = 'cover';
      style.backgroundPosition = 'center';
      void start() {
        video.muted = true;
        video.controls = false;
        video.play().toDart.catchError((Object _) => null);
      }
      video.oncanplay = ((web.Event _) => start()).toJS;
      video.onloadeddata = ((web.Event _) => start()).toJS;
      start();
      return video;
    });
  }

  @override
  void didUpdateWidget(covariant HeroReel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      HeroReel.setPlaying(widget.active);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Drop the platform view while scrolled away — it is a common Flutter-web
    // scroll jank source. Poster keeps the hero looking filled.
    if (!widget.active) {
      return Image.network(
        'hero/poster-v6.jpg?v=6',
        fit: BoxFit.cover,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF000000)),
      );
    }
    return const HtmlElementView(viewType: 's1-hero-reel');
  }
}
