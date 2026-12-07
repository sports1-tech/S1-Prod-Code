import 'dart:async';

import 'package:flutter/material.dart';

import '../models/tournament_models.dart';

/// Who should see umpire action flashes.
enum SpectatorNoticeAudience {
  /// Match / Watch Live viewers — no shuttle or tube flashes.
  public,

  /// Umpire scoreboard and organizer spectator screens — all action kinds.
  staff,
}

/// Compact toast when an umpire logs an in-match action.
///
/// Notices already on the match when this opens are not replayed. Shuttle and
/// tube changes are staff-only ([SpectatorNoticeAudience.staff]).
class SpectatorNoticeHost extends StatefulWidget {
  final List<LiveMatch> matches;
  final Widget child;
  final SpectatorNoticeAudience audience;

  const SpectatorNoticeHost({
    super.key,
    required this.matches,
    required this.child,
    this.audience = SpectatorNoticeAudience.public,
  });

  /// Kinds never shown to public Watch Live / participant screens.
  static const staffOnlyKinds = {'shuttle', 'tube'};

  @override
  State<SpectatorNoticeHost> createState() => _SpectatorNoticeHostState();
}

class _SpectatorNoticeHostState extends State<SpectatorNoticeHost>
    with SingleTickerProviderStateMixin {
  final _seen = <String>{};
  final _queue = <_Flash>[];
  _Flash? _current;
  bool _ready = false;
  Timer? _arm;
  late final AnimationController _motion;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _current = null);
          _showNext();
        }
      });
    _ingest(widget.matches);
    _arm = Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      setState(() => _ready = true);
      _ingest(widget.matches);
    });
  }

  @override
  void didUpdateWidget(covariant SpectatorNoticeHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ingest(widget.matches);
  }

  @override
  void dispose() {
    _arm?.cancel();
    _motion.dispose();
    super.dispose();
  }

  bool _allowed(String kind) {
    if (widget.audience == SpectatorNoticeAudience.staff) return true;
    return !SpectatorNoticeHost.staffOnlyKinds.contains(kind);
  }

  void _ingest(List<LiveMatch> matches) {
    var added = false;
    for (final match in matches) {
      final at = match.noticeAt;
      if (at == null || match.noticeText.isEmpty) continue;
      final kind = match.noticeKind.trim();
      if (!_allowed(kind)) continue;
      final key = '${match.id}|${at.toIso8601String()}';
      if (_seen.contains(key)) continue;
      _seen.add(key);
      if (!_ready) continue;
      if (DateTime.now().difference(at) > const Duration(seconds: 15)) continue;
      _queue.add(_Flash(
        court: match.court.trim().isEmpty ? 'Court' : match.court.trim(),
        kind: kind,
        text: match.noticeText,
        players: '${match.teamA}  vs  ${match.teamB}',
      ));
      added = true;
    }
    if (added && _current == null) _showNext();
  }

  void _showNext() {
    if (_queue.isEmpty || _current != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _queue.isEmpty || _current != null) return;
      setState(() => _current = _queue.removeAt(0));
      _motion.forward(from: 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final flash = _current;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (flash != null)
          Positioned(
            left: 12,
            right: 12,
            top: 12,
            child: SafeArea(
              bottom: false,
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _motion,
                  builder: (context, _) {
                    final t = _motion.value;
                    final opacity = t < 0.1
                        ? t / 0.1
                        : t > 0.85
                            ? (1 - t) / 0.15
                            : 1.0;
                    final dy = (1 - opacity.clamp(0.0, 1.0)) * -12;
                    return Opacity(
                      opacity: opacity.clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(0, dy),
                        child: _NoticeToast(
                          flash: flash,
                          style: _styleFor(flash.kind),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Flash {
  final String court;
  final String kind;
  final String text;
  final String players;

  const _Flash({
    required this.court,
    required this.kind,
    required this.text,
    required this.players,
  });
}

class _NoticeStyle {
  final IconData icon;
  final Color color;

  const _NoticeStyle(this.icon, this.color);
}

_NoticeStyle _styleFor(String kind) => switch (kind) {
      'shuttle' => const _NoticeStyle(Icons.sports_tennis, Color(0xFF38BDF8)),
      'tube' =>
        const _NoticeStyle(Icons.inventory_2_outlined, Color(0xFF4ADE80)),
      'referee' => const _NoticeStyle(Icons.support_agent, Color(0xFFF9A8D4)),
      'injury' =>
        const _NoticeStyle(Icons.medical_services_outlined, Color(0xFFFB7185)),
      'timeout' => const _NoticeStyle(Icons.timer_outlined, Color(0xFFFBBF24)),
      'sanction' => const _NoticeStyle(Icons.style_outlined, Color(0xFF7DD3FC)),
      'suspend' =>
        const _NoticeStyle(Icons.pause_circle_filled, Color(0xFFF87171)),
      'walkover' => const _NoticeStyle(Icons.flag, Color(0xFFFBBF24)),
      _ => const _NoticeStyle(Icons.play_circle_fill, Color(0xFF4ADE80)),
    };

class _NoticeToast extends StatelessWidget {
  final _Flash flash;
  final _NoticeStyle style;

  const _NoticeToast({required this.flash, required this.style});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: style.color.withValues(alpha: 0.85)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: style.color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(style.icon, color: style.color, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${flash.court}  ·  ${flash.text}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        flash.players,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
