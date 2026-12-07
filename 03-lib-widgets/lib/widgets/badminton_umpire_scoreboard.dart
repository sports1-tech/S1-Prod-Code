import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../utils/bwf_score_announcement.dart';
import '../utils/bwf_serve.dart';
import '../utils/scoring_sound.dart';
import '../widgets/match_play_timer.dart';
import 'badminton_court_board.dart';
import 'live_ui.dart';
import 'umpire_actions_panel.dart';

/// Mobile-first umpire scoreboard — portrait court, steppers, compact actions.
class BadmintonUmpireScoreboard extends StatefulWidget {
  final LiveMatch match;
  final Tournament? tournament;
  final bool canScore;
  final bool live;
  final VoidCallback onBack;
  final VoidCallback onShare;
  final VoidCallback? onUndo;
  final VoidCallback onPointA;
  final VoidCallback onPointB;
  final VoidCallback? onEndGame;
  final VoidCallback? onStartMatch;
  final VoidCallback? onChangeSides;
  final VoidCallback? onToggleServe;
  final bool isSpectator;

  const BadmintonUmpireScoreboard({
    super.key,
    required this.match,
    this.tournament,
    required this.canScore,
    required this.live,
    required this.onBack,
    required this.onShare,
    this.onUndo,
    required this.onPointA,
    required this.onPointB,
    this.onEndGame,
    this.onStartMatch,
    this.onChangeSides,
    this.onToggleServe,
    this.isSpectator = false,
  });

  static const bg = Color(0xFF07090C);
  static const card = Color(0xFF12161C);
  static const blue = Color(0xFF2563EB);
  static const pink = Color(0xFFE11D8A);

  @override
  State<BadmintonUmpireScoreboard> createState() =>
      _BadmintonUmpireScoreboardState();
}

class _BadmintonUmpireScoreboardState extends State<BadmintonUmpireScoreboard> {
  static const _pointCooldown = Duration(milliseconds: 1500);

  Timer? _timeoutTicker;
  bool? _flashA;
  bool _pointLocked = false;
  Timer? _lockTimer;

  LiveMatch get m => widget.match;

  bool get _timeout => m.timeoutActive;

  int get _timeoutSecs => m.timeoutRemainingSeconds;

  bool get _canAward =>
      widget.canScore && !_timeout && !_pointLocked && !m.playSuspended;

  @override
  void initState() {
    super.initState();
    if (m.timeoutActive) _armTimeoutTicker();
  }

  @override
  void didUpdateWidget(covariant BadmintonUmpireScoreboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (m.timeoutActive && _timeoutTicker == null) _armTimeoutTicker();
  }

  @override
  void dispose() {
    _timeoutTicker?.cancel();
    _lockTimer?.cancel();
    super.dispose();
  }

  void _award(bool sideA, VoidCallback action) {
    if (!_canAward) return;
    ScoringSound.unlock();
    HapticFeedback.mediumImpact();
    setState(() => _flashA = sideA);
    Future<void>.delayed(const Duration(milliseconds: 380), () {
      if (mounted && _flashA == sideA) setState(() => _flashA = null);
    });
    action();
    _beginPointLock();
  }

  void _beginPointLock() {
    _lockTimer?.cancel();
    setState(() => _pointLocked = true);
    _lockTimer = Timer(_pointCooldown, () {
      if (!mounted) return;
      setState(() => _pointLocked = false);
    });
  }

  void _startTimeout(int seconds, {String label = 'Timeout'}) {
    AppState.instance.startMatchTimeout(
      m.id,
      seconds: seconds,
      label: label,
    );
    _armTimeoutTicker();
  }

