import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/registration_kyc.dart';
import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/download_file.dart';
import '../utils/open_url.dart';
import '../utils/participant_export.dart';
import '../utils/upi_payment.dart';
import 'common.dart';

enum _PaymentFilter { all, pending, confirmed }

/// Organizer payment validation dashboard for offline UPI tournaments.
class OrganizerPaymentsPanel extends StatefulWidget {
  final Tournament tournament;
  final List<Registration> allRegs;

  const OrganizerPaymentsPanel({
    super.key,
    required this.tournament,
    required this.allRegs,
  });

  @override
  State<OrganizerPaymentsPanel> createState() => _OrganizerPaymentsPanelState();
}

class _OrganizerPaymentsPanelState extends State<OrganizerPaymentsPanel> {
  _PaymentFilter _filter = _PaymentFilter.all;

  Tournament get t => widget.tournament;

  List<Registration> get _pending => widget.allRegs
      .where((r) => r.paymentStatus == PaymentStatus.pending)
      .toList()
    ..sort((a, b) => b.registeredAt.compareTo(a.registeredAt));

  List<Registration> get _confirmed => widget.allRegs
      .where((r) => r.isConfirmed && t.feeFor(r.category) > 0)
      .toList()
    ..sort((a, b) => b.registeredAt.compareTo(a.registeredAt));

  List<Registration> get _visible {
    return switch (_filter) {
      _PaymentFilter.pending => _pending,
      _PaymentFilter.confirmed => _confirmed,
      _PaymentFilter.all => [
          ..._pending,
          ..._confirmed,
        ]..sort((a, b) => b.registeredAt.compareTo(a.registeredAt)),
    };
  }

