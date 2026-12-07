import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../models/withdrawal_notice.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Organiser Withdrawals desk: Accept (refund approved) / Reject (refund declined).
class TournamentWithdrawalsPanel extends StatelessWidget {
  final Tournament tournament;

  const TournamentWithdrawalsPanel({super.key, required this.tournament});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final notices = AppState.instance.withdrawals
            .where((w) => w.tournamentId == tournament.id)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        final pending = notices.where((w) => w.isPending).length;

        return SoftCard(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Withdrawals',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                pending == 0
                    ? 'Review player withdrawals and approve or decline refunds. '
                        'Players are messaged when you decide.'
                    : '$pending awaiting your Accept or Reject decision.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              if (notices.isEmpty)
                const EmptyStateBox(
                  'No withdrawals for this tournament yet.',
                )
              else
                for (final w in notices) ...[
                  _WithdrawalCard(notice: w),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        );
      },
    );
  }
}

class _WithdrawalCard extends StatefulWidget {
  final WithdrawalNotice notice;

  const _WithdrawalCard({required this.notice});

  @override
  State<_WithdrawalCard> createState() => _WithdrawalCardState();
}

class _WithdrawalCardState extends State<_WithdrawalCard> {
  bool _busy = false;

  Future<void> _decide(WithdrawalStatus decision) async {
    if (_busy) return;
    final label = decision == WithdrawalStatus.accepted
        ? 'Approve refund for ${widget.notice.playerName}?'
        : 'Decline refund for ${widget.notice.playerName}?';
    final detail = decision == WithdrawalStatus.accepted
        ? 'They will be told their refund has been approved and will reach them shortly.'
        : 'They will be told the refund was not approved.';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              decision == WithdrawalStatus.accepted ? 'Accept' : 'Reject',
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final err = await AppState.instance.resolveWithdrawal(
      noticeId: widget.notice.id,
      decision: decision,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          err ??
              (decision == WithdrawalStatus.accepted
                  ? 'Refund approved — player notified'
                  : 'Refund declined — player notified'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.notice;
    final amount = w.amountPaidPaise > 0
        ? '₹${(w.amountPaidPaise / 100).toStringAsFixed(w.amountPaidPaise % 100 == 0 ? 0 : 2)}'
        : (w.paymentStatus == 'free' ? 'Free entry' : 'Amount not recorded');
    final statusColor = switch (w.status) {
      WithdrawalStatus.pending => const Color(0xFFB45309),
      WithdrawalStatus.accepted => const Color(0xFF15803D),
      WithdrawalStatus.rejected => AppColors.live,
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      w.playerName,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (w.category.isNotEmpty) w.category,
                        Fmt.dateShort(w.createdAt),
                        amount,
                      ].join(' · '),
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (w.phone.isNotEmpty || w.email.isNotEmpty)
                      Text(
                        [
                          if (w.phone.isNotEmpty) w.phone,
                          if (w.email.isNotEmpty) w.email,
                        ].join(' · '),
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  w.statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
          if (w.isPending) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _decide(WithdrawalStatus.rejected),
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _decide(WithdrawalStatus.accepted),
                    child: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Accept'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
