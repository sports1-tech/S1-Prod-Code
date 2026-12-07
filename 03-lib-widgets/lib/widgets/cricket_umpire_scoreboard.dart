import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

const _board = Color(0xFF0B1220);
const _card = Color(0xFF141C2B);
const _sideA = Color(0xFF07518A);
const _sideB = Color(0xFFDB2777);

/// Full cricket scoring board for organizers / umpires and a live view for spectators.
class CricketUmpireScoreboard extends StatelessWidget {
  final String matchId;
  final VoidCallback? onBack;
  final bool canScore;

  const CricketUmpireScoreboard({
    super.key,
    required this.matchId,
    this.onBack,
    this.canScore = true,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final m = AppState.instance.matchById(matchId);
        if (m == null) {
          return const ColoredBox(
            color: _board,
            child: Center(
              child: Text(
                'Match not found',
                style: TextStyle(color: Colors.white70),
              ),
            ),
          );
        }
        final tournament = AppState.instance.tournamentById(m.tournamentId);
        if (m.cricket == null) {
          if (tournament != null &&
              tournament.isCricket &&
              m.status == LiveMatchStatus.upcoming) {
            return ColoredBox(
              color: Colors.white,
              child: _StartPane(match: m, onBack: onBack),
            );
          }
          return const ColoredBox(
            color: _board,
            child: Center(
              child: Text(
                'Cricket score is not available',
                style: TextStyle(color: Colors.white70),
              ),
            ),
          );
        }

        if (m.status == LiveMatchStatus.upcoming) {
          return ColoredBox(
            color: Colors.white,
            child: _StartPane(match: m, onBack: onBack),
          );
        }

        return ColoredBox(
          color: _board,
          child: _LiveBoard(
            match: m,
            onBack: onBack,
            canScore: canScore && m.status == LiveMatchStatus.live,
          ),
        );
      },
    );
  }
}

class _LiveBoard extends StatelessWidget {
  final LiveMatch match;
  final VoidCallback? onBack;
  final bool canScore;

  const _LiveBoard({
    required this.match,
    required this.onBack,
    required this.canScore,
  });

  @override
  Widget build(BuildContext context) {
    final m = match;
    final state = m.cricket!;
    final inn = state.currentInnings;
    final batting = inn.battingSideA ? m.teamA : m.teamB;
    final bowling = inn.battingSideA ? m.teamB : m.teamA;
    final aScore = _sideScore(state, true);
    final bScore = _sideScore(state, false);
    final history = inn.ballLog.reversed.take(18).toList();

    return SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
          Row(
            children: [
              if (onBack != null)
                IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                ),
              Expanded(
                child: Text(
                  m.round.trim().isEmpty ? '${m.teamA} vs ${m.teamB}' : m.round,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              if (m.status == LiveMatchStatus.finished)
                Chip(
                  label: Text(state.resultText ?? 'Finished'),
                  backgroundColor: const Color(0xFF1F2937),
                  labelStyle: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                )
              else
                const Chip(
                  label: Text('LIVE'),
                  backgroundColor: AppColors.live,
                  labelStyle: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
            ],
          ),
          if (m.court.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 8),
              child: Text(
                m.court,
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: _TeamCard(
                  name: m.teamA,
                  score: aScore,
                  color: _sideA,
                  batting: inn.battingSideA,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'VS',
                  style: TextStyle(
                    color: Colors.white54,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
              Expanded(
                child: _TeamCard(
                  name: m.teamB,
                  score: bScore,
                  color: _sideB,
                  batting: !inn.battingSideA,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF123D2A),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.visibility, color: Color(0xFF4ADE80), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    canScore
                        ? 'Umpire board — scores update live'
                        : 'Live spectator — scores update live',
                    style: const TextStyle(
                      color: Color(0xFF4ADE80),
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const _PitchMark(),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Text(
                  batting,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  inn.scoreLine(ballsPerOver: state.ballsPerOver),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 40,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1,
                  ),
                ),
                if (inn.target != null)
                  Text(
                    'Target ${inn.target}',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  'Bowling · $bowling',
                  style: const TextStyle(color: Colors.white54),
                ),
                const SizedBox(height: 10),
                Text(
                  'Striker ${state.strikerName ?? '—'}   ·   '
                  'Non-striker ${state.nonStrikerName ?? '—'}   ·   '
                  'Bowler ${state.bowlerName ?? '—'}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Scoring history',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          if (history.isEmpty)
            const Text(
              'No balls yet.',
              style: TextStyle(color: Colors.white54),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final e in history)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: e.isWicket ? AppColors.live : _card,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF243044)),
                    ),
                    child: Text(
                      _ballLabel(e),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 18),
          _MatchInfo(match: m),
              ],
            ),
          ),
          if (canScore) _ScoringPad(matchId: m.id),
        ],
      ),
    );
  }

  static String _sideScore(CricketMatchState state, bool sideA) {
    final inns = state.innings.where((i) => i.battingSideA == sideA).toList();
    if (inns.isEmpty) return 'Yet to bat';
    return inns
        .map((i) => i.scoreLine(ballsPerOver: state.ballsPerOver))
        .join(' & ');
  }

  static String _ballLabel(CricketBallEvent e) {
    if (e.isWicket || e.kind == CricketBallKind.wicket) return 'W';
    return switch (e.kind) {
      CricketBallKind.wide => 'Wd${e.runs > 1 ? e.runs : ''}',
      CricketBallKind.noBall => 'Nb${e.runs > 1 ? e.runs : ''}',
      CricketBallKind.bye => 'B${e.runs}',
      CricketBallKind.legBye => 'Lb${e.runs}',
      CricketBallKind.run => '${e.runs}',
      CricketBallKind.wicket => 'W',
    };
  }
}

