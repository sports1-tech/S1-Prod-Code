import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/fullscreen.dart';
import '../widgets/brand_logo.dart';
import '../widgets/spectator_notice_overlay.dart';

const _bg = Color(0xFF0B1220);
const _panel = Color(0xFF111A2E);
const _panelBorder = Color(0xFF1F2A44);
const _dim = Color(0xFF8A97B2);

/// Big-screen board for venue TVs: every live court, what's up next and
/// recent results on one fixed screen.
class SpectatorScreenPage extends StatefulWidget {
  /// Limit the board to one tournament; `null` shows every live tournament.
  final String? tournamentId;

  const SpectatorScreenPage({super.key, this.tournamentId});

  @override
  State<SpectatorScreenPage> createState() => _SpectatorScreenPageState();
}

class _SpectatorScreenPageState extends State<SpectatorScreenPage> {
  late final Timer _clock;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  void _exit() {
    if (isFullscreen) toggleFullscreen();
    final tid = widget.tournamentId;
    context.go(tid == null ? '/organizer' : '/organizer/manage/$tid');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: ListenableBuilder(
        listenable: AppState.instance,
        builder: (context, _) {
          final state = AppState.instance;
          final single = widget.tournamentId == null
              ? null
              : state.tournamentById(widget.tournamentId!);
          final scope = single != null
              ? [single]
              : state.tournaments
                  .where(
                      (t) => !t.isFriendly && t.status == TournamentStatus.live)
                  .toList();
          final ids = {for (final t in scope) t.id};
          final names = {for (final t in scope) t.id: t.name};
          final inScope =
              state.matches.where((m) => ids.contains(m.tournamentId)).toList();

          final live = inScope
              .where((m) => m.status == LiveMatchStatus.live)
              .toList()
            ..sort((a, b) => a.court.compareTo(b.court));
          final upNext = inScope
              .where((m) =>
                  m.status == LiveMatchStatus.upcoming && m.hasDecidedSides)
              .toList()
            ..sort((a, b) {
              final byTime = a.startTime.compareTo(b.startTime);
              return byTime != 0
                  ? byTime
                  : a.fixtureOrder.compareTo(b.fixtureOrder);
            });
          final finished = inScope
              .where((m) => m.status == LiveMatchStatus.finished)
              .toList()
            ..sort((a, b) => (b.playedEndedAt ?? b.startTime)
                .compareTo(a.playedEndedAt ?? a.startTime));

          final title = single?.name ??
              (scope.length == 1 ? scope.first.name : 'Live tournaments');
          final showTournament = scope.length > 1;

          return SpectatorNoticeHost(
            matches: inScope,
            audience: SpectatorNoticeAudience.staff,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    _TopBar(
                      title: title,
                      subtitle: single?.location ??
                          '${scope.length} tournament${scope.length == 1 ? '' : 's'} live',
                      live: live.length,
                      upNext: upNext.length,
                      done: finished.length,
                      now: _now,
                      onExit: _exit,
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            flex: 3,
                            child: live.isEmpty
                                ? const _NoLiveMatches()
                                : _CourtGrid(
                                    matches: live,
                                    tournamentNames:
                                        showTournament ? names : const {},
                                  ),
                          ),
                          const SizedBox(width: 16),
                          SizedBox(
                            width: 360,
                            child: _SidePanel(
                              upNext: upNext.take(8).toList(),
                              results: finished.take(5).toList(),
                              tournamentNames:
                                  showTournament ? names : const {},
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
        },
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final String title;
  final String subtitle;
  final int live;
  final int upNext;
  final int done;
  final DateTime now;
  final VoidCallback onExit;

  const _TopBar({
    required this.title,
    required this.subtitle,
    required this.live,
    required this.upNext,
    required this.done,
    required this.now,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const BrandLogo(onDark: true, height: 30),
        const SizedBox(width: 20),
        Container(width: 1, height: 36, color: _panelBorder),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _dim, fontSize: 14),
              ),
            ],
          ),
        ),
        _TopStat(label: 'LIVE', value: live, color: AppColors.live),
        _TopStat(label: 'UP NEXT', value: upNext, color: AppColors.lime),
        _TopStat(label: 'COMPLETED', value: done, color: _dim),
        const SizedBox(width: 12),
        Text(
          Fmt.time12(now),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 12),
        IconButton(
          tooltip: 'Full screen',
          onPressed: toggleFullscreen,
          icon: const Icon(Icons.fullscreen, color: Colors.white70),
        ),
        IconButton(
          tooltip: 'Exit spectator screen',
          onPressed: onExit,
          icon: const Icon(Icons.close, color: Colors.white70),
        ),
      ],
    );
  }
}