  void _armTimeoutTicker() {
    _timeoutTicker?.cancel();
    _timeoutTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!m.timeoutActive) {
        _timeoutTicker?.cancel();
        _timeoutTicker = null;
        if (m.timeoutUntil != null) {
          AppState.instance.clearMatchTimeout(m.id);
        }
      }
      setState(() {});
    });
  }

  void _clearTimeout() {
    _timeoutTicker?.cancel();
    _timeoutTicker = null;
    AppState.instance.clearMatchTimeout(m.id);
  }

  bool get _scoring =>
      widget.canScore && !_timeout && !_pointLocked && !m.playSuspended;

  BwfServeState get _serve => BwfServeState(
        serverSideA: m.serverSideA,
        sideARightPlayer: m.sideARightPlayer,
        sideBRightPlayer: m.sideBRightPlayer,
      );

  String get _announcement => m.status == LiveMatchStatus.upcoming
      ? (m.hasDecidedSides
          ? 'Ready to start'
          : 'Waiting for both players — this match is not decided yet')
      : bwfScoreAnnouncement(m, serverSideA: _serve.serverSideA);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: BadmintonUmpireScoreboard.bg,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Column(
              children: [
                _TopBar(
                  match: m,
                  live: widget.live,
                  onBack: widget.onBack,
                  onShare: widget.onShare,
                  onEndGame: widget.onEndGame,
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                    children: [
                      _ScoreStrip(match: m, serve: _serve),
                      const SizedBox(height: 10),
                      if (widget.isSpectator && widget.live) ...[
                        const _SpectatorBadge(),
                        const SizedBox(height: 10),
                      ],
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 160),
                        opacity: _pointLocked ? 0.42 : 1,
                        child: BadmintonCourtBoard(
                          match: m,
                          serve: _serve,
                          canScore: _scoring,
                          live: widget.live,
                          onPointA: () => _award(true, widget.onPointA),
                          onPointB: () => _award(false, widget.onPointB),
                          onStartMatch: widget.onStartMatch,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (!widget.isSpectator) const _HintRow(),
                      const SizedBox(height: 10),
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 160),
                        opacity: _pointLocked ? 0.45 : 1,
                        child: IgnorePointer(
                          ignoring: _pointLocked,
                          child: Row(
                            children: [
                              Expanded(
                                child: _PointStepper(
                                  name: m.teamA,
                                  score: m.scoreA,
                                  accent: BadmintonUmpireScoreboard.blue,
                                  canScore: _scoring,
                                  spectator: widget.isSpectator,
                                  flash: _flashA == true,
                                  onPlus: () => _award(true, widget.onPointA),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _PointStepper(
                                  name: m.teamB,
                                  score: m.scoreB,
                                  accent: BadmintonUmpireScoreboard.pink,
                                  canScore: _scoring,
                                  spectator: widget.isSpectator,
                                  flash: _flashA == false,
                                  onPlus: () => _award(false, widget.onPointB),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!widget.isSpectator) ...[
                        const SizedBox(height: 12),
                        _ActionRow(
                          canAct:
                              widget.canScore || widget.onChangeSides != null,
                          timeout: _timeout,
                          onToggleServe: widget.onToggleServe == null
                              ? null
                              : () {
                                  HapticFeedback.selectionClick();
                                  widget.onToggleServe!();
                                },
                          onChangeSides: widget.onChangeSides == null
                              ? null
                              : () {
                                  HapticFeedback.selectionClick();
                                  widget.onChangeSides!();
                                },
                          onTimeout: widget.canScore
                              ? () {
                                  if (_timeout) {
                                    _clearTimeout();
                                  } else {
                                    _startTimeout(60);
                                  }
                                }
                              : null,
                          onUndo: widget.onUndo == null
                              ? null
                              : () {
                                  HapticFeedback.selectionClick();
                                  widget.onUndo!();
                                },
                        ),
                      ],
                      if (!widget.isSpectator) ...[
                        const SizedBox(height: 12),
                        UmpireActionsPanel(
                          match: m,
                          canAct: widget.canScore && !m.playSuspended,
                          canAwardWalkover:
                              widget.live && m.status == LiveMatchStatus.live,
                          onInjury: () => _startTimeout(120, label: 'Injury'),
                        ),
                      ],
                      if (m.playSuspended) ...[
                        const SizedBox(height: 10),
                        _SuspendBanner(
                          onResume: () => AppState.instance.setPlaySuspended(
                            m.id,
                            suspended: false,
                          ),
                        ),
                      ],
                      if (_timeout) ...[
                        const SizedBox(height: 10),
                        _TimeoutBanner(
                          remaining: _timeoutSecs,
                          on60: () => _startTimeout(60),
                          on120: () => _startTimeout(
                            120,
                            label: m.timeoutLabel == 'Injury'
                                ? 'Injury'
                                : 'Timeout',
                          ),
                          onResume: _clearTimeout,
                        ),
                      ],
                      const SizedBox(height: 12),
                      _LastPointRow(
                        match: m,
                        onTap: () => _openHistory(context),
                      ),
                      const SizedBox(height: 8),
                      _NavTile(
                        icon: Icons.article_outlined,
                        title: 'Match info',
                        subtitle: _announcement,
                        onTap: () => _openInfo(context),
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

  void _openHistory(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: BadmintonUmpireScoreboard.card,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => _HistorySheet(match: m),
    );
  }

  void _openInfo(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: BadmintonUmpireScoreboard.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Match info',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _announcement,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 20,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              m.scoringRulesLabel,
              style: const TextStyle(color: Colors.white54, fontSize: 13),
            ),
            if (m.playedStartedAt != null) ...[
              const SizedBox(height: 10),
              MatchPlayTimerText(
                match: m,
                showSets: true,
                color: Colors.white54,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              [
                if (m.court.trim().isNotEmpty) m.court.trim(),
                if (m.hasUmpire) m.umpireDisplayLabel,
                'Games won  ${bwfGamesLine(m)}',
              ].join(' · '),
              style: const TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final LiveMatch match;
  final bool live;
  final VoidCallback onBack;
  final VoidCallback onShare;
  final VoidCallback? onEndGame;

  const _TopBar({
    required this.match,
    required this.live,
    required this.onBack,
    required this.onShare,
    this.onEndGame,
  });

  @override
  Widget build(BuildContext context) {
    final m = match;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 4),
      child: Row(
        children: [
          IconButton(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back, color: Colors.white, size: 22),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Game ${m.currentSetNumber} of ${m.bestOf}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                Text(
                  [
                    if (m.court.trim().isNotEmpty) m.court.trim(),
                    if (m.hasUmpire) 'Umpire: ${m.umpireDisplayLabel}',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (live)
            const Padding(
              padding: EdgeInsets.only(right: 4),
              child: LiveBadge(label: 'LIVE', fontSize: 11),
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white70),
            color: BadmintonUmpireScoreboard.card,
            onSelected: (v) {
              switch (v) {
                case 'share':
                  onShare();
                case 'sound':
                  ScoringSound.toggleMute();
                case 'end':
                  _confirmEndGame(context);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'share',
                child:
                    Text('Share match', style: TextStyle(color: Colors.white)),
              ),
              PopupMenuItem(
                value: 'sound',
                child: ValueListenableBuilder<bool>(
                  valueListenable: ScoringSound.muted,
                  builder: (_, muted, __) => Text(
                    muted ? 'Unmute sounds' : 'Mute sounds',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
              if (onEndGame != null)
                const PopupMenuItem(
                  value: 'end',
                  child:
                      Text('End game', style: TextStyle(color: Colors.white)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmEndGame(BuildContext context) async {
    if (onEndGame == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End this game?'),
        content: Text(
          'End game ${match.currentSetNumber} at '
          '${match.scoreA}–${match.scoreB}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('End game'),
          ),
        ],
      ),
    );
    if (ok == true) onEndGame!();
  }
}

class _ScoreStrip extends StatelessWidget {
  final LiveMatch match;
  final BwfServeState serve;

  const _ScoreStrip({required this.match, required this.serve});

  @override
  Widget build(BuildContext context) {
    final m = match;
    final live = m.status != LiveMatchStatus.upcoming;
    final court = live ? serve.servingCourt(m).label : '';
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 86,
        child: Row(
          children: [
            Expanded(
              child: _StripSide(
                name: m.teamA,
                detail: live
                    ? (serve.serverSideA
                        ? '$court · Serving'
                        : 'Left court · Receiving')
                    : 'Left court',
                score: live ? '${m.scoreA}' : '–',
                accent: BadmintonUmpireScoreboard.blue,
                alignEnd: false,
              ),
            ),
            Container(
              width: 76,
              color: const Color(0xFF0B0E12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'VS',
                    style: TextStyle(
                      color: Colors.white38,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _GameDots(match: m),
                  const SizedBox(height: 3),
                  Text(
                    'Game ${m.currentSetNumber}',
                    style: const TextStyle(
                      color: Colors.white54,
                      fontWeight: FontWeight.w700,
                      fontSize: 9,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _StripSide(
                name: m.teamB,
                detail: live
                    ? (!serve.serverSideA
                        ? '$court · Serving'
                        : 'Right court · Receiving')
                    : 'Right court',
                score: live ? '${m.scoreB}' : '–',
                accent: BadmintonUmpireScoreboard.pink,
                alignEnd: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StripSide extends StatelessWidget {
  final String name;
  final String detail;
  final String score;
  final Color accent;
  final bool alignEnd;

  const _StripSide({
    required this.name,
    required this.detail,
    required this.score,
    required this.accent,
    required this.alignEnd,
  });

  @override
  Widget build(BuildContext context) {
    final avatar = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.25),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white24),
      ),
      child: const Icon(Icons.person, color: Colors.white70, size: 16),
    );
    final names = Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
        ),
        Text(
          detail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.7),
            fontWeight: FontWeight.w600,
            fontSize: 9,
          ),
        ),
      ],
    );

    return Container(
      color: accent,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          if (!alignEnd) ...[
            avatar,
            const SizedBox(width: 6),
            Expanded(child: names),
            Text(
              score,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 28,
                height: 1,
              ),
            ),
          ] else ...[
            Text(
              score,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 28,
                height: 1,
              ),
            ),
            Expanded(child: names),
            const SizedBox(width: 6),
            avatar,
          ],
        ],
      ),
    );
  }
}

class _GameDots extends StatelessWidget {
  final LiveMatch match;
  const _GameDots({required this.match});

  @override
  Widget build(BuildContext context) {
    final n = match.bestOf.clamp(1, 7);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < n; i++)
          Container(
            width: 7,
            height: 7,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < match.periods.length
                  ? (match.periods[i].$1 > match.periods[i].$2
                      ? BadmintonUmpireScoreboard.blue
                      : BadmintonUmpireScoreboard.pink)
                  : i == match.periods.length &&
                          match.status != LiveMatchStatus.upcoming
                      ? Colors.white70
                      : Colors.white24,
            ),
          ),
      ],
    );
  }
}

class _SpectatorBadge extends StatelessWidget {
  const _SpectatorBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF14532D).withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: const Color(0xFF4ADE80).withValues(alpha: 0.4)),
      ),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.visibility_outlined, size: 16, color: Color(0xFF4ADE80)),
          SizedBox(width: 8),
          Text(
            'Live spectator — scores update live',
            style: TextStyle(
              color: Color(0xFF4ADE80),
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _HintRow extends StatelessWidget {
  const _HintRow();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'Tap the left or right court (or +) to award a point.  Serve / Receive shown on court',
      textAlign: TextAlign.center,
      style: TextStyle(
        color: Colors.white38,
        fontSize: 11,
        height: 1.35,
      ),
    );
  }
}

class _PointStepper extends StatelessWidget {
  final String name;
  final int score;
  final Color accent;
  final bool canScore;
  final bool spectator;
  final bool flash;
  final VoidCallback onPlus;

  const _PointStepper({
    required this.name,
    required this.score,
    required this.accent,
    required this.canScore,
    this.spectator = false,
    this.flash = false,
    required this.onPlus,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      decoration: BoxDecoration(
        color: flash
            ? accent.withValues(alpha: 0.28)
            : BadmintonUmpireScoreboard.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: flash ? accent : accent.withValues(alpha: 0.28),
          width: flash ? 1.8 : 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.person, size: 14, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (spectator)
            Text(
              '$score',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 32,
                height: 1,
              ),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$score',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 32,
                    height: 1,
                  ),
                ),
                const SizedBox(width: 14),
                _StepBtn(
                  icon: Icons.add,
                  enabled: canScore,
                  onTap: onPlus,
                ),
              ],
            ),
          const SizedBox(height: 4),
          Text(
            spectator ? 'Score' : 'Points',
            style: const TextStyle(
              color: Colors.white38,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepBtn extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback? onTap;

  const _StepBtn({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: enabled ? 0.08 : 0.03),
        ),
        child: Icon(
          icon,
          size: 18,
          color: enabled ? Colors.white : Colors.white24,
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final bool canAct;
  final bool timeout;
  final VoidCallback? onToggleServe;
  final VoidCallback? onChangeSides;
  final VoidCallback? onTimeout;
  final VoidCallback? onUndo;

  const _ActionRow({
    required this.canAct,
    required this.timeout,
    required this.onToggleServe,
    required this.onChangeSides,
    required this.onTimeout,
    required this.onUndo,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _ActionCell(
          icon: Icons.sports_tennis,
          label: 'Serve',
          hint: '(toggle)',
          onTap: canAct ? onToggleServe : null,
        ),
        _ActionCell(
          icon: Icons.swap_horiz,
          label: 'Change Side',
          hint: '(Auto at 11)',
          onTap: onChangeSides,
        ),
        _ActionCell(
          icon: timeout ? Icons.play_arrow : Icons.pause,
          label: timeout ? 'Resume' : 'Pause',
          hint: '(Timeout)',
          onTap: onTimeout,
        ),
        _ActionCell(
          icon: Icons.undo,
          label: 'Undo',
          hint: '(Last point)',
          onTap: onUndo,
        ),
      ],
    );
  }
}

class _ActionCell extends StatelessWidget {
  final IconData icon;
  final String label;
  final String hint;
  final VoidCallback? onTap;

  const _ActionCell({
    required this.icon,
    required this.label,
    required this.hint,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              Icon(icon, color: on ? Colors.white70 : Colors.white24, size: 22),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: on ? Colors.white : Colors.white38,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
              ),
              Text(
                hint,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white30, fontSize: 9),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SuspendBanner extends StatelessWidget {
  final VoidCallback onResume;

  const _SuspendBanner({required this.onResume});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF3F1D24),
        borderRadius: BorderRadius.circular(14),
        border:
            Border.all(color: const Color(0xFFFDA4AF).withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.pause_circle_outline, color: Color(0xFFFDA4AF)),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Match suspended',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          TextButton(
            onPressed: onResume,
            child: const Text('Resume'),
          ),
        ],
      ),
    );
  }
}

class _TimeoutBanner extends StatelessWidget {
  final int remaining;
  final VoidCallback on60;
  final VoidCallback on120;
  final VoidCallback onResume;

  const _TimeoutBanner({
    required this.remaining,
    required this.on60,
    required this.on120,
    required this.onResume,
  });

  @override
  Widget build(BuildContext context) {
    final mm = (remaining ~/ 60).toString().padLeft(2, '0');
    final ss = (remaining % 60).toString().padLeft(2, '0');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: BadmintonUmpireScoreboard.pink.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            'Timeout  $mm:$ss',
            style: const TextStyle(
              color: Color(0xFFF9A8D4),
              fontWeight: FontWeight.w900,
              fontSize: 18,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _TimeChip(label: '60s', onTap: on60),
              const SizedBox(width: 8),
              _TimeChip(label: '120s', onTap: on120),
              const SizedBox(width: 8),
              _TimeChip(label: 'Resume', onTap: onResume, emphasize: true),
            ],
          ),
        ],
      ),
    );
  }
}

