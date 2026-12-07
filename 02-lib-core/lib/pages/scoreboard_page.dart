import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../utils/share_link.dart';
import '../widgets/app_shell.dart';
import '../widgets/badminton_umpire_scoreboard.dart';
import '../widgets/cricket_umpire_scoreboard.dart';
import '../widgets/match_play_timer.dart';
import '../widgets/match_scoring_rules_dialog.dart';
import '../widgets/spectator_notice_overlay.dart';
import 'live_match_page.dart';

/// Full-screen courtside scoreboard — thumb-first scoring for organizers,
/// clean spectator view for everyone else.
class ScoreboardPage extends StatefulWidget {
  final String matchId;

  const ScoreboardPage({super.key, required this.matchId});

  @override
  State<ScoreboardPage> createState() => _ScoreboardPageState();
}

class _ScoreboardPageState extends State<ScoreboardPage> {
  /// When true, hide the finished-match summary so the board is visible.
  bool _summaryDismissed = false;

  @override
  void didUpdateWidget(covariant ScoreboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.matchId != widget.matchId) {
      _summaryDismissed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Always resolve from the route so go_router param changes never leave a
    // stale matchId on a reused page element.
    final routeId = GoRouterState.of(context).pathParameters['mid'];
    final resolvedId =
        (routeId != null && routeId.isNotEmpty) ? routeId : widget.matchId;

    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final state = AppState.instance;
        final m = state.matchById(resolvedId);
        final t = m == null ? null : state.tournamentById(m.tournamentId);
        if (m == null || t == null) {
          return Scaffold(
            backgroundColor: const Color(0xFF0B1220),
            body: Center(
              child: TextButton(
                onPressed: () => context.go('/live'),
                child: const Text(
                  'Match not found — back to Live Tournaments',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            ),
          );
        }

        final user = state.currentUser;
        final isOrganizer = user != null && t.organizerId == user.id;
        final boardView =
            GoRouterState.of(context).uri.queryParameters['view'] == 'board';
        if (t.isCricket || m.isCricketMatch) {
          return Scaffold(
            backgroundColor: const Color(0xFF0B1220),
            body: CricketUmpireScoreboard(
              matchId: m.id,
              canScore: isOrganizer,
              onBack: () => AppBackButton.goBack(
                context,
                fallback: '/tournament/${t.id}',
              ),
            ),
          );
        }
        if (!isOrganizer && !boardView) {
          return LiveMatchPage(match: m, tournament: t);
        }
        final setComplete =
            m.status == LiveMatchStatus.live && m.currentGameComplete;
        final matchCompletePending = setComplete && m.wouldWinMatchOnClose;
        final setCompletePending = setComplete && !m.wouldWinMatchOnClose;
        final canScore =
            isOrganizer && m.status == LiveMatchStatus.live && !setComplete;
        final canStart = isOrganizer && m.canStartPlay;
        final live = m.status == LiveMatchStatus.live;
        final finished = m.status == LiveMatchStatus.finished;
        final showFinishedSummary = finished && !_summaryDismissed;

        final board = Scaffold(
          backgroundColor: const Color(0xFF07090C),
          body: Stack(
            children: [
              BadmintonUmpireScoreboard(
                match: m,
                tournament: t,
                canScore: canScore,
                live: live,
                isSpectator: !isOrganizer,
                onBack: () => AppBackButton.goBack(
                  context,
                  fallback: '/tournament/${t.id}',
                ),
                onShare: () => _share(context, m.id),
                onUndo: (canScore || setComplete) && state.canUndoPoint(m.id)
                    ? () => state.undoPoint(m.id)
                    : null,
                onPointA: () => state.addPoint(m.id, toA: true),
                onPointB: () => state.addPoint(m.id, toA: false),
                onEndGame: canScore ? () => state.closePeriod(m.id) : null,
                onToggleServe: canScore
                    ? () {
                        final err = state.toggleServe(m.id);
                        if (err != null && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(err),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      }
                    : null,
                onChangeSides: isOrganizer &&
                        m.status != LiveMatchStatus.finished &&
                        m.hasDecidedSides
                    ? () {
                        final err = state.swapCourtSides(m.id);
                        if (err != null && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(err),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      }
                    : null,
                onStartMatch: canStart
                    ? () async {
                        final rules = await showMatchScoringStartDialog(
                          context,
                          match: m,
                        );
                        if (rules == null || !context.mounted) return;
                        state.startMatch(
                          m.id,
                          bestOf: rules.bestOf,
                          pointsToWin: rules.pointsToWin,
                          deuceEnabled: rules.deuceEnabled,
                          deuceCap: rules.deuceCap,
                          deuceDecidingPoint: rules.deuceCap,
                          servingPlayerA: rules.servingPlayerA,
                          receivingPlayerB: rules.receivingPlayerB,
                          serverSideA: rules.serverSideA,
                        );
                      }
                    : null,
              ),
              if (finished && _summaryDismissed)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 24,
                  child: Center(
                    child: TextButton(
                      onPressed: () =>
                          setState(() => _summaryDismissed = false),
                      child: const Text(
                        'Show match summary',
                        style: TextStyle(
                          color: Color(0xFF4ADE80),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              if (setCompletePending)
                _SetCompleteOverlay(
                  match: m,
                  setNumber: m.periods.length + 1,
                  canAct: isOrganizer,
                  onUndo: state.canUndoPoint(m.id)
                      ? () => state.undoPoint(m.id)
                      : null,
                  onNextSet: () => state.closePeriod(m.id),
                ),
              if (matchCompletePending)
                _MatchCompleteOverlay(
                  match: m,
                  historyMode: false,
                  canAct: isOrganizer,
                  onUndo: state.canUndoPoint(m.id)
                      ? () => state.undoPoint(m.id)
                      : null,
                  onFinish: () => state.closePeriod(m.id),
                  onClose: null,
                ),
              if (showFinishedSummary)
                _MatchCompleteOverlay(
                  match: m,
                  historyMode: true,
                  canAct: false,
                  onUndo: null,
                  onFinish: null,
                  onClose: () => setState(() => _summaryDismissed = true),
                ),
            ],
          ),
        );
        return SpectatorNoticeHost(
          matches: [m],
          audience: isOrganizer
              ? SpectatorNoticeAudience.staff
              : SpectatorNoticeAudience.public,
          child: board,
        );
      },
    );
  }

  static Future<void> _share(BuildContext context, String matchId) async {
    final url = ShareLink.match(matchId);
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Match link copied — open it in another tab to follow live',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

class _SetCompleteOverlay extends StatelessWidget {
  final LiveMatch match;
  final int setNumber;
  final bool canAct;
  final VoidCallback? onUndo;
  final VoidCallback onNextSet;

  const _SetCompleteOverlay({
    required this.match,
    required this.setNumber,
    required this.canAct,
    required this.onUndo,
    required this.onNextSet,
  });

  @override
  Widget build(BuildContext context) {
    final m = match;
    final aWon = m.scoreA > m.scoreB;
    final winner = aWon ? m.teamA : m.teamB;

    return _ModalScrim(
      child: _ModalCard(
        children: [
          const _TrophyCircle(color: Color(0xFF2563EB)),
          const SizedBox(height: 14),
          Text(
            'Set $setNumber Complete!',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 24,
            ),
          ),
          const SizedBox(height: 18),
          _SetScoreLines(
            teamA: m.teamA,
            teamB: m.teamB,
            scoreA: m.scoreA,
            scoreB: m.scoreB,
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF14532D).withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFF4ADE80).withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              '🏆  $winner wins Set $setNumber',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF4ADE80),
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
          if (canAct) ...[
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: _ModalButton(
                    label: 'Undo',
                    filled: false,
                    onPressed: onUndo,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: _ModalButton(
                    label: 'Next Set →',
                    filled: true,
                    color: const Color(0xFF2563EB),
                    onPressed: onNextSet,
                  ),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 16),
            const Text(
              'Waiting for organizer to start the next set…',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}

class _MatchCompleteOverlay extends StatelessWidget {
  final LiveMatch match;
  final bool historyMode;
  final bool canAct;
  final VoidCallback? onUndo;
  final VoidCallback? onFinish;
  final VoidCallback? onClose;

  const _MatchCompleteOverlay({
    required this.match,
    this.historyMode = false,
    required this.canAct,
    required this.onUndo,
    required this.onFinish,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final m = match;
    late final String winner;
    final setRows = <(int, int, int)>[];

    if (m.status == LiveMatchStatus.finished || historyMode) {
      winner = m.sideAWon == true
          ? m.teamA
          : (m.sideAWon == false
              ? m.teamB
              : (m.gamesA >= m.gamesB ? m.teamA : m.teamB));
      for (var i = 0; i < m.periods.length; i++) {
        setRows.add((i + 1, m.periods[i].$1, m.periods[i].$2));
      }
      if (setRows.isEmpty && (m.scoreA > 0 || m.scoreB > 0)) {
        setRows.add((1, m.scoreA, m.scoreB));
      }
    } else {
      final aWonSet = m.scoreA > m.scoreB;
      final gamesA = m.gamesA + (aWonSet ? 1 : 0);
      final gamesB = m.gamesB + (aWonSet ? 0 : 1);
      winner = gamesA > gamesB ? m.teamA : m.teamB;
      for (var i = 0; i < m.periods.length; i++) {
        setRows.add((i + 1, m.periods[i].$1, m.periods[i].$2));
      }
      setRows.add((m.periods.length + 1, m.scoreA, m.scoreB));
    }

    return _ModalScrim(
      onDismiss: historyMode ? onClose : null,
      child: _ModalCard(
        children: [
          const _TrophyCircle(color: Color(0xFF22C55E)),
          const SizedBox(height: 14),
          Text(
            'Match Complete!',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 24,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Winner: $winner',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white60,
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
          ),
          if (m.playedStartedAt != null) ...[
            const SizedBox(height: 10),
            MatchPlayTimerText(
              match: m,
              showSets: true,
              emphasizeTotal: true,
              textAlign: TextAlign.center,
              color: Colors.white54,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              totalStyle: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
              setStyle: const TextStyle(
                color: Colors.white54,
                fontSize: 11,
              ),
            ),
          ],
          if (m.gamesA + m.gamesB > 0) ...[
            const SizedBox(height: 4),
            Text(
              'Games ${m.gamesA}–${m.gamesB}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white38,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(14),
            ),
            child: setRows.isEmpty
                ? const Text(
                    'No set scores recorded',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white54),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < setRows.length; i++) ...[
                        _MatchSetRow(
                          setNumber: setRows[i].$1,
                          scoreA: setRows[i].$2,
                          scoreB: setRows[i].$3,
                        ),
                        if (i < setRows.length - 1) const SizedBox(height: 8),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: 22),
          if (historyMode)
            SizedBox(
              width: double.infinity,
              child: _ModalButton(
                label: 'Done',
                filled: true,
                color: const Color(0xFF22C55E),
                icon: Icons.check,
                onPressed: onClose ??
                    () {
                      if (context.canPop()) context.pop();
                    },
              ),
            )
          else if (canAct)
            Row(
              children: [
                Expanded(
                  child: _ModalButton(
                    label: 'Undo',
                    filled: false,
                    onPressed: onUndo,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: _ModalButton(
                    label: 'Finish Match',
                    filled: true,
                    color: const Color(0xFF22C55E),
                    icon: Icons.check,
                    onPressed: onFinish,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _MatchSetRow extends StatelessWidget {
  final int setNumber;
  final int scoreA;
  final int scoreB;

  const _MatchSetRow({
    required this.setNumber,
    required this.scoreA,
    required this.scoreB,
  });

  @override
  Widget build(BuildContext context) {
    final aWins = scoreA > scoreB;
    return Row(
      children: [
        SizedBox(
          width: 52,
          child: Text(
            'Set $setNumber',
            style: const TextStyle(
              color: Colors.white54,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
        Expanded(
          child: Text(
            '$scoreA',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: aWins ? const Color(0xFF4ADE80) : Colors.white70,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ),
        const Text(
          '–',
          style: TextStyle(color: Colors.white38, fontWeight: FontWeight.w700),
        ),
        Expanded(
          child: Text(
            '$scoreB',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: !aWins ? const Color(0xFF4ADE80) : Colors.white70,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ),
      ],
    );
  }
}

class _SetScoreLines extends StatelessWidget {
  final String teamA;
  final String teamB;
  final int scoreA;
  final int scoreB;

  const _SetScoreLines({
    required this.teamA,
    required this.teamB,
    required this.scoreA,
    required this.scoreB,
  });

  @override
  Widget build(BuildContext context) {
    final aWins = scoreA > scoreB;
    return Column(
      children: [
        _PlayerScoreLine(
          name: LiveMatch.displayNamesOnSide(teamA).join('\n'),
          score: scoreA,
          highlight: aWins,
        ),
        const Divider(color: Colors.white12, height: 20),
        _PlayerScoreLine(
          name: LiveMatch.displayNamesOnSide(teamB).join('\n'),
          score: scoreB,
          highlight: !aWins,
        ),
      ],
    );
  }
}

class _PlayerScoreLine extends StatelessWidget {
  final String name;
  final int score;
  final bool highlight;

  const _PlayerScoreLine({
    required this.name,
    required this.score,
    required this.highlight,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: highlight ? Colors.white : Colors.white54,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
        ),
        Text(
          '$score',
          style: TextStyle(
            color: highlight ? const Color(0xFF4ADE80) : Colors.white54,
            fontWeight: FontWeight.w900,
            fontSize: 22,
          ),
        ),
      ],
    );
  }
}

class _TrophyCircle extends StatelessWidget {
  final Color color;

  const _TrophyCircle({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Icon(Icons.emoji_events, color: color, size: 28),
    );
  }
}

class _ModalScrim extends StatelessWidget {
  final Widget child;
  final VoidCallback? onDismiss;

  const _ModalScrim({required this.child, this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onDismiss,
        child: ColoredBox(
          color: Colors.black.withValues(alpha: 0.62),
          child: Center(
            child: GestureDetector(
              onTap: () {}, // keep taps on the card from dismissing
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModalCard extends StatelessWidget {
  final List<Widget> children;

  const _ModalCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
        decoration: BoxDecoration(
          color: const Color(0xFF152238),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    );
  }
}

class _ModalButton extends StatelessWidget {
  final String label;
  final bool filled;
  final Color color;
  final IconData? icon;
  final VoidCallback? onPressed;

  const _ModalButton({
    required this.label,
    required this.filled,
    this.color = const Color(0xFF2563EB),
    this.icon,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    if (!filled) {
      return OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white24,
          side: const BorderSide(color: Colors.white24),
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
      );
    }
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18),
            const SizedBox(width: 8),
          ],
          Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