  void _exportCsv() {
    final confirmed = widget.allRegs.where((r) => r.isConfirmed).toList();
    if (confirmed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No confirmed participants to export'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final byCategory = registrationsByCategory(
      tournament: t,
      registrations: confirmed,
      confirmedOnly: true,
    );
    final base = participantExportBasename(t.name);
    try {
      downloadBytes(
        filename: '${base}_participants.csv',
        bytes: buildParticipantsCsvBytes(byCategory: byCategory),
        mimeType: 'text/csv',
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('CSV downloaded'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not download file: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _exportButtons() {
    return OutlinedButton.icon(
      onPressed: _exportCsv,
      icon: const Icon(Icons.download_outlined, size: 18),
      label: const Text('Download CSV'),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!t.hasPaidEntry) {
      final free = widget.allRegs.where((r) => r.isConfirmed).toList();
      final byCategory = registrationsByCategory(
        tournament: t,
        registrations: free,
        confirmedOnly: true,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Registrations',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            'Download participant names by category as a CSV file.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 12),
          _exportButtons(),
          const SizedBox(height: 12),
          SoftCard(
            child: free.isEmpty
                ? const EmptyStateBox('No registrations yet.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final entry in byCategory.entries) ...[
                        Text(
                          '${entry.key.shortLabel} · ${entry.key.label} '
                          '(${entry.value.length})',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (entry.value.isEmpty)
                          Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Text(
                              'No participants',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final r in entry.value)
                                  Chip(
                                    label: Text(
                                      r.seed == null
                                          ? r.displayName
                                          : 'S${r.seed} · ${r.displayName}',
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      );
    }

    final summary = AppState.instance.paymentSummaryFor(t.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Payments & registrations',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColors.navy,
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          'Entry fees are collected with Razorpay into the sports1 account. '
          'Download confirmed names by category as a CSV file.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 12),
        _exportButtons(),
        if (t.hostUpiId.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(Icons.account_balance_wallet_outlined,
                    size: 18, color: AppColors.court),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Receiving payments on ${t.hostUpiId}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          if (t.hostPaymentQrDataUrl != null &&
              t.hostPaymentQrDataUrl!.isNotEmpty) ...[
            const SizedBox(height: 10),
            SoftCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      t.hostPaymentQrDataUrl!,
                      height: 72,
                      width: 72,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Your payment QR is shown to players at registration.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
        const SizedBox(height: 14),
        _SummaryCard(
          confirmedPaise: summary.confirmedPaise,
          pendingPaise: summary.pendingPaise,
          confirmedCount: summary.confirmedCount,
          pendingCount: summary.pendingCount,
          feeLabel: t.entryFeeLabel,
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _FilterChip(
              label: 'All (${_pending.length + _confirmed.length})',
              selected: _filter == _PaymentFilter.all,
              onTap: () => setState(() => _filter = _PaymentFilter.all),
            ),
            _FilterChip(
              label: 'Pending (${_pending.length})',
              selected: _filter == _PaymentFilter.pending,
              onTap: () => setState(() => _filter = _PaymentFilter.pending),
            ),
            _FilterChip(
              label: 'Confirmed (${_confirmed.length})',
              selected: _filter == _PaymentFilter.confirmed,
              onTap: () => setState(() => _filter = _PaymentFilter.confirmed),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_filter == _PaymentFilter.all || _filter == _PaymentFilter.pending)
          if (_pending.isNotEmpty) ...[
            SoftCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Awaiting verification',
                    style: TextStyle(
                        fontWeight: FontWeight.w800, color: AppColors.navy),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Newest first — check amount, note, and UTR in your UPI app.',
                    style: TextStyle(
                        color: AppColors.textSecondary, fontSize: 12.5),
                  ),
                  const SizedBox(height: 14),
                  for (final r in _pending) ...[
                    _PendingTile(
                      tournament: t,
                      registration: r,
                      duplicateUtr: _isDuplicateUtr(r),
                    ),
                    if (r != _pending.last) const Divider(height: 28),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
        if (_filter == _PaymentFilter.all ||
            _filter == _PaymentFilter.confirmed)
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Confirmed payments (${_confirmed.length})',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: AppColors.navy),
                ),
                const SizedBox(height: 12),
                if (_confirmed.isEmpty)
                  const EmptyStateBox('No confirmed payments yet.')
                else
                  for (final r in _confirmed) ...[
                    _ConfirmedRow(tournament: t, registration: r),
                    if (r != _confirmed.last) const Divider(height: 20),
                  ],
              ],
            ),
          ),
        if (_visible.isEmpty && _filter != _PaymentFilter.all)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: EmptyStateBox('Nothing in this filter.'),
          ),
      ],
    );
  }

  bool _isDuplicateUtr(Registration r) {
    final utr = r.paymentUtr?.trim();
    if (utr == null || utr.isEmpty) return false;
    return AppState.instance
        .registrationsWithUtr(utr)
        .where(
            (x) => !(x.tournamentId == r.tournamentId && x.userId == r.userId))
        .isNotEmpty;
  }
}

class _SummaryCard extends StatelessWidget {
  final int confirmedPaise;
  final int pendingPaise;
  final int confirmedCount;
  final int pendingCount;
  final String feeLabel;

  const _SummaryCard({
    required this.confirmedPaise,
    required this.pendingPaise,
    required this.confirmedCount,
    required this.pendingCount,
    required this.feeLabel,
  });

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Payment summary',
            style:
                TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, c) {
              final stacked = c.maxWidth < 520;
              final tiles = [
                _StatTile(
                  label: 'Collected',
                  value: formatRupeesFromPaise(confirmedPaise),
                  sub: '$confirmedCount confirmed',
                  color: AppColors.green,
                ),
                _StatTile(
                  label: 'Awaiting',
                  value: formatRupeesFromPaise(pendingPaise),
                  sub: '$pendingCount pending',
                  color: const Color(0xFFD97706),
                ),
                _StatTile(
                  label: 'Entry fee',
                  value: feeLabel,
                  sub: '1st → x.1, 2nd → x.3, …',
                  color: AppColors.indigo,
                ),
              ];
              if (stacked) {
                return Column(
                  children: [
                    for (var i = 0; i < tiles.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      tiles[i],
                    ],
                  ],
                );
              }
              return Row(
                children: [
                  for (var i = 0; i < tiles.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: tiles[i]),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final Color color;

  const _StatTile({
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  color: color, fontWeight: FontWeight.w700, fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 20,
              color: AppColors.navy,
            ),
          ),
          Text(sub,
              style: TextStyle(
                  color: AppColors.textSecondary, fontSize: 12)),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.court.withValues(alpha: 0.15),
      checkmarkColor: AppColors.court,
    );
  }
}

class _PendingTile extends StatelessWidget {
  final Tournament tournament;
  final Registration registration;
  final bool duplicateUtr;

  const _PendingTile({
    required this.tournament,
    required this.registration,
    required this.duplicateUtr,
  });

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final kyc = registration.kyc;
    final expected = registration.displayExpectedPaise(
      tournament.feeFor(registration.category),
    );
    final ref = registration.paymentReference ?? '—';
    final utr = registration.paymentUtr ?? '—';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    registration.playerName,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: AppColors.navy,
                    ),
                  ),
                  if (kyc != null)
                    Text(
                      '${kyc.phone} · ${kyc.email} · Age ${kyc.age}',
                      style: TextStyle(
                          color: AppColors.textSecondary, fontSize: 12.5),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    'Submitted ${Fmt.dateTime(registration.registeredAt)}',
                    style: TextStyle(
                        color: AppColors.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (duplicateUtr)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Duplicate UTR',
                  style: TextStyle(
                    color: Color(0xFF991B1B),
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MatchRow(
                label: 'Expected amount',
                value: formatUniqueEntryAmount(expected),
                highlight: true,
                onCopy: () => _copy(context, formatUniqueEntryAmount(expected),
                    'Amount copied'),
              ),
              const SizedBox(height: 8),
              _MatchRow(
                label: 'UPI note (in your app)',
                value: ref,
                onCopy: () => _copy(context, ref, 'Payment note copied'),
              ),
              const SizedBox(height: 8),
              _MatchRow(
                label: 'UTR submitted',
                value: utr,
                onCopy:
                    utr != '—' ? () => _copy(context, utr, 'UTR copied') : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (registration.paymentScreenshotDataUrl != null)
              OutlinedButton.icon(
                onPressed: () => _showScreenshot(context, registration),
                icon: const Icon(Icons.receipt_long, size: 16),
                label: const Text('View screenshot'),
              ),
            OutlinedButton.icon(
              onPressed: tournament.hostUpiId.isEmpty
                  ? null
                  : () {
                      final uri = buildUpiPayUri(
                        payeeAddress: tournament.hostUpiId,
                        payeeName: tournament.organizerName,
                        amountPaise: expected,
                        transactionNote: ref,
                      );
                      openUrl(uri);
                    },
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Sample UPI link'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: ElevatedButton(
                onPressed: duplicateUtr
                    ? null
                    : () {
                        state.confirmRegistrationPayment(
                          tournament.id,
                          registration.userId,
                          category: registration.category,
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content:
                                Text('Confirmed ${registration.playerName}'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                style:
                    ElevatedButton.styleFrom(backgroundColor: AppColors.green),
                child: const Text('Confirm payment'),
              ),
            ),
            const SizedBox(width: 10),
            TextButton(
              onPressed: () {
                state.rejectRegistration(
                  tournament.id,
                  registration.userId,
                  category: registration.category,
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Rejected ${registration.playerName}'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
              style: TextButton.styleFrom(foregroundColor: AppColors.red),
              child: const Text('Reject'),
            ),
          ],
        ),
        if (duplicateUtr)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Another registration already uses this UTR — verify before confirming.',
              style: TextStyle(color: AppColors.red, fontSize: 12.5),
            ),
          ),
      ],
    );
  }

  static Future<void> _copy(
      BuildContext context, String text, String msg) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  static void _showScreenshot(BuildContext context, Registration r) {
    final url = r.paymentScreenshotDataUrl;
    if (url == null) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Payment screenshot — ${r.playerName}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: InteractiveViewer(
                  child: Image.network(url, fit: BoxFit.contain),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _MatchRow extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;
  final VoidCallback? onCopy;

  const _MatchRow({
    required this.label,
    required this.value,
    this.highlight = false,
    this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      color: AppColors.textSecondary, fontSize: 12)),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontWeight: highlight ? FontWeight.w900 : FontWeight.w700,
                  fontSize: highlight ? 18 : 14,
                  color: highlight ? AppColors.navy : AppColors.indigo,
                ),
              ),
            ],
          ),
        ),
        if (onCopy != null)
          IconButton(
            onPressed: onCopy,
            icon: const Icon(Icons.copy, size: 18),
            tooltip: 'Copy',
            visualDensity: VisualDensity.compact,
          ),
      ],
    );
  }
}

class _ConfirmedRow extends StatelessWidget {
  final Tournament tournament;
  final Registration registration;

  const _ConfirmedRow({
    required this.tournament,
    required this.registration,
  });

  @override
  Widget build(BuildContext context) {
    final paid = registration.displayPaidPaise;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: AppColors.buttonBg,
          child: Text(
            registration.playerName.isNotEmpty
                ? registration.playerName[0]
                : '?',
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                registration.playerName,
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: AppColors.navy),
              ),
              Text(
                '${formatUniqueEntryAmount(paid)} · UTR ${registration.paymentUtr ?? '—'}',
                style: TextStyle(
                    color: AppColors.textSecondary, fontSize: 13),
              ),
              if (registration.paymentReference != null)
                Text(
                  'Note: ${registration.paymentReference}',
                  style: TextStyle(
                      color: AppColors.textSecondary, fontSize: 12),
                ),
              Text(
                Fmt.dateTime(registration.registeredAt),
                style: TextStyle(
                    color: AppColors.textSecondary, fontSize: 12),
              ),
            ],
          ),
        ),
        Icon(Icons.check_circle, color: AppColors.green, size: 22),
      ],
    );
  }
}