class _TimeChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool emphasize;

  const _TimeChip({
    required this.label,
    required this.onTap,
    this.emphasize = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: emphasize
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.black.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

class _LastPointRow extends StatelessWidget {
  final LiveMatch match;
  final VoidCallback onTap;

  const _LastPointRow({required this.match, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final log = match.pointLog;
    String subtitle;
    if (log.isEmpty) {
      subtitle = match.scoringRulesLabel;
    } else {
      final e = log.last;
      final who = (e.scorerName?.trim().isNotEmpty == true)
          ? e.scorerName!.trim()
          : (e.sideA ? match.teamA : match.teamB);
      final t = e.at.toLocal();
      final clock =
          '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
      final short = who.length > 18 ? '${who.substring(0, 17)}…' : who;
      subtitle = 'Last: $short · ${e.scoreA}–${e.scoreB} · $clock';
    }
    return _NavTile(
      icon: Icons.schedule,
      title: 'Scoring history',
      subtitle: subtitle,
      onTap: onTap,
    );
  }
}

class _NavTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _NavTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: BadmintonUmpireScoreboard.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(icon, color: Colors.white54, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.white38),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistorySheet extends StatefulWidget {
  final LiveMatch match;
  const _HistorySheet({required this.match});

  @override
  State<_HistorySheet> createState() => _HistorySheetState();
}

class _HistorySheetState extends State<_HistorySheet> {
  int? _gameFilter;

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    final log = m.pointLog;
    final games = log.map((e) => e.gameNumber).toSet().toList()..sort();
    final filtered = _gameFilter == null
        ? log
        : log.where((e) => e.gameNumber == _gameFilter).toList();
    final rows = filtered.reversed.toList();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              log.isEmpty
                  ? 'Scoring history'
                  : 'Scoring history · ${log.length} point${log.length == 1 ? '' : 's'}',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
            if (games.length > 1) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [
                  FilterChip(
                    label: const Text('All'),
                    selected: _gameFilter == null,
                    onSelected: (_) => setState(() => _gameFilter = null),
                    visualDensity: VisualDensity.compact,
                  ),
                  for (final g in games)
                    FilterChip(
                      label: Text('G$g'),
                      selected: _gameFilter == g,
                      onSelected: (_) => setState(() => _gameFilter = g),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: rows.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Points appear here with time as you score.',
                        style: TextStyle(color: Colors.white38, fontSize: 13),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: rows.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (context, i) {
                        final e = rows[i];
                        final winner = e.scorerName?.trim().isNotEmpty == true
                            ? e.scorerName!.trim()
                            : (e.sideA ? m.teamA : m.teamB);
                        final local = e.at.toLocal();
                        final clock =
                            '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}:${local.second.toString().padLeft(2, '0')}';
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.28),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 64,
                                child: Text(
                                  clock,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  winner,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: e.sideA
                                        ? const Color(0xFF93C5FD)
                                        : const Color(0xFFF9A8D4),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              Text(
                                '${e.scoreA}–${e.scoreB}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
