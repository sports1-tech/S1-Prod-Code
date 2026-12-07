import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';
import 'common.dart';

enum PlayerTab { info, skill, ranking, matches, opponents, events, memberships }

extension PlayerTabX on PlayerTab {
  String get label => switch (this) {
        PlayerTab.info => 'INFO',
        PlayerTab.skill => 'Skill',
        PlayerTab.ranking => 'Ranking',
        PlayerTab.matches => 'Matches',
        PlayerTab.opponents => 'Opponents',
        PlayerTab.events => 'Events',
        PlayerTab.memberships => 'Memberships',
      };

  String get path => name;
}

class PlayerTabBar extends StatelessWidget {
  final Player player;
  final PlayerTab active;

  const PlayerTabBar({super.key, required this.player, required this.active});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            for (final tab in PlayerTab.values)
              _TabChip(
                label: tab.label,
                selected: tab == active,
                onTap: () => Router.neglect(
                  context,
                  () => context
                      .go('/player/${player.id}/${player.slug}/${tab.path}'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TabChip(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? AppColors.blue : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppColors.blue : AppColors.indigo,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class PlayerHeader extends StatelessWidget {
  final Player player;
  final PlayerTab tab;

  const PlayerHeader({super.key, required this.player, required this.tab});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final stacked = width < 820;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${player.fullName} › ${tab.label == 'INFO' ? 'Info' : tab.label}',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 18),
        if (stacked)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Identity(player: player),
              const SizedBox(height: 16),
              SkillLevelCard(player: player),
            ],
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _Identity(player: player)),
              const SizedBox(width: 24),
              SizedBox(width: 280, child: SkillLevelCard(player: player)),
            ],
          ),
      ],
    );
  }
}

class _Identity extends StatelessWidget {
  final Player player;

  const _Identity({required this.player});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InitialsAvatar(initials: player.initials, size: 100),
        const SizedBox(width: 18),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (player.isPro)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF9AA3C2),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'PRO',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  PillButton(
                    label: '+ Follow',
                    background: AppColors.surfaceMuted,
                    onTap: () {},
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                player.fullName,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${player.countryFlag}  ID: ${player.id}',
                      style: TextStyle(color: AppColors.textSecondary)),
                  Text('Age: ${player.age}',
                      style: TextStyle(color: AppColors.textSecondary)),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.sports_tennis,
                          size: 16, color: AppColors.textSecondary),
                      const SizedBox(width: 4),
                      Text(player.sport,
                          style:
                              TextStyle(color: AppColors.textSecondary)),
                    ],
                  ),
                  Text(player.city,
                      style: TextStyle(color: AppColors.textSecondary)),
                ],
              ),
              const SizedBox(height: 14),
              PillButton(
                label: 'send message',
                icon: Icons.mail_outline,
                background: const Color(0xFFE8E4F8),
                foreground: AppColors.navy,
                onTap: () {},
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class SkillLevelCard extends StatelessWidget {
  final Player player;

  const SkillLevelCard({super.key, required this.player});

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Skill level',
              style: TextStyle(
                color: AppColors.navy,
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 110,
            width: 110,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  height: 110,
                  width: 110,
                  child: CircularProgressIndicator(
                    value: (player.skillLevel / 40).clamp(0.05, 1),
                    strokeWidth: 10,
                    backgroundColor: AppColors.surfaceMuted,
                    color: AppColors.green,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      player.skillLevel.toStringAsFixed(2),
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    Text(
                      'points',
                      style: TextStyle(
                          fontSize: 11, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            player.isPro
                ? 'PRO skill tracking active'
                : 'What is your Skill level?',
            textAlign: TextAlign.center,
            style:
                TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          if (!player.isPro) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {},
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.orange,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Upgrade to PRO'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
