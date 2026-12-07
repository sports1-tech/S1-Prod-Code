import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../services/live_backend.dart';
import '../state/app_state.dart';
import '../sync/session_store.dart';
import '../utils/seed_labels.dart';
import 'sign_in_dialog.dart';

/// Shared look for the live tournament and live match screens.
class LiveUi {
  LiveUi._();

  static const page = Color(0xFFF7F6F2);
  static const card = Colors.white;
  static const ink = Color(0xFF111714);
  static const muted = Color(0xFF6B7280);
  static const line = Color(0xFFE7E5DF);
  static const dark = Color(0xFF0F1A16);
  static const darkCard = Color(0xFF14201B);
  static const green = Color(0xFF1F5A43);
  static const greenSoft = Color(0xFFDDF3E6);
  static const greenInk = Color(0xFF1C7A4B);
  static const live = Color(0xFFE5484D);
  static const cream = Color(0xFFE9D6B4);
  static const creamInk = Color(0xFF2F261A);

  static const arena = 'assets/images/live_match_arena.webp';
  static const shuttle = 'assets/images/live_tournament_shuttle_hero.webp';
  static const court = 'assets/images/live_tournament_cover.webp';

  static const phoneMax = 480.0;
  static const websiteFrom = 760.0;

  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= websiteFrom;

  static String time(DateTime d) {
    final local = d.toLocal();
    final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m ${local.hour < 12 ? 'AM' : 'PM'}';
  }

  static String ago(DateTime at) {
    final diff = DateTime.now().toUtc().difference(at.toUtc());
    if (diff.inSeconds < 45) return 'Just now';
    if (diff.inMinutes < 60) {
      final m = diff.inMinutes < 1 ? 1 : diff.inMinutes;
      return '$m min ago';
    }
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    return '${diff.inDays} d ago';
  }

  static String startsIn(DateTime start) {
    final diff = start.toLocal().difference(DateTime.now());
    if (diff.isNegative) return 'Up next';
    if (diff.inMinutes < 60) return 'Starts in ${diff.inMinutes + 1} mins';
    if (diff.inHours < 24) {
      final h = diff.inHours;
      return 'Starts in $h ${h == 1 ? 'hr' : 'hrs'}';
    }
    return 'Starts ${time(start)}';
  }

  /// `MS - Quarter Final`
  static String matchLabel(LiveMatch m) {
    final round = m.round.trim();
    final cat = m.category.shortLabel;
    if (round.isEmpty) return cat;
    return '$cat - ${_titleCase(round)}';
  }

  static String _titleCase(String s) => s
      .split(' ')
      .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');

  static String sideLabel(String side) {
    final names = LiveMatch.displayNamesOnSide(side);
    if (names.isEmpty) return 'TBD';
    return names.join(' / ');
  }

  /// Second line under a player name: seed and partner info we actually have.
  static String? sideNote(LiveMatch m, String side) {
    if (LiveMatch.isPlaceholderSide(side)) return null;
    final seed = SeedLabels.seedForName(m.tournamentId, m.category, side);
    if (seed != null && seed > 0) return 'Seed $seed';
    return null;
  }

  static int setsWonA(LiveMatch m) => m.gamesA;
  static int setsWonB(LiveMatch m) => m.gamesB;

  /// Games as columns, plus the game in progress while live.
  static List<(int, int)> games(LiveMatch m) {
    final out = List<(int, int)>.from(m.periods);
    if (m.status == LiveMatchStatus.live) out.add((m.scoreA, m.scoreB));
    if (out.isEmpty && (m.scoreA > 0 || m.scoreB > 0)) {
      out.add((m.scoreA, m.scoreB));
    }
    return out;
  }

  /// One-line cricket score for list cards / live boards.
  static String cricketScoreLine(LiveMatch m) {
    final c = m.cricket;
    if (c == null) return '${m.scoreA} – ${m.scoreB}';
    if (c.resultText != null && c.resultText!.trim().isNotEmpty) {
      return c.resultText!;
    }
    return c.scoreSummary(teamA: m.teamA, teamB: m.teamB);
  }
}

/// Liked tournaments and match reminders, kept on this device.
class LivePrefs extends ChangeNotifier {
  LivePrefs._() {
    _likes.addAll(_read(_likesKey));
    _alerts.addAll(_read(_alertsKey));
  }

  static final LivePrefs instance = LivePrefs._();

  static const _likesKey = 's1_liked_tournaments';
  static const _alertsKey = 's1_match_alerts';

  final Set<String> _likes = {};
  final Set<String> _alerts = {};

  bool liked(String tournamentId) => _likes.contains(tournamentId);
  bool alerting(String matchId) => _alerts.contains(matchId);

  bool toggleLike(String tournamentId) {
    final on = _toggle(_likes, tournamentId, _likesKey);
    return on;
  }

  bool toggleAlert(String matchId) => _toggle(_alerts, matchId, _alertsKey);

  bool _toggle(Set<String> set, String id, String key) {
    final on = set.add(id);
    if (!on) set.remove(id);
    try {
      SessionStore.write(key, jsonEncode(set.toList()));
    } catch (_) {}
    notifyListeners();
    return on;
  }

