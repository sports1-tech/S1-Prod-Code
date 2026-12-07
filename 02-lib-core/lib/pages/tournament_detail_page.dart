import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../models/tournament_models.dart';
import '../widgets/app_shell.dart';
import '../widgets/tournament_hub.dart';
import '../widgets/tournament_public_page.dart';
import '../widgets/tournament_share_gate.dart';
import '../widgets/venue_change_notice.dart';

/// Public tournament page. Draws and standings stay on the existing hub
/// when the link asks for them (`?tab=bracket`, standing, teams, matches).
class TournamentDetailPage extends StatelessWidget {
  final String tournamentId;
  final String? initialTab;
  final String? initialCategory;

  const TournamentDetailPage({
    super.key,
    required this.tournamentId,
    this.initialTab,
    this.initialCategory,
  });

  bool get _drawTab {
    if (initialTab == null || initialTab!.isEmpty) return false;
    final tab = TournamentHubTabX.parse(initialTab);
    return tab != TournamentHubTab.overview;
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      fillViewport: true,
      showFooter: false,
      body: TournamentShareGate(
        tournamentId: tournamentId,
        builder: (context, t) {
          final page = _drawTab
              ? _DrawBoard(
                  tournament: t,
                  initialTab: TournamentHubTabX.parse(initialTab),
                  initialCategory: initialCategory == null
                      ? null
                      : LeaderboardCategoryX.parse(initialCategory),
                )
              : TournamentPublicPage(
                  tournament: t,
                  openOrganiser: initialTab == 'organiser',
                );
          return VenueChangeNotice(
            tournamentId: t.id,
            child: page,
          );
        },
      ),
    );
  }
}

class _DrawBoard extends StatelessWidget {
  final Tournament tournament;
  final TournamentHubTab initialTab;
  final LeaderboardCategory? initialCategory;

  const _DrawBoard({
    required this.tournament,
    required this.initialTab,
    required this.initialCategory,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: AppColors.surface,
          child: SizedBox(
            height: 52,
            child: Row(
              children: [
                IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  onPressed: () => AppBackButton.goBack(
                    context,
                    fallback: '/tournament/${tournament.id}',
                  ),
                  icon: const Icon(Icons.arrow_back),
                ),
                Expanded(
                  child: Text(
                    initialTab == TournamentHubTab.teams
                        ? 'Players'
                        : 'Scores, draws & standings',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: TournamentHub(
                  tournament: tournament,
                  initialTab: initialTab,
                  initialCategory: initialCategory,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
