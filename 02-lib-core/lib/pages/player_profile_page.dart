import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';
import '../widgets/player_header.dart';
import '../widgets/tabs/events_tab.dart';
import '../widgets/tabs/info_tab.dart';
import '../widgets/tabs/matches_tab.dart';
import '../widgets/tabs/memberships_tab.dart';
import '../widgets/tabs/opponents_tab.dart';
import '../widgets/tabs/ranking_tab.dart';
import '../widgets/tabs/skill_tab.dart';

class PlayerProfilePage extends StatelessWidget {
  final String playerId;
  final PlayerTab tab;

  const PlayerProfilePage({
    super.key,
    required this.playerId,
    required this.tab,
  });

  @override
  Widget build(BuildContext context) {
    final player = MockDb.playerById(playerId);
    if (player == null) {
      return AppScaffold(
        body: PageWidth(
          child: SoftCard(
            padding: const EdgeInsets.all(40),
            child: Column(
              children: [
                Text(
                  '404',
                  style: TextStyle(
                    fontSize: 64,
                    fontWeight: FontWeight.w900,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Player not found',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  'The player you are looking for does not exist or has been moved.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => context.go('/'),
                  child: const Text('Back to home'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget content = switch (tab) {
      PlayerTab.info => InfoTab(player: player),
      PlayerTab.skill => SkillTab(player: player),
      PlayerTab.ranking => RankingTab(rankings: MockDb.rankingsFor(player.id)),
      PlayerTab.matches => MatchesTab(matches: MockDb.matchesFor(player.id)),
      PlayerTab.opponents => OpponentsTab(opponents: MockDb.opponentsFor(player.id)),
      PlayerTab.events => EventsTab(events: MockDb.eventsFor(player.id)),
      PlayerTab.memberships =>
        MembershipsTab(memberships: MockDb.membershipsFor(player.id)),
    };

    return Scaffold(
      body: Column(
        children: [
          const AppNavbar(),
          PlayerTabBar(player: player, active: tab),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: PageWidth(
                    child: Column(
                      children: [
                        const AdBannerPlaceholder(),
                        PlayerHeader(player: player, tab: tab),
                        const SizedBox(height: 20),
                        content,
                        const SizedBox(height: 28),
                      ],
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: AppFooter()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