  static List<String> _read(String key) {
    try {
      final raw = SessionStore.read(key);
      if (raw == null || raw.isEmpty) return const [];
      return (jsonDecode(raw) as List).map((e) => e.toString()).toList();
    } catch (_) {
      return const [];
    }
  }
}

/// The one "live" look used across sports1: red pill, white text, and a
/// softly pulsing white dot.
class LiveBadge extends StatelessWidget {
  final String label;
  final bool small;
  final double? fontSize;

  const LiveBadge({
    super.key,
    this.label = 'LIVE',
    this.small = false,
    this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    final size = fontSize ?? (small ? 9.5 : 11.5);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: size * 0.85,
        vertical: size * 0.38,
      ),
      decoration: BoxDecoration(
        color: LiveUi.live,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: LiveUi.live.withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LiveDot(size: size * 0.6),
          SizedBox(width: size * 0.5),
          Text(
            label,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: size,
              height: 1.1,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// White dot with a breathing halo, for use on a red background.
class LiveDot extends StatefulWidget {
  final double size;
  final Color color;

  const LiveDot({super.key, this.size = 7, this.color = Colors.white});

  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_pulse.value);
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color,
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.25 + 0.45 * t),
                blurRadius: 2 + 5 * t,
                spreadRadius: 0.5 + 1.5 * t,
              ),
            ],
          ),
        );
      },
    );
  }
}

class StatusPill extends StatelessWidget {
  final String label;
  final Color background;
  final Color foreground;

  const StatusPill({
    super.key,
    required this.label,
    this.background = LiveUi.greenSoft,
    this.foreground = LiveUi.greenInk,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontWeight: FontWeight.w800,
          fontSize: 10,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Initials avatar. Doubles sides show two overlapping circles.
class SideAvatar extends StatelessWidget {
  final String side;
  final double size;
  final bool onDark;

  const SideAvatar({
    super.key,
    required this.side,
    this.size = 30,
    this.onDark = false,
  });

  static const _palette = [
    Color(0xFF2F6B54),
    Color(0xFF8A5A2B),
    Color(0xFF3D5A80),
    Color(0xFF7A3E5B),
    Color(0xFF4F6D3A),
    Color(0xFF5B4B8A),
  ];

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final letters = parts.take(2).map((p) => p[0].toUpperCase()).join();
    return letters.isEmpty ? '?' : letters;
  }

  Widget _circle(String name) {
    final color = _palette[name.hashCode.abs() % _palette.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(
          color: onDark ? LiveUi.darkCard : Colors.white,
          width: 1.5,
        ),
      ),
      child: Text(
        _initials(name),
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.36,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final names = LiveMatch.displayNamesOnSide(side);
    if (names.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: onDark ? Colors.white12 : LiveUi.line,
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.person_outline,
          size: size * 0.55,
          color: onDark ? Colors.white54 : LiveUi.muted,
        ),
      );
    }
    if (names.length == 1) return _circle(names.first);
    return SizedBox(
      width: size * 1.55,
      height: size,
      child: Stack(
        children: [
          _circle(names[0]),
          Positioned(left: size * 0.55, child: _circle(names[1])),
        ],
      ),
    );
  }
}

/// Section header with an optional `View All →` action.
class LiveSectionTitle extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final Widget? trailing;

  const LiveSectionTitle(
    this.title, {
    super.key,
    this.action,
    this.onAction,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: LiveUi.ink,
                fontWeight: FontWeight.w800,
                fontSize: 17,
              ),
            ),
          ),
          if (trailing != null) trailing!,
          if (action != null)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  children: [
                    Text(
                      action!,
                      style: const TextStyle(
                        color: LiveUi.ink,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.arrow_forward,
                        size: 15, color: LiveUi.ink),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bell toggle used on upcoming match rows — emails when the match goes live.
class MatchAlertButton extends StatelessWidget {
  final LiveMatch match;

  const MatchAlertButton({super.key, required this.match});

  Future<void> _onTap(BuildContext context) async {
    var user = AppState.instance.currentUser;
    if (user == null) {
      final signedIn = await showContinueWithGoogleDialog(context);
      if (!signedIn || !context.mounted) return;
      user = AppState.instance.currentUser;
      if (user == null) return;
    }
    final now = LivePrefs.instance.toggleAlert(match.id);
    await LiveBackend.instance.setMatchEmailAlert(
      matchId: match.id,
      tournamentId: match.tournamentId,
      user: user,
      enabled: now,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          now
              ? 'Please check your email: you will be notified of this match by email '
                  'when ${LiveUi.sideLabel(match.teamA)} vs ${LiveUi.sideLabel(match.teamB)} goes live'
              : 'Match alert turned off',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LivePrefs.instance,
      builder: (context, _) {
        final on = LivePrefs.instance.alerting(match.id);
        return InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _onTap(context),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: on ? LiveUi.cream : Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: on ? LiveUi.cream : LiveUi.line),
            ),
            child: Icon(
              on ? Icons.notifications_active : Icons.notifications_none,
              size: 19,
              color: LiveUi.ink,
            ),
          ),
        );
      },
    );
  }
}