class _TopStat extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _TopStat(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: [
          Text(
            '$value',
            style: TextStyle(
              color: color,
              fontSize: 24,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              color: _dim,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }
}

class _CourtGrid extends StatelessWidget {
  final List<LiveMatch> matches;
  final Map<String, String> tournamentNames;

  const _CourtGrid({required this.matches, required this.tournamentNames});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final n = matches.length;
        final cols = n == 1 ? 1 : (n <= 4 ? 2 : 3);
        final rows = (n / cols).ceil().clamp(1, 3);
        const gap = 14.0;
        final tileW = (constraints.maxWidth - gap * (cols - 1)) / cols;
        final tileH = (constraints.maxHeight - gap * (rows - 1)) / rows;
        return GridView.builder(
          physics: n > cols * 3
              ? const ClampingScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: gap,
            crossAxisSpacing: gap,
            childAspectRatio: tileW / tileH,
          ),
          itemCount: n,
          itemBuilder: (_, i) => _CourtTile(
            match: matches[i],
            tournamentName: tournamentNames[matches[i].tournamentId],
          ),
        );
      },
    );
  }
}

class _CourtTile extends StatelessWidget {
  final LiveMatch match;
  final String? tournamentName;

  const _CourtTile({required this.match, this.tournamentName});

