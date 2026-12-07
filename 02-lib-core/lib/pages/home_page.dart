import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final featured = MockDb.players;

    return AppScaffold(
      body: PageWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SoftCard(
              padding: const EdgeInsets.fromLTRB(28, 36, 28, 32),
              child: Column(
                children: [
                  Text(
                    'Find players. Track rankings. Own your game.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'sports1 is a RankedIn-style platform for racket sports — player profiles, skill, rankings, match history, opponents, events and club memberships.',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(color: AppColors.textSecondary, height: 1.45),
                  ),
                  const SizedBox(height: 22),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search Players, Events, Clubs',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onSubmitted: (q) {
                        if (q.trim().isEmpty) return;
                        context
                            .go('/search?q=${Uri.encodeComponent(q.trim())}');
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      PillButton(
                          label: 'Padel',
                          background: Color(0xFFF4F4F5),
                          foreground: AppColors.blue),
                      PillButton(label: 'Tournaments'),
                      PillButton(label: 'Club League'),
                      PillButton(label: 'Rankings'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Featured players',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 12),
            if (featured.isEmpty)
              SoftCard(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Player rankings will appear here after matches are played on sports1.',
                  style: TextStyle(color: AppColors.textSecondary, height: 1.4),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 900
                      ? 3
                      : (constraints.maxWidth >= 560 ? 2 : 1);
                  final width = (constraints.maxWidth - (cols - 1) * 12) / cols;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final p in featured)
                        SizedBox(
                          width: width,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () =>
                                context.go('/player/${p.id}/${p.slug}/info'),
                            child: SoftCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  InitialsAvatar(
                                      initials: p.initials, size: 56),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.fullName,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.navy,
                                          ),
                                        ),
                                        Text(
                                          '${p.countryFlag} ${p.city} · ${p.sport}',
                                          style: TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 12,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Skill ${p.skillLevel.toStringAsFixed(2)}',
                                          style: TextStyle(
                                            color: AppColors.green,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(Icons.chevron_right,
                                      color: AppColors.textSecondary),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }
}
