import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/match_card_dedupe.dart';
import '../utils/open_match.dart';
import '../widgets/bracket_editor_sheet.dart';
import '../widgets/bwf_knockout_bracket.dart';
import '../widgets/player_match_search_field.dart';

/// Opens the knockout bracket on a dedicated full-screen page.
Future<void> openKnockoutBracketFullscreen(
  BuildContext context, {
  required String tournamentId,
  required LeaderboardCategory category,
  required String title,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => KnockoutBracketFullscreenPage(
        tournamentId: tournamentId,
        category: category,
        title: title,
      ),
    ),
  );
}

/// Full-page BWF knockout draw for organizer and public views.
class KnockoutBracketFullscreenPage extends StatefulWidget {
  final String tournamentId;
  final LeaderboardCategory category;
  final String title;

  const KnockoutBracketFullscreenPage({
    super.key,
    required this.tournamentId,
    required this.category,
    required this.title,
  });

  @override
  State<KnockoutBracketFullscreenPage> createState() =>
      _KnockoutBracketFullscreenPageState();
}

class _KnockoutBracketFullscreenPageState
    extends State<KnockoutBracketFullscreenPage> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<LiveMatch> _knockoutMatches(AppState state) {
    final all = state.matchesForCategory(widget.tournamentId, widget.category);
    final tournament = state.tournamentById(widget.tournamentId);
    if (tournament?.format == TournamentFormat.knockout) {
      return dedupeMatchCards(all);
    }
    return dedupeMatchCards(
      all.where((m) => m.stage == MatchStage.knockout),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final state = AppState.instance;
        final tournament = state.tournamentById(widget.tournamentId);
        final matches = _knockoutMatches(state);

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                if (tournament != null)
                  Text(
                    '${tournament.name} · ${widget.category.label}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      color: Colors.white70,
                    ),
                  ),
              ],
            ),
            actions: [
              if (tournament != null &&
                  state.currentUser?.id == tournament.organizerId &&
                  matches.isNotEmpty)
                TextButton.icon(
                  onPressed: () async {
                    final ok = await openBracketEditor(
                      context,
                      tournamentId: widget.tournamentId,
                      category: widget.category,
                    );
                    if (ok && context.mounted) {
                      // ListenableBuilder refreshes from AppState.
                    }
                  },
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text(
                    'Edit bracket',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          body: SafeArea(
            child: matches.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No knockout matches to show yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: PlayerMatchSearchField(
                          controller: _search,
                          onChanged: (v) => setState(() => _query = v),
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                          child: SoftFullscreenBracket(
                            matches: matches,
                            highlightQuery: _query,
                            onMatchTap: (m) =>
                                openMatchScoreboard(context, m.id),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

/// Bracket card with room to breathe on a full page.
class SoftFullscreenBracket extends StatelessWidget {
  final List<LiveMatch> matches;
  final String highlightQuery;
  final ValueChanged<LiveMatch>? onMatchTap;

  const SoftFullscreenBracket({
    super.key,
    required this.matches,
    this.highlightQuery = '',
    this.onMatchTap,
  });

  @override
  Widget build(BuildContext context) {
    return BwfKnockoutBracket(
      matches: matches,
      highlightQuery: highlightQuery,
      onMatchTap: onMatchTap,
    );
  }
}

/// Compact expand control used next to knockout section titles.
class KnockoutBracketExpandButton extends StatelessWidget {
  final String tournamentId;
  final LeaderboardCategory category;
  final String title;
  final bool enabled;

  const KnockoutBracketExpandButton({
    super.key,
    required this.tournamentId,
    required this.category,
    required this.title,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: enabled
          ? () => openKnockoutBracketFullscreen(
                context,
                tournamentId: tournamentId,
                category: category,
                title: title,
              )
          : null,
      icon: const Icon(Icons.open_in_full, size: 18),
      label: const Text('Full screen'),
    );
  }
}
