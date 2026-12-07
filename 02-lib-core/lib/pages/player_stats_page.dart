import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/player_profile.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';

Color get _ink => AppColors.pick(const Color(0xFF111827), AppColors.textPrimary);
Color get _muted => AppColors.pick(const Color(0xFF6B7280), AppColors.textSecondary);
Color get _line => AppColors.pick(const Color(0xFFE5E7EB), AppColors.divider);
const _green = Color(0xFF2F9E46);
const _red = Color(0xFFE5483B);

enum _StatsTab { overview, matches, history, partners }

/// Badminton stats for one player, built from their finished matches.
class PlayerStatsPage extends StatefulWidget {
  final String playerKey;

  const PlayerStatsPage({super.key, required this.playerKey});

  @override
  State<PlayerStatsPage> createState() => _PlayerStatsPageState();
}

class _PlayerStatsPageState extends State<PlayerStatsPage> {
  _StatsTab _tab = _StatsTab.overview;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: ListenableBuilder(
        listenable: AppState.instance,
        builder: (context, _) {
          final state = AppState.instance;
          final data = buildPlayerProfile(state, widget.playerKey);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Container(
                margin: const EdgeInsets.fromLTRB(12, 12, 12, 32),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _line),
                ),
                child: data == null
                    ? Padding(
                        padding: const EdgeInsets.all(28),
                        child: EmptyStateBox(
                          state.liveScoresReady
                              ? 'This player has no matches on sports1 yet.'
                              : 'Loading player stats…',
                        ),
                      )
                    : _content(data),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _content(PlayerProfileData data) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 4),
          child: _Header(data: data),
        ),
        _StatsRow(data: data),
        _tabs(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
          child: switch (_tab) {
            _StatsTab.overview => _overview(data),
            _StatsTab.matches => _resultList(data.results, showEvent: true),
            _StatsTab.history => _history(data),
            _StatsTab.partners => _partners(data),
          },
        ),
      ],
    );
  }

  Widget _tabs() {
    const labels = {
      _StatsTab.overview: 'Overview',
      _StatsTab.matches: 'Matches',
      _StatsTab.history: 'History',
      _StatsTab.partners: 'Partners',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: _line),
          bottom: BorderSide(color: _line),
        ),
      ),
      child: Row(
        children: [
          for (final tab in _StatsTab.values)
            Expanded(
              child: InkWell(
                onTap: () => setState(() => _tab = tab),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: _tab == tab ? _green : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                  ),
                  child: Text(
                    labels[tab]!,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          _tab == tab ? FontWeight.w800 : FontWeight.w600,
                      color: _tab == tab ? _ink : _muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _overview(PlayerProfileData data) {
    final recent = data.results.take(4).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Recent Results'),
        const SizedBox(height: 12),
        if (recent.isEmpty)
          const EmptyStateBox('No finished matches yet.')
        else
          _resultList(recent, showEvent: false),
        if (data.results.length > recent.length) ...[
          const SizedBox(height: 4),
          _SoftButton(
            label: 'View Full Match History',
            onTap: () => setState(() => _tab = _StatsTab.matches),
          ),
        ],
        const SizedBox(height: 18),
        _TournamentHistoryCard(
          tournaments: data.tournaments.length,
          titles: data.titles,
          onTap: () => setState(() => _tab = _StatsTab.history),
        ),
      ],
    );
  }

  Widget _resultList(List<PlayerResult> results, {required bool showEvent}) {
    if (results.isEmpty) {
      return const EmptyStateBox('No finished matches yet.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in results) ...[
          _ResultCard(result: r, showEvent: showEvent),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _history(PlayerProfileData data) {
    if (data.tournaments.isEmpty) {
      return const EmptyStateBox('No tournament matches yet.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(
          '${data.tournaments.length} '
          '${data.tournaments.length == 1 ? 'Tournament' : 'Tournaments'}'
          '  ·  ${data.titles} ${data.titles == 1 ? 'Title' : 'Titles'}',
        ),
        const SizedBox(height: 12),
        for (final t in data.tournaments) ...[
          _Card(
            onTap: () => context.go('/tournament/${t.tournamentId}'),
            child: Row(
              children: [
                _IconTile(
                  icon: t.champion
                      ? Icons.emoji_events
                      : Icons.emoji_events_outlined,
                  color: t.champion ? const Color(0xFFD99A00) : _green,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${Fmt.date(t.date)}  ·  ${t.wins}W - ${t.losses}L'
                        '${t.champion ? '  ·  Champion' : ''}',
                        style: TextStyle(color: _muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: _muted),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _partners(PlayerProfileData data) {
    if (data.partners.isEmpty) {
      return const EmptyStateBox('No doubles partners yet.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Doubles Partners'),
        const SizedBox(height: 12),
        for (final p in data.partners) ...[
          _Card(
            onTap: () => context.go(playerStatsPath(p.key)),
            child: Row(
              children: [
                _Avatar(name: p.name, size: 42),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: TextStyle(
                          color: _ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${p.matches} ${p.matches == 1 ? 'match' : 'matches'}'
                        '  ·  ${p.wins} ${p.wins == 1 ? 'win' : 'wins'}',
                        style: TextStyle(color: _muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: _muted),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _Header extends StatelessWidget {
  final PlayerProfileData data;

  const _Header({required this.data});

  @override
  Widget build(BuildContext context) {
    final me = AppState.instance.currentUser;
    final photo = me != null && data.key == 'uid:${me.id}' ? me.photoUrl : null;
    return Row(
      children: [
        _Avatar(name: data.name, photoUrl: photo, size: 76),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      data.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _ink,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (data.rank != null) ...[
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F2F4),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '#${data.rank}',
                        style: TextStyle(
                          color: _ink,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (data.subtitle.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  data.subtitle,
                  style: TextStyle(color: _muted, fontSize: 13.5),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  final PlayerProfileData data;

  const _StatsRow({required this.data});

  @override
  Widget build(BuildContext context) {
    final stats = [
      ('${data.matches}', 'Matches'),
      ('${data.wins}', 'Wins'),
      ('${data.winPercent}%', 'Win %'),
      (_grouped(data.points), 'Points'),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (var i = 0; i < stats.length; i++) ...[
              if (i > 0) VerticalDivider(width: 1, color: _line),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      stats[i].$1,
                      style: TextStyle(
                        color: _ink,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      stats[i].$2,
                      style: TextStyle(color: _muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _grouped(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }
}

class _ResultCard extends StatelessWidget {
  final PlayerResult result;
  final bool showEvent;

  const _ResultCard({required this.result, required this.showEvent});

  @override
  Widget build(BuildContext context) {
    final r = result;
    final color = r.won ? _green : _red;
    final detail = [
      'vs ${r.opponent}',
      if (r.roundShort.isNotEmpty) r.roundShort,
    ].join('  ·  ');
    return _Card(
      onTap: () => context.go('/match/${r.match.id}'),
      child: Row(
        children: [
          _IconTile(
            icon: r.won ? Icons.emoji_events_outlined : Icons.sports_tennis,
            color: color,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.score.isEmpty ? (r.won ? 'Won' : 'Lost') : r.score,
                  style: TextStyle(
                    color: _ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                GestureDetector(
                  onTap: r.opponentKey == null
                      ? null
                      : () => context.go(playerStatsPath(r.opponentKey!)),
                  child: Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _muted, fontSize: 13),
                  ),
                ),
                if (showEvent) ...[
                  const SizedBox(height: 2),
                  Text(
                    '${r.tournamentName}  ·  ${Fmt.date(r.match.startTime)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Text(
              r.won ? 'W' : 'L',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TournamentHistoryCard extends StatelessWidget {
  final int tournaments;
  final int titles;
  final VoidCallback onTap;

  const _TournamentHistoryCard({
    required this.tournaments,
    required this.titles,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _Card(
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tournament History',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '$tournaments ${tournaments == 1 ? 'Tournament' : 'Tournaments'}'
                  '  ·  $titles ${titles == 1 ? 'Title' : 'Titles'}',
                  style: TextStyle(color: _muted, fontSize: 13),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: _muted),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;

  const _Card({required this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _line),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0A000000),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _IconTile({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: color, size: 22),
    );
  }
}

class _SoftButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _SoftButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF7F8FA),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          height: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _line),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: _ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.arrow_forward, size: 18, color: _ink),
            ],
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  final String text;

  const _Heading(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        color: _ink,
        fontSize: 18,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String name;
  final String? photoUrl;
  final double size;

  const _Avatar({required this.name, this.photoUrl, required this.size});

  @override
  Widget build(BuildContext context) {
    final url = photoUrl?.trim();
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF1F3A33),
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [
          BoxShadow(color: Color(0x22000000), blurRadius: 10),
        ],
        image: url != null && url.isNotEmpty
            ? DecorationImage(image: NetworkImage(url), fit: BoxFit.cover)
            : null,
      ),
      alignment: Alignment.center,
      child: url != null && url.isNotEmpty
          ? null
          : Text(
              initials,
              style: TextStyle(
                color: Colors.white,
                fontSize: size * 0.34,
                fontWeight: FontWeight.w800,
              ),
            ),
    );
  }
}
