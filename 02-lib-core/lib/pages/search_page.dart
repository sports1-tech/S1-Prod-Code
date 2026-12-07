import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../data/mock_data.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';

class SearchPage extends StatelessWidget {
  final String query;

  const SearchPage({super.key, required this.query});

  @override
  Widget build(BuildContext context) {
    final results = MockDb.search(query);

    return AppScaffold(
      body: PageWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Search results for "$query"',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              '${results.length} player${results.length == 1 ? '' : 's'} found',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 18),
            SoftCard(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
              child: results.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: EmptyStateBox('No players matched your search'),
                    )
                  : Column(
                      children: [
                        for (final p in results)
                          ListTile(
                            leading: InitialsAvatar(initials: p.initials, size: 44),
                            title: Text(
                              p.fullName,
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            subtitle: Text(
                              '${p.countryFlag} ID: ${p.id} · ${p.city} · Skill ${p.skillLevel.toStringAsFixed(2)}',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.go('/player/${p.id}/${p.slug}/info'),
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }
}
