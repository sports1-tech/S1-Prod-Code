import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../utils/open_match.dart';
import '../utils/share_link.dart';
import '../widgets/app_shell.dart';
import '../widgets/live_ui.dart';
import '../widgets/spectator_notice_overlay.dart';

enum _MatchTab { live, stats, players }

/// Spectator match screen: match photo, score card, games table, point feed,
/// stats, players and the other courts.
class LiveMatchPage extends StatefulWidget {
  final LiveMatch match;
  final Tournament tournament;

  const LiveMatchPage({
    super.key,
    required this.match,
    required this.tournament,
  });

  @override
  State<LiveMatchPage> createState() => _LiveMatchPageState();
}

class _LiveMatchPageState extends State<LiveMatchPage> {
  _MatchTab _tab = _MatchTab.live;
  int _feedCount = 5;

  LiveMatch get m => widget.match;
  Tournament get t => widget.tournament;

  void _back() => AppBackButton.goBack(context, fallback: '/live/${t.id}');

  Future<void> _share() async {
    await Clipboard.setData(ClipboardData(text: ShareLink.match(m.id)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Match link copied')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = LiveUi.isWide(context);
    final others = _otherCourts();
    final header = _Header(
      tournament: t,
      match: m,
      onBack: _back,
      onShare: _share,
      onFullscreen: () => context.push('/match/${m.id}?view=board'),
    );
    final media = _Media(match: m);
    final score = _ScoreCard(match: m);
    final tabs = _tabsBlock();
    final otherCourts = _OtherCourts(
      tournament: t,
      matches: others,
    );

    if (!wide) {
      return SpectatorNoticeHost(
        matches: [m],
        audience: SpectatorNoticeAudience.public,
        child: Scaffold(
          backgroundColor: const Color(0xFFE4E2DC),
          body: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: LiveUi.phoneMax),
                child: ColoredBox(
                  color: LiveUi.page,
                  child: Column(
                    children: [
                      header,
                      Expanded(
                        child: ListView(
                          padding: EdgeInsets.zero,
                          children: [
                            media,
                            score,
                            const SizedBox(height: 4),
                            tabs,
                            const SizedBox(height: 18),
                            otherCourts,
                            const SizedBox(height: 28),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SpectatorNoticeHost(
      matches: [m],
      audience: SpectatorNoticeAudience.public,
      child: Scaffold(
        backgroundColor: LiveUi.page,
        body: SafeArea(
          child: Column(
            children: [
              header,
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 40),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(28, 20, 28, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 6,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(16),
                                      child: ColoredBox(
                                        color: AppColors.surface,
                                        child: Column(
                                          children: [media, score],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 24),
                                  Expanded(
                                    flex: 5,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: AppColors.surface,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: LiveUi.line),
                                      ),
                                      padding:
                                          const EdgeInsets.only(bottom: 12),
                                      child: tabs,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),
                              otherCourts,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<LiveMatch> _otherCourts() {
    final all = AppState.instance
        .matchesFor(t.id)
        .where((x) => x.id != m.id && x.teamA != 'BYE' && x.teamB != 'BYE')
        .toList();
    final live = all.where((x) => x.status == LiveMatchStatus.live).toList()
      ..sort((a, b) => a.court.compareTo(b.court));
    final next = all
        .where((x) =>
            x.status == LiveMatchStatus.upcoming && x.court.trim().isNotEmpty)
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final courts = <String>{for (final x in live) x.court};
    final out = [...live];
    for (final x in next) {
      if (courts.add(x.court)) out.add(x);
    }
    return out;
  }

  Widget _tabsBlock() {
    final feed = _feed(m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: LiveUi.line)),
          ),
          child: Row(
            children: [
              for (final tab in _MatchTab.values)
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _tab = tab),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color:
                                tab == _tab ? LiveUi.ink : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                      child: Text(
                        switch (tab) {
                          _MatchTab.live => 'Live',
                          _MatchTab.stats => 'Stats',
                          _MatchTab.players => 'Players',
                        },
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: tab == _tab ? LiveUi.ink : LiveUi.muted,
                          fontWeight:
                              tab == _tab ? FontWeight.w800 : FontWeight.w500,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: switch (_tab) {
            _MatchTab.live => _liveFeed(feed),
            _MatchTab.stats => _StatsView(match: m),
            _MatchTab.players => _PlayersView(match: m, tournament: t),
          },
        ),
      ],
    );
  }

  Widget _liveFeed(List<_FeedItem> feed) {
    if (feed.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 22),
        child: Text(
          m.status == LiveMatchStatus.upcoming
              ? 'Point-by-point updates start when the umpire begins scoring '
                  '(${LiveUi.startsIn(m.startTime).toLowerCase()}).'
              : 'Point-by-point updates appear here during play.',
          style: TextStyle(color: LiveUi.muted, height: 1.4),
        ),
      );
    }
    final shown = feed.take(_feedCount).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in shown)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: item.highlight ? LiveUi.green : LiveUi.muted,
                      width: 1.5,
                    ),
                    color: item.highlight ? LiveUi.green : null,
                  ),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  width: 46,
                  child: Text(
                    item.score,
                    style: TextStyle(
                      color: LiveUi.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    item.text,
                    style: TextStyle(
                      color: LiveUi.ink,
                      fontSize: 12.5,
                      fontWeight:
                          item.highlight ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  LiveUi.ago(item.at),
                  style: TextStyle(color: LiveUi.muted, fontSize: 11),
                ),
              ],
            ),
          ),
        if (feed.length > _feedCount)
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: OutlinedButton(
              onPressed: () => setState(() => _feedCount += 10),
              style: OutlinedButton.styleFrom(
                foregroundColor: LiveUi.ink,
                side: BorderSide(color: LiveUi.line),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Show more'),
                  SizedBox(width: 4),
                  Icon(Icons.keyboard_arrow_down, size: 18),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------------ feed

class _FeedItem {
  final String score;
  final String text;
  final DateTime at;
  final bool highlight;

  const _FeedItem(this.score, this.text, this.at, {this.highlight = false});
}

String _scorer(LiveMatch m, MatchPointEvent e) {
  final name = e.scorerName?.trim() ?? '';
  if (name.isNotEmpty && !LiveMatch.isPlaceholderSide(name)) return name;
  return LiveUi.sideLabel(e.sideA ? m.teamA : m.teamB);
}

/// Newest first. Every line is derived from the recorded rally log.
List<_FeedItem> _feed(LiveMatch m) {
  final log = m.pointLog;
  final out = <_FeedItem>[];
  var run = 0;
  for (var i = 0; i < log.length; i++) {
    final e = log[i];
    final prev = i > 0 ? log[i - 1] : null;
    run =
        prev != null && prev.gameNumber == e.gameNumber && prev.sideA == e.sideA
            ? run + 1
            : 1;
    final side = LiveUi.sideLabel(e.sideA ? m.teamA : m.teamB);
    final won = e.sideA ? e.scoreA : e.scoreB;
    final lost = e.sideA ? e.scoreB : e.scoreA;
    final score = '${e.scoreA}-${e.scoreB}';
    String text;
    var highlight = false;
    if (m.setWon(e.scoreA, e.scoreB)) {
      text = '$side wins game ${e.gameNumber} $won-$lost';
      highlight = true;
    } else if (e.scoreA == e.scoreB && e.scoreA >= 20) {
      text = 'Deuce at ${e.scoreA}-all';
      highlight = true;
    } else if (won == m.pointsToWin - 1 && lost < won) {
      text = 'Game point for $side';
      highlight = true;
    } else if (won == 11 && lost < 11) {
      text = '$side lead at the interval';
    } else if (e.scoreA == e.scoreB) {
      text = 'Level at ${e.scoreA}-${e.scoreB}';
    } else if (run >= 4) {
      text = '${_scorer(m, e)} on a $run-point run';
    } else {
      text = 'Point to ${_scorer(m, e)}';
    }
    out.add(_FeedItem(score, text, e.at, highlight: highlight));
  }
  return out.reversed.toList();
}

// ------------------------------------------------------------------ header

class _Header extends StatelessWidget {
  final Tournament tournament;
  final LiveMatch match;
  final VoidCallback onBack;
  final VoidCallback onShare;
  final VoidCallback onFullscreen;

  const _Header({
    required this.tournament,
    required this.match,
    required this.onBack,
    required this.onShare,
    required this.onFullscreen,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: LiveUi.dark,
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      child: Row(
        children: [
          IconButton(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_ios_new, size: 20),
            color: Colors.white,
            tooltip: 'Back',
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tournament.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                Text(
                  LiveUi.matchLabel(match),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onShare,
            icon: const Icon(Icons.ios_share, size: 20),
            color: Colors.white,
            tooltip: 'Share match',
          ),
          IconButton(
            onPressed: onFullscreen,
            icon: const Icon(Icons.fullscreen, size: 24),
            color: Colors.white,
            tooltip: 'Full-screen scoreboard',
          ),
        ],
      ),
    );
  }
}

class _Media extends StatelessWidget {
  final LiveMatch match;

  const _Media({required this.match});

  @override
  Widget build(BuildContext context) {
    final m = match;
    return AspectRatio(
      aspectRatio: 16 / 8.2,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(LiveUi.arena, fit: BoxFit.cover),
          Positioned(
            left: 12,
            top: 12,
            child: Row(
              children: [
                switch (m.status) {
                  LiveMatchStatus.live => const LiveBadge(),
                  LiveMatchStatus.finished => const StatusPill(
                      label: 'COMPLETED',
                      background: Colors.white,
                    ),
                  LiveMatchStatus.upcoming => StatusPill(
                      label: LiveUi.startsIn(m.startTime).toUpperCase(),
                      background: Colors.white,
                      foreground: LiveUi.ink,
                    ),
                },
                if (m.court.trim().isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.grid_view,
                            color: Colors.white, size: 12),
                        const SizedBox(width: 4),
                        Text(
                          m.court,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  final LiveMatch match;

  const _ScoreCard({required this.match});

  @override
  Widget build(BuildContext context) {
    final m = match;
    final games = LiveUi.games(m);
    final live = m.status == LiveMatchStatus.live;
    final call = () {
      if (m.playSuspended) return 'Play suspended';
      if (m.timeoutActive) {
        final left = m.timeoutRemainingSeconds;
        final clock = '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}';
        final label =
            m.timeoutLabel.trim().isEmpty ? 'Timeout' : m.timeoutLabel;
        return '$label · $clock';
      }
      if (m.lastSanction.trim().isNotEmpty) {
        return 'Sanction · ${m.lastSanction}';
      }
      if (m.noticeText.trim().isNotEmpty &&
          m.noticeAt != null &&
          DateTime.now().difference(m.noticeAt!) < const Duration(minutes: 3)) {
        return m.noticeText;
      }
      return null;
    }();
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
      child: Column(
        children: [
          if (call != null) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.tint(const Color(0xFFFEF2F2)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Text(
                call,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFB91C1C),
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
          ],
          Row(
            children: [
              Expanded(child: _SideHead(match: m, side: m.teamA)),
              Column(
                children: [
                  Text(
                    '${m.liveSetsA} - ${m.liveSetsB}',
                    style: TextStyle(
                      color: LiveUi.ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 28,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    m.bestOf <= 1 ? 'Single game' : 'Best of ${m.bestOf}',
                    style: TextStyle(color: LiveUi.muted, fontSize: 11),
                  ),
                ],
              ),
              Expanded(
                child: _SideHead(match: m, side: m.teamB, alignEnd: true),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: LiveUi.line),
          const SizedBox(height: 6),
          for (final sideA in [true, false])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 22,
                    child: live && m.serverSideA == sideA
                        ? Icon(Icons.sports_tennis,
                            size: 15, color: LiveUi.ink)
                        : null,
                  ),
                  Expanded(
                    child: Text(
                      LiveUi.sideLabel(sideA ? m.teamA : m.teamB),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: LiveUi.ink,
                        fontWeight:
                            (sideA ? m.sideAWon == true : m.sideAWon == false)
                                ? FontWeight.w800
                                : FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  for (var i = 0; i < games.length; i++)
                    _GameCell(
                      value: sideA ? games[i].$1 : games[i].$2,
                      current: live && i == games.length - 1,
                    ),
                  if (games.isEmpty) const _GameCell(value: 0, current: false),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _GameCell extends StatelessWidget {
  final int value;
  final bool current;

  const _GameCell({required this.value, required this.current});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 34,
      margin: const EdgeInsets.only(left: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: current ? LiveUi.green : LiveUi.page,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$value',
        style: TextStyle(
          color: current ? Colors.white : LiveUi.ink,
          fontWeight: FontWeight.w800,
          fontSize: 15,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _SideHead extends StatelessWidget {
  final LiveMatch match;
  final String side;
  final bool alignEnd;

  const _SideHead({
    required this.match,
    required this.side,
    this.alignEnd = false,
  });

  @override
  Widget build(BuildContext context) {
    final note = LiveUi.sideNote(match, side);
    final text = Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          LiveUi.sideLabel(side),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: alignEnd ? TextAlign.right : TextAlign.left,
          style: TextStyle(
            color: LiveUi.ink,
            fontWeight: FontWeight.w800,
            fontSize: 13.5,
          ),
        ),
        if (note != null)
          Text(note, style: TextStyle(color: LiveUi.muted, fontSize: 11)),
      ],
    );
    final avatar = SideAvatar(side: side, size: 38);
    return Row(
      mainAxisAlignment:
          alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: alignEnd
          ? [Flexible(child: text), const SizedBox(width: 8), avatar]
          : [avatar, const SizedBox(width: 8), Flexible(child: text)],
    );
  }
}

// ------------------------------------------------------------------ tabs

class _StatsView extends StatelessWidget {
  final LiveMatch match;

  const _StatsView({required this.match});

  @override
  Widget build(BuildContext context) {
    final m = match;
    final log = m.pointLog;
    int pointsA;
    int pointsB;
    if (log.isNotEmpty) {
      pointsA = log.where((e) => e.sideA).length;
      pointsB = log.length - pointsA;
    } else {
      final games = LiveUi.games(m);
      pointsA = games.fold(0, (s, g) => s + g.$1);
      pointsB = games.fold(0, (s, g) => s + g.$2);
    }
    var runA = 0, runB = 0, cur = 0, leadA = 0, leadB = 0;
    for (var i = 0; i < log.length; i++) {
      final e = log[i];
      final prev = i > 0 ? log[i - 1] : null;
      cur = prev != null &&
              prev.gameNumber == e.gameNumber &&
              prev.sideA == e.sideA
          ? cur + 1
          : 1;
      if (e.sideA) {
        runA = math.max(runA, cur);
      } else {
        runB = math.max(runB, cur);
      }
      leadA = math.max(leadA, e.scoreA - e.scoreB);
      leadB = math.max(leadB, e.scoreB - e.scoreA);
    }
    final start = m.playedStartedAt;
    final end = m.playedEndedAt ?? DateTime.now().toUtc();
    final minutes =
        start == null ? null : end.toUtc().difference(start.toUtc()).inMinutes;

    final rows = <(String, int, int)>[
      ('Games won', m.liveSetsA, m.liveSetsB),
      ('Total points', pointsA, pointsB),
      if (log.isNotEmpty) ('Longest run', runA, runB),
      if (log.isNotEmpty) ('Biggest lead', leadA, leadB),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  LiveUi.sideLabel(m.teamA),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Expanded(
                child: Text(
                  LiveUi.sideLabel(m.teamB),
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final r in rows) _CompareBar(label: r.$1, a: r.$2, b: r.$3),
          if (minutes != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(Icons.timer_outlined,
                      size: 16, color: LiveUi.muted),
                  const SizedBox(width: 6),
                  Text(
                    'Match time ${minutes < 1 ? '<1' : minutes} min',
                    style: TextStyle(color: LiveUi.muted, fontSize: 12.5),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CompareBar extends StatelessWidget {
  final String label;
  final int a;
  final int b;

  const _CompareBar({required this.label, required this.a, required this.b});

  @override
  Widget build(BuildContext context) {
    final total = a + b;
    final share = total == 0 ? 0.5 : a / total;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        children: [
          Row(
            children: [
              Text('$a', style: const TextStyle(fontWeight: FontWeight.w800)),
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: LiveUi.muted, fontSize: 12),
                ),
              ),
              Text('$b', style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 6,
              child: Row(
                children: [
                  Expanded(
                    flex: math.max(1, (share * 1000).round()),
                    child: const ColoredBox(color: LiveUi.green),
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    flex: math.max(1, ((1 - share) * 1000).round()),
                    child: const ColoredBox(color: LiveUi.cream),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayersView extends StatelessWidget {
  final LiveMatch match;
  final Tournament tournament;

  const _PlayersView({required this.match, required this.tournament});

  @override
  Widget build(BuildContext context) {
    final m = match;
    Widget side(String label, String team) {
      final names = LiveMatch.displayNamesOnSide(team);
      final note = LiveUi.sideNote(m, team);
      return Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: LiveUi.page,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            SideAvatar(side: team, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style:
                          TextStyle(color: LiveUi.muted, fontSize: 11)),
                  if (names.isEmpty)
                    const Text('To be decided',
                        style: TextStyle(fontWeight: FontWeight.w700))
                  else
                    for (final n in names)
                      Text(n,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 14)),
                  if (note != null)
                    Text(note,
                        style: TextStyle(
                            color: LiveUi.muted, fontSize: 11.5)),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final umpire = m.umpireName?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          side('Side A', m.teamA),
          side('Side B', m.teamB),
          const SizedBox(height: 4),
          _info(Icons.category_outlined, m.category.label),
          if (m.round.trim().isNotEmpty) _info(Icons.flag_outlined, m.round),
          if (m.court.trim().isNotEmpty) _info(Icons.grid_view, m.court),
          if (umpire.isNotEmpty) _info(Icons.sports, 'Umpire $umpire'),
        ],
      ),
    );
  }

  Widget _info(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(icon, size: 16, color: LiveUi.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text, style: TextStyle(color: LiveUi.ink)),
            ),
          ],
        ),
      );
}

class _OtherCourts extends StatelessWidget {
  final Tournament tournament;
  final List<LiveMatch> matches;

  const _OtherCourts({required this.tournament, required this.matches});

  static String _short(LiveMatch m) {
    final round = m.round.toLowerCase();
    String r;
    if (round.contains('semi')) {
      r = 'SF';
    } else if (round.contains('quarter')) {
      r = 'QF';
    } else if (round == 'final' || round.endsWith(' final')) {
      r = 'F';
    } else if (round.contains('round of')) {
      r = 'R${round.replaceAll(RegExp(r'[^0-9]'), '')}';
    } else {
      r = m.round.isEmpty ? '' : m.round.split(' ').first;
    }
    return r.isEmpty ? m.category.shortLabel : '${m.category.shortLabel} - $r';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiveSectionTitle(
            'On Other Courts',
            action: 'View All Courts',
            onAction: () => context.push('/live/${tournament.id}?tab=courts'),
          ),
          if (matches.isEmpty)
            Text(
              'No other match is on court right now.',
              style: TextStyle(color: LiveUi.muted),
            )
          else
            SizedBox(
              height: 104,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: matches.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) {
                  final x = matches[i];
                  final live = x.status == LiveMatchStatus.live;
                  return Material(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => openMatchScoreboard(context, x.id),
                      child: Container(
                        width: 150,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: LiveUi.line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  x.court,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  _short(x),
                                  style: TextStyle(
                                    color: LiveUi.muted,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (live) ...[
                                  const SizedBox(width: 4),
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF22A15B),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const Spacer(),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        LiveUi.sideLabel(x.teamA),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      Text(
                                        LiveUi.sideLabel(x.teamB),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(Icons.chevron_right,
                                    size: 18, color: LiveUi.muted),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
