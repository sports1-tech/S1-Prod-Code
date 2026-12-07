import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../common.dart';

class MembershipsTab extends StatelessWidget {
  final List<Membership> memberships;

  const MembershipsTab({super.key, required this.memberships});

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Memberships'),
          const SizedBox(height: 8),
          Text(
            'Clubs this player belongs to',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          if (memberships.isEmpty)
            const EmptyStateBox('No memberships yet')
          else
            for (final m in memberships) ...[
              _MembershipCard(m),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class _MembershipCard extends StatelessWidget {
  final Membership membership;

  const _MembershipCard(this.membership);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          InitialsAvatar(
            initials: membership.initials,
            size: 52,
            background: AppColors.navy,
            foreground: Colors.white,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  membership.clubName,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  membership.location,
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  '${membership.role} · since ${membership.memberSince}',
                  style: TextStyle(
                    color: AppColors.indigo,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: AppColors.textSecondary),
        ],
      ),
    );
  }
}