  String? get _callout {
    final m = match;
    if (m.currentGameComplete) return null;
    final aPoint = m.setWon(m.scoreA + 1, m.scoreB);
    final bPoint = m.setWon(m.scoreA, m.scoreB + 1);
    if (aPoint || bPoint) {
      final matchPoint = (aPoint && m.gamesA + 1 >= m.gamesToWin) ||
          (bPoint && m.gamesB + 1 >= m.gamesToWin);
      return matchPoint ? 'MATCH POINT' : 'GAME POINT';
    }
    if (m.deuceEnabled &&
        m.scoreA == m.scoreB &&
        m.scoreA >= m.pointsToWin - 1) {
      return 'DEUCE';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final m = match;
    final callout = _callout;
    final header = [
      if (m.court.trim().isNotEmpty) m.court.trim(),
      m.category.shortLabel,
      if (m.round.trim().isNotEmpty) m.round.trim(),
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: callout == 'MATCH POINT'
              ? AppColors.live.withValues(alpha: 0.7)
              : _panelBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.live,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  header,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (callout != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (callout == 'MATCH POINT'
                            ? AppColors.live
                            : AppColors.orange)
                        .withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    callout,
                    style: TextStyle(
                      color: callout == 'MATCH POINT'
                          ? AppColors.live
                          : AppColors.orange,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
            ],
          ),
          if (tournamentName != null) ...[
            const SizedBox(height: 4),
            Text(
              tournamentName!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _dim, fontSize: 13),
            ),
          ],
          if (m.playSuspended ||
              m.timeoutActive ||
              m.lastSanction.trim().isNotEmpty ||
              (m.noticeText.trim().isNotEmpty &&
                  m.noticeAt != null &&
                  DateTime.now().difference(m.noticeAt!) <
                      const Duration(minutes: 3))) ...[
            const SizedBox(height: 10),
            _UmpireStatusBar(match: m),
          ],
          const Spacer(),
          _SideRow(
            name: m.teamA,
            serving: m.serverSideA,
            games: m.periods.map((p) => p.$1).toList(),
            gamesOpp: m.periods.map((p) => p.$2).toList(),
            score: m.scoreA,
            leading: m.scoreA > m.scoreB,
          ),
          const SizedBox(height: 10),
          Container(height: 1, color: _panelBorder),
          const SizedBox(height: 10),
          _SideRow(
            name: m.teamB,
            serving: !m.serverSideA,
            games: m.periods.map((p) => p.$2).toList(),
            gamesOpp: m.periods.map((p) => p.$1).toList(),
            score: m.scoreB,
            leading: m.scoreB > m.scoreA,
          ),
          const Spacer(),
          Text(
            'Game ${m.currentSetNumber} of ${m.bestOf}',
            style: const TextStyle(color: _dim, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _UmpireStatusBar extends StatelessWidget {
  final LiveMatch match;

  const _UmpireStatusBar({required this.match});

  @override
  Widget build(BuildContext context) {
    final injury = !match.playSuspended && match.timeoutActive;
    final remaining = match.timeoutRemainingSeconds;
    final clock =
        '${remaining ~/ 60}:${(remaining % 60).toString().padLeft(2, '0')}';
    final String label;
    final Color color;
    if (match.playSuspended) {
      label = 'PLAY SUSPENDED';
      color = const Color(0xFFF87171);
    } else if (injury) {
      label =
          '${match.timeoutLabel.isEmpty ? 'TIMEOUT' : match.timeoutLabel.toUpperCase()}  $clock';
      color = const Color(0xFFFB7185);
    } else if (match.lastSanction.trim().isNotEmpty) {
      label = 'SANCTION  ·  ${match.lastSanction.toUpperCase()}';
      color = const Color(0xFF7DD3FC);
    } else if (match.noticeText.trim().isNotEmpty &&
        match.noticeAt != null &&
        DateTime.now().difference(match.noticeAt!) <
            const Duration(minutes: 3)) {
      label = match.noticeText.toUpperCase();
      color = const Color(0xFFFBBF24);
    } else {
      label = 'UMPIRE CALL';
      color = const Color(0xFFF87171);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w900,
          fontSize: 16,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _SideRow extends StatelessWidget {
  final String name;
  final bool serving;
  final List<int> games;
  final List<int> gamesOpp;
  final int score;
  final bool leading;

  const _SideRow({
    required this.name,
    required this.serving,
    required this.games,
    required this.gamesOpp,
    required this.score,
    required this.leading,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: Row(
        children: [
          SizedBox(
            width: 14,
            child: serving
                ? Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: AppColors.lime,
                      shape: BoxShape.circle,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          for (var i = 0; i < games.length; i++)
            SizedBox(
              width: 36,
              child: Text(
                '${games[i]}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: games[i] > gamesOpp[i] ? Colors.white : _dim,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          const SizedBox(width: 10),
          SizedBox(
            width: 82,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                '$score',
                style: TextStyle(
                  color: leading ? AppColors.lime : Colors.white,
                  fontSize: 52,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoLiveMatches extends StatelessWidget {
  const _NoLiveMatches();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _panelBorder),
      ),
      alignment: Alignment.center,
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.sports_tennis, color: _dim, size: 56),
          SizedBox(height: 14),
          Text(
            'No matches on court right now',
            style: TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Scores appear here the moment an umpire starts a match.',
            style: TextStyle(color: _dim, fontSize: 16),
          ),
        ],
      ),
    );
  }
}

class _SidePanel extends StatelessWidget {
  final List<LiveMatch> upNext;
  final List<LiveMatch> results;
  final Map<String, String> tournamentNames;

  const _SidePanel({
    required this.upNext,
    required this.results,
    required this.tournamentNames,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _panelBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PanelTitle('UP NEXT'),
          const SizedBox(height: 10),
          Expanded(
            flex: 3,
            child: upNext.isEmpty
                ? const Text(
                    'No matches scheduled yet.',
                    style: TextStyle(color: _dim, fontSize: 15),
                  )
                : ListView(
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      for (final m in upNext)
                        _ListMatch(
                          top: [
                            Fmt.time12(m.startTime),
                            if (m.court.trim().isNotEmpty) m.court.trim(),
                            m.category.shortLabel,
                            if (tournamentNames[m.tournamentId] != null)
                              tournamentNames[m.tournamentId]!,
                          ].join(' · '),
                          a: m.teamA,
                          b: m.teamB,
                        ),
                    ],
                  ),
          ),
          if (results.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(height: 1, color: _panelBorder),
            const SizedBox(height: 14),
            const _PanelTitle('RECENT RESULTS'),
            const SizedBox(height: 10),
            Expanded(
              flex: 2,
              child: ListView(
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (final m in results)
                    _ListMatch(
                      top: [
                        m.category.shortLabel,
                        if (m.round.trim().isNotEmpty) m.round.trim(),
                      ].join(' · '),
                      a: m.sideAWon == false ? m.teamB : m.teamA,
                      b: m.sideAWon == false ? m.teamA : m.teamB,
                      result: m.periods
                          .map((p) => m.sideAWon == false
                              ? '${p.$2}-${p.$1}'
                              : '${p.$1}-${p.$2}')
                          .join(', '),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PanelTitle extends StatelessWidget {
  final String text;

  const _PanelTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        color: AppColors.lime,
        fontSize: 13,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.4,
      ),
    );
  }
}

class _ListMatch extends StatelessWidget {
  final String top;
  final String a;
  final String b;
  final String? result;

  const _ListMatch({
    required this.top,
    required this.a,
    required this.b,
    this.result,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            top,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _dim, fontSize: 12.5),
          ),
          const SizedBox(height: 3),
          Text(
            result == null ? '$a  vs  $b' : '$a  def.  $b',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (result != null && result!.isNotEmpty)
            Text(
              result!,
              style: TextStyle(
                color: AppColors.lime,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }
}