class _TeamCard extends StatelessWidget {
  final String name;
  final String score;
  final Color color;
  final bool batting;

  const _TeamCard({
    required this.name,
    required this.score,
    required this.color,
    required this.batting,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
        border: batting
            ? Border.all(color: Colors.white, width: 2)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            score,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
          if (batting)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'BATTING',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PitchMark extends StatelessWidget {
  const _PitchMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 148,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF166534), Color(0xFF14532D)],
        ),
      ),
      child: Center(
        child: Container(
          width: 52,
          height: 112,
          decoration: BoxDecoration(
            color: const Color(0xFFD6B25E),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.white24),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              SizedBox(height: 8),
              ColoredBox(color: Colors.white70, child: SizedBox(height: 2, width: 36)),
              ColoredBox(color: Colors.white70, child: SizedBox(height: 2, width: 36)),
              SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _MatchInfo extends StatelessWidget {
  final LiveMatch match;
  const _MatchInfo({required this.match});

  @override
  Widget build(BuildContext context) {
    final c = match.cricket!;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Match info',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            [
              c.oversLimit > 0 ? '${c.oversLimit} overs' : 'Unlimited overs',
              '${c.ballsPerOver} balls per over',
              if (c.category != null) c.category!.label,
              if (match.court.isNotEmpty) match.court,
            ].join(' · '),
            style: const TextStyle(color: Colors.white70, height: 1.4),
          ),
          if (c.resultText != null && c.resultText!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              c.resultText!,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Fixed scoring pad. Kept outside the score list so a scroll gesture
/// cannot swallow 0–6 / Wide / Wicket the way it left Finish tappable.
class _ScoringPad extends StatelessWidget {
  final String matchId;

  const _ScoringPad({required this.matchId});

  void _ball(CricketBallEvent event) {
    AppState.instance.recordCricketBall(matchId, event);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF101826),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (var r = 0; r <= 6; r++)
                  _ScoreBtn(
                    label: '$r',
                    onTap: () => _ball(
                      CricketBallEvent(kind: CricketBallKind.run, runs: r),
                    ),
                  ),
                _ScoreBtn(
                  label: 'Wicket',
                  danger: true,
                  onTap: () => _ball(
                    CricketBallEvent(
                      kind: CricketBallKind.wicket,
                      isWicket: true,
                    ),
                  ),
                ),
                _ScoreBtn(
                  label: 'Wide',
                  onTap: () => _ball(
                    CricketBallEvent(kind: CricketBallKind.wide, runs: 1),
                  ),
                ),
                _ScoreBtn(
                  label: 'No-ball',
                  onTap: () => _ball(
                    CricketBallEvent(kind: CricketBallKind.noBall, runs: 1),
                  ),
                ),
                _ScoreBtn(
                  label: 'Bye',
                  onTap: () => _ball(
                    CricketBallEvent(kind: CricketBallKind.bye, runs: 1),
                  ),
                ),
                _ScoreBtn(
                  label: 'Leg-bye',
                  onTap: () => _ball(
                    CricketBallEvent(kind: CricketBallKind.legBye, runs: 1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton(
                  onPressed: () => AppState.instance.undoCricketBall(matchId),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                  ),
                  child: const Text('Undo'),
                ),
                OutlinedButton(
                  onPressed: () =>
                      AppState.instance.endCricketInnings(matchId),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                  ),
                  child: const Text('End innings'),
                ),
                OutlinedButton(
                  onPressed: () =>
                      AppState.instance.declareCricketInnings(matchId),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                  ),
                  child: const Text('Declare'),
                ),
                FilledButton(
                  onPressed: () =>
                      AppState.instance.finishCricketMatch(matchId),
                  child: const Text('Finish match'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ScoreBtn extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool danger;

  const _ScoreBtn({
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      height: 52,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: danger ? AppColors.live : const Color(0xFF1F2937),
          foregroundColor: Colors.white,
          padding: EdgeInsets.zero,
        ),
        onPressed: onTap,
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    );
  }
}

/// Who bats first, then starts the cricket match. Returns true if started.
Future<bool> showCricketMatchStartDialog(
  BuildContext context, {
  required LiveMatch match,
}) async {
  final started = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _StartPane(
      match: match,
      popOnStart: true,
    ),
  );
  return started == true;
}

class _StartPane extends StatefulWidget {
  final LiveMatch match;
  final VoidCallback? onBack;
  final bool popOnStart;

  const _StartPane({
    required this.match,
    this.onBack,
    this.popOnStart = false,
  });

  @override
  State<_StartPane> createState() => _StartPaneState();
}

class _StartPaneState extends State<_StartPane> {
  bool _teamABats = true;
  String? _strikerId;
  String? _nonStrikerId;
  String? _bowlerId;

  CricketTeam? _squad(String sideName, String? teamId) {
    final teams =
        AppState.instance.cricketTeamsFor(widget.match.tournamentId);
    if (teamId != null && teamId.isNotEmpty) {
      for (final team in teams) {
        if (team.id == teamId) return team;
      }
    }
    final want = sideName.trim().toLowerCase();
    for (final team in teams) {
      if (team.displayName.trim().toLowerCase() == want) return team;
    }
    return null;
  }

  String? _playerName(CricketTeam? team, String? id) {
    if (team == null || id == null) return null;
    for (final player in team.players) {
      if (player.id == id) return player.name;
    }
    return null;
  }

  void _setBattingSide(bool teamA) {
    setState(() {
      _teamABats = teamA;
      _strikerId = null;
      _nonStrikerId = null;
      _bowlerId = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final batting = _squad(
          _teamABats ? m.teamA : m.teamB,
          _teamABats ? m.cricket?.teamAId : m.cricket?.teamBId,
        );
        final bowling = _squad(
          _teamABats ? m.teamB : m.teamA,
          _teamABats ? m.cricket?.teamBId : m.cricket?.teamAId,
        );
        final batters = batting?.players ?? const <CricketPlayer>[];
        final bowlers = bowling?.players ?? const <CricketPlayer>[];
        final strikerOk = batters.any((p) => p.id == _strikerId);
        final nonStrikerOk = batters.any((p) => p.id == _nonStrikerId);
        final bowlerOk = bowlers.any((p) => p.id == _bowlerId);

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (widget.onBack != null)
                      IconButton(
                        onPressed: widget.onBack,
                        icon: const Icon(Icons.arrow_back),
                      ),
                    Expanded(
                      child: Text(
                        'Start match',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('${m.teamA} vs ${m.teamB}',
                    style: TextStyle(color: AppColors.textSecondary)),
                const SizedBox(height: 12),
                Text(
                  m.cricket == null
                      ? 'Limited overs'
                      : '${m.cricket!.oversLimit > 0 ? '${m.cricket!.oversLimit} overs' : 'Unlimited overs'} · ${m.cricket!.ballsPerOver} balls',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 16),
                const Text('Who bats first?',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text(m.teamA),
                      selected: _teamABats,
                      onSelected: (_) => _setBattingSide(true),
                    ),
                    ChoiceChip(
                      label: Text(m.teamB),
                      selected: !_teamABats,
                      onSelected: (_) => _setBattingSide(false),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _playerDropdown(
                  label: 'Striker',
                  players: batters,
                  value: strikerOk ? _strikerId : null,
                  excludeId: _nonStrikerId,
                  emptyHint: batting == null
                      ? 'Register ${(_teamABats ? m.teamA : m.teamB)} to pick a striker'
                      : 'Add players to the batting squad',
                  onChanged: (id) => setState(() {
                    _strikerId = id;
                    if (_nonStrikerId == id) _nonStrikerId = null;
                  }),
                ),
                const SizedBox(height: 10),
                _playerDropdown(
                  label: 'Non-striker',
                  players: batters,
                  value: nonStrikerOk ? _nonStrikerId : null,
                  excludeId: _strikerId,
                  emptyHint: 'Add players to the batting squad',
                  onChanged: (id) => setState(() => _nonStrikerId = id),
                ),
                const SizedBox(height: 10),
                _playerDropdown(
                  label: 'Bowler',
                  players: bowlers,
                  value: bowlerOk ? _bowlerId : null,
                  emptyHint: bowling == null
                      ? 'Register ${(_teamABats ? m.teamB : m.teamA)} to pick a bowler'
                      : 'Add players to the bowling squad',
                  onChanged: (id) => setState(() => _bowlerId = id),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () {
                    AppState.instance.startCricketMatch(
                      m.id,
                      teamABatsFirst: _teamABats,
                      striker: _playerName(batting, _strikerId),
                      nonStriker: _playerName(batting, _nonStrikerId),
                      bowler: _playerName(bowling, _bowlerId),
                    );
                    if (widget.popOnStart && context.mounted) {
                      Navigator.of(context).pop(true);
                    }
                  },
                  child: const Text('Start scoring'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _playerDropdown({
    required String label,
    required List<CricketPlayer> players,
    required String? value,
    required ValueChanged<String?> onChanged,
    required String emptyHint,
    String? excludeId,
  }) {
    final options = [
      for (final player in players)
        if (player.name.trim().isNotEmpty && player.id != excludeId) player,
    ];
    if (options.isEmpty) {
      return InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        child: Text(
          emptyHint,
          style: TextStyle(color: AppColors.textSecondary),
        ),
      );
    }
    return DropdownButtonFormField<String>(
      value: options.any((p) => p.id == value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final player in options)
          DropdownMenuItem(
            value: player.id,
            child: Text(player.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    );
  }
}
