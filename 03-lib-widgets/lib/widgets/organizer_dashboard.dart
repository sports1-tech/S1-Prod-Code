import 'package:flutter/material.dart';

import '../models/registration_kyc.dart';
import '../models/tournament_models.dart';
import '../models/withdrawal_notice.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'organizer_attendance_list.dart';

enum _Focus { all, received, awaiting, withdrawals, waitlist, tubes }

/// Registrations and money for the signed-in organiser's events.
class OrganizerDashboard extends StatefulWidget {
  final List<Tournament> tournaments;
  final List<Registration> registrations;

  const OrganizerDashboard({
    super.key,
    required this.tournaments,
    required this.registrations,
  });

  @override
  State<OrganizerDashboard> createState() => _OrganizerDashboardState();
}

class _OrganizerDashboardState extends State<OrganizerDashboard> {
  String? _tournamentId;
  bool _pickedTournament = false;
  LeaderboardCategory? _category;
  _Focus _focus = _Focus.all;

  @override
  Widget build(BuildContext context) {
    final events = _events();
    // Default to the newest event so Attendance List is not hidden behind
    // "All tournaments" — organisers almost always mark one event at a time.
    final tournamentId = events.any((t) => t.id == _tournamentId)
        ? _tournamentId
        : (!_pickedTournament && events.isNotEmpty ? events.first.id : null);
    final categories = _categories(events, tournamentId);
    final category = categories.contains(_category) ? _category : null;
    final rows = _rows(events, tournamentId, category);
    final confirmed = rows.where((r) => r.registration.isConfirmed);
    final received =
        rows.where((r) => r.registration.paymentStatus == PaymentStatus.paid);
    final awaiting = rows
        .where((r) => r.registration.paymentStatus == PaymentStatus.pending);
    final waitlisted = rows.where((r) => r.registration.onWaitlist).toList();
    final focused = switch (_focus) {
      _Focus.all => rows,
      _Focus.received => received.toList(),
      _Focus.awaiting => awaiting.toList(),
      _Focus.withdrawals => const <_Row>[],
      _Focus.waitlist => waitlisted,
      _Focus.tubes => const <_Row>[],
    };
    final byCategory = _byCategory(categories, focused, category);
    final withdrawalRows = _withdrawalRows(events, tournamentId);
    final focusedWithdrawals = _focus == _Focus.withdrawals
        ? withdrawalRows
        : const <WithdrawalNotice>[];
    final tubeStats = _shuttleTubeStats(tournamentId);
    final tubeFeed = _focus == _Focus.tubes && tournamentId != null
        ? AppState.instance.umpireActivityFor([tournamentId]).where(
            (a) => a.$2.kind == 'tube' || a.$2.kind == 'shuttle',
          )
        : const <(LiveMatch, UmpireActionEvent)>[];

    final phone = MediaQuery.sizeOf(context).width < 600;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SoftCard(
          padding: phone
              ? const EdgeInsets.fromLTRB(14, 16, 14, 12)
              : const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Registrations',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Pick a tournament, then mark attendance or review money received.',
                style: TextStyle(color: AppColors.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 16),
              _tournamentPicker(events, tournamentId),
            ],
          ),
        ),
        const SizedBox(height: 16),
        OrganizerAttendanceList(
          tournaments: events,
          registrations: widget.registrations,
          selectedTournamentId: tournamentId,
        ),
        const SizedBox(height: 16),
        SoftCard(
          padding: phone
              ? const EdgeInsets.fromLTRB(14, 16, 14, 12)
              : const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Dashboard',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Registrations and money received. Tap a number or a category to narrow the list.',
                style: TextStyle(color: AppColors.textSecondary, height: 1.4),
              ),
              if (categories.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _chip(
                      'All categories',
                      selected: category == null,
                      onTap: () => setState(() => _category = null),
                    ),
                    for (final c in categories)
                      _chip(
                        c.shortLabel,
                        selected: category == c,
                        onTap: () => setState(
                          () => _category = _category == c ? null : c,
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 900;
              final cards = [
                _metric(
                  label: 'Registrations',
                  value: '${confirmed.length}',
                  caption: awaiting.isEmpty
                      ? 'Confirmed entries'
                      : '${awaiting.length} still awaiting payment',
                  color: AppColors.ink,
                  selected: _focus == _Focus.all,
                  onTap: () => setState(() => _focus = _Focus.all),
                ),
                _metric(
                  label: 'Amount received',
                  value: _money(received.fold(0, (s, r) => s + r.paidPaise)),
                  caption: received.isEmpty
                      ? 'No paid entries yet'
                      : '${received.length} paid'
                          '${confirmed.length - received.length == 0 ? '' : ' · ${confirmed.length - received.length} free'}',
                  color: AppColors.courtDark,
                  selected: _focus == _Focus.received,
                  onTap: () => setState(() => _focus = _Focus.received),
                ),
                _metric(
                  label: 'Awaiting payment',
                  value:
                      _money(awaiting.fold(0, (s, r) => s + r.expectedPaise)),
                  caption: awaiting.isEmpty
                      ? 'Nothing pending'
                      : '${awaiting.length} pending',
                  color: const Color(0xFFB45309),
                  selected: _focus == _Focus.awaiting,
                  onTap: () => setState(() => _focus = _Focus.awaiting),
                ),
                _metric(
                  label: 'Waitlist',
                  value: '${waitlisted.length}',
                  caption: waitlisted.isEmpty
                      ? 'No waitlisted players'
                      : 'By category below',
                  color: const Color(0xFF1D4ED8),
                  selected: _focus == _Focus.waitlist,
                  onTap: () => setState(() => _focus = _Focus.waitlist),
                ),
                _metric(
                  label: 'Withdrawals',
                  value: '${withdrawalRows.length}',
                  caption: withdrawalRows.isEmpty
                      ? 'No withdrawals yet'
                      : 'Players who left',
                  color: AppColors.live,
                  selected: _focus == _Focus.withdrawals,
                  onTap: () => setState(() => _focus = _Focus.withdrawals),
                ),
                _metric(
                  label: 'Shuttle tubes',
                  value: tournamentId == null ? '—' : '${tubeStats.tubes}',
                  caption: tournamentId == null
                      ? 'Select a tournament'
                      : tubeStats.tubes == 0
                          ? (tubeStats.shuttles == 0
                              ? 'No tubes logged yet'
                              : '${tubeStats.shuttles} shuttle change'
                                  '${tubeStats.shuttles == 1 ? '' : 's'}')
                          : '${tubeStats.shuttles} shuttle change'
                              '${tubeStats.shuttles == 1 ? '' : 's'}'
                              ' · this event',
                  color: const Color(0xFF0EA5E9),
                  selected: _focus == _Focus.tubes,
                  onTap: () => setState(() => _focus = _Focus.tubes),
                ),
              ];
              if (!wide) {
                return Column(
                  children: [
                    for (var row = 0; row < cards.length; row += 2) ...[
                      if (row > 0) const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: cards[row]),
                          const SizedBox(width: 10),
                          Expanded(
                            child: row + 1 < cards.length
                                ? cards[row + 1]
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ],
                  ],
                );
              }
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final card in cards)
                    SizedBox(
                      width: (constraints.maxWidth - 20) / 3,
                      child: card,
                    ),
                ],
              );
            },
          ),
          if (byCategory.isNotEmpty &&
              _focus != _Focus.withdrawals &&
              _focus != _Focus.tubes) ...[
            const SizedBox(height: 22),
            Text(
              _focus == _Focus.waitlist
                  ? 'Waitlist by category'
                  : 'By category',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 2),
            Text(
              _focus == _Focus.awaiting
                  ? 'Amounts still due'
                  : _focus == _Focus.waitlist
                      ? 'Players queued when the category was full'
                      : 'Amounts already received',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 10),
            for (final row in byCategory)
              _categoryBar(row, byCategory.first.count, category),
          ],
              const SizedBox(height: 8),
              if (_focus == _Focus.withdrawals)
                _latestWithdrawals(focusedWithdrawals, events)
              else if (_focus == _Focus.waitlist)
                _latestWaitlist(focused)
              else if (_focus == _Focus.tubes)
                _latestTubes(tubeFeed.toList(), tournamentId)
              else
                _latest(focused),
            ],
          ),
        ),
      ],
    );
  }

  List<WithdrawalNotice> _withdrawalRows(
    List<Tournament> events,
    String? tournamentId,
  ) {
    final ids = {for (final t in events) t.id};
    final out = <WithdrawalNotice>[];
    for (final w in AppState.instance.withdrawals) {
      if (!ids.contains(w.tournamentId)) continue;
      if (tournamentId != null && w.tournamentId != tournamentId) continue;
      out.add(w);
    }
    out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  /// Tube / shuttle opens logged by umpires for one tournament only.
  ({int tubes, int shuttles}) _shuttleTubeStats(String? tournamentId) {
    if (tournamentId == null) return (tubes: 0, shuttles: 0);
    var tubes = 0;
    var shuttles = 0;
    for (final (_, event)
        in AppState.instance.umpireActivityFor([tournamentId])) {
      if (event.kind == 'tube') tubes++;
      if (event.kind == 'shuttle') shuttles++;
    }
    return (tubes: tubes, shuttles: shuttles);
  }

  List<Tournament> _events() {
    final list = List<Tournament>.from(widget.tournaments);
    list.sort((a, b) => b.start.compareTo(a.start));
    return list;
  }

  List<LeaderboardCategory> _categories(
    List<Tournament> events,
    String? tournamentId,
  ) {
    final seen = <LeaderboardCategory>{};
    for (final t in events) {
      if (tournamentId != null && t.id != tournamentId) continue;
      seen.addAll(t.categories);
    }
    for (final r in widget.registrations) {
      if (tournamentId != null && r.tournamentId != tournamentId) continue;
      if (events.any((t) => t.id == r.tournamentId)) seen.add(r.category);
    }
    final list = seen.toList()..sort((a, b) => a.label.compareTo(b.label));
    return list;
  }

  List<_Row> _rows(
    List<Tournament> events,
    String? tournamentId,
    LeaderboardCategory? category,
  ) {
    final byId = {for (final t in events) t.id: t};
    final out = <_Row>[];
    for (final r in widget.registrations) {
      final t = byId[r.tournamentId];
      if (t == null) continue;
      if (tournamentId != null && t.id != tournamentId) continue;
      if (category != null && r.category != category) continue;
      if (r.paymentStatus == PaymentStatus.failed) continue;
      out.add(_Row(registration: r, tournament: t));
    }
    out.sort((a, b) =>
        b.registration.registeredAt.compareTo(a.registration.registeredAt));
    return out;
  }

  List<_CategoryStat> _byCategory(
    List<LeaderboardCategory> categories,
    List<_Row> rows,
    LeaderboardCategory? category,
  ) {
    final stats = <_CategoryStat>[];
    for (final c in categories) {
      final mine = rows.where((r) => r.registration.category == c).toList();
      if (category != null && c != category && mine.isEmpty) continue;
      stats.add(_CategoryStat(
        category: c,
        count: mine.length,
        paise: mine.fold(0, (sum, r) {
          if (_focus == _Focus.awaiting) return sum + r.expectedPaise;
          return r.registration.paymentStatus == PaymentStatus.paid
              ? sum + r.paidPaise
              : sum;
        }),
      ));
    }
    stats.sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      if (byCount != 0) return byCount;
      return a.category.label.compareTo(b.category.label);
    });
    return stats;
  }

  Widget _tournamentPicker(List<Tournament> events, String? tournamentId) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: tournamentId,
          isExpanded: true,
          borderRadius: BorderRadius.circular(12),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('All tournaments'),
            ),
            for (final t in events)
              DropdownMenuItem<String?>(
                value: t.id,
                child: Text(t.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (id) => setState(() {
            _pickedTournament = true;
            _tournamentId = id;
            _category = null;
          }),
        ),
      ),
    );
  }

  Widget _chip(String label,
      {required bool selected, required VoidCallback onTap}) {
    return Material(
      color: selected ? AppColors.ink : AppColors.surfaceMuted,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }

  Widget _metric({
    required String label,
    required String value,
    required String caption,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? color.withValues(alpha: 0.08) : AppColors.surfaceMuted,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? color : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w900,
                    fontSize: 26,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                caption,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _categoryBar(
    _CategoryStat stat,
    int maxCount,
    LeaderboardCategory? category,
  ) {
    final selected = category == stat.category;
    final fraction = maxCount <= 0 ? 0.0 : stat.count / maxCount;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => setState(
          () => _category = selected ? null : stat.category,
        ),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      stat.category.label,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: selected ? AppColors.courtDark : AppColors.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    '${stat.count}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 88,
                    child: Text(
                      _money(stat.paise),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: fraction.clamp(0, 1),
                  minHeight: 6,
                  backgroundColor: const Color(0xFFE8EEF2),
                  color: selected ? AppColors.courtDark : AppColors.court,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _latestTubes(
    List<(LiveMatch, UmpireActionEvent)> feed,
    String? tournamentId,
  ) {
    final latest = feed.take(16).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        const Text(
          'Shuttle & tube log',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        const SizedBox(height: 4),
        Text(
          tournamentId == null
              ? 'Pick one tournament above to track tubes for that event only.'
              : 'Umpire calls for this tournament. Counts are not combined across events.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        if (tournamentId == null)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Select a tournament to see shuttle tubes.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else if (latest.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No shuttle or tube changes logged yet for this tournament.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          for (final (match, event) in latest)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: event.kind == 'tube'
                          ? const Color(0xFFDCFCE7)
                          : const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      event.kind == 'tube'
                          ? Icons.inventory_2_outlined
                          : Icons.sports_tennis,
                      size: 18,
                      color: event.kind == 'tube'
                          ? const Color(0xFF15803D)
                          : const Color(0xFF0369A1),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          event.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (match.court.trim().isNotEmpty) match.court,
                            '${match.teamA} vs ${match.teamB}',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    Fmt.dateShort(event.at.toLocal()),
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  Widget _latestWaitlist(List<_Row> rows) {
    final latest = rows.take(12).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        const Text(
          'Waitlisted players',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        const SizedBox(height: 4),
        Text(
          'Players queued when the category was full.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        if (latest.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No one on the waitlist for this filter.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          for (final row in latest)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.registration.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${row.registration.category.shortLabel} · '
                          '${row.tournament.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _statusPill(row),
                ],
              ),
            ),
      ],
    );
  }

  Widget _latestWithdrawals(
    List<WithdrawalNotice> notices,
    List<Tournament> events,
  ) {
    final byId = {for (final t in events) t.id: t};
    final latest = notices.take(12).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        const Text(
          'Withdrawals — Accept or Reject refund',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        const SizedBox(height: 4),
        Text(
          'Accept notifies the player that their refund is approved. '
          'Reject notifies them that it was declined.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        if (latest.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No withdrawals for this filter.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          for (final w in latest)
            _DashboardWithdrawalRow(
              notice: w,
              tournamentName: byId[w.tournamentId]?.name ?? 'Tournament',
            ),
      ],
    );
  }

  Widget _latest(List<_Row> rows) {
    final latest = rows.take(6).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        const Text(
          'Latest entries',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        const SizedBox(height: 8),
        if (latest.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No entries for this filter.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          for (final row in latest)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.registration.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${row.registration.category.shortLabel} · ${row.tournament.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _statusPill(row),
                ],
              ),
            ),
      ],
    );
  }

  Widget _statusPill(_Row row) {
    final waitlisted = row.registration.onWaitlist;
    final status = row.registration.paymentStatus;
    final pending = status == PaymentStatus.pending;
    final paid = status == PaymentStatus.paid;
    final bg = waitlisted
        ? const Color(0xFFEFF6FF)
        : pending
            ? const Color(0xFFFFF7ED)
            : paid
                ? const Color(0xFFDDF3E6)
                : const Color(0xFFF1F5F9);
    final fg = waitlisted
        ? const Color(0xFF1D4ED8)
        : pending
            ? const Color(0xFFB45309)
            : paid
                ? const Color(0xFF1C7A4B)
                : AppColors.ink;
    final payLabel = pending
        ? 'Due ${_money(row.expectedPaise)}'
        : paid
            ? _money(row.paidPaise)
            : 'Free';
    final label = waitlisted ? 'Waitlist · $payLabel' : payLabel;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 12),
      ),
    );
  }
}

class _DashboardWithdrawalRow extends StatefulWidget {
  final WithdrawalNotice notice;
  final String tournamentName;

  const _DashboardWithdrawalRow({
    required this.notice,
    required this.tournamentName,
  });

  @override
  State<_DashboardWithdrawalRow> createState() =>
      _DashboardWithdrawalRowState();
}

class _DashboardWithdrawalRowState extends State<_DashboardWithdrawalRow> {
  bool _busy = false;

  Future<void> _decide(WithdrawalStatus decision) async {
    if (_busy) return;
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${w.category.isEmpty ? 'Entry' : w.category} · '
                      '${widget.tournamentName} · ${w.statusLabel}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                Fmt.dateShort(w.createdAt),
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          if (w.isPending) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed:
                        _busy ? null : () => _decide(WithdrawalStatus.rejected),
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed:
                        _busy ? null : () => _decide(WithdrawalStatus.accepted),
                    child: const Text('Accept'),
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

class _Row {
  final Registration registration;
  final Tournament tournament;

  const _Row({required this.registration, required this.tournament});

  int get paidPaise => registration.displayPaidPaise;

  int get expectedPaise => registration.displayExpectedPaise(
        tournament.feeFor(registration.category),
      );
}

class _CategoryStat {
  final LeaderboardCategory category;
  final int count;
  final int paise;

  const _CategoryStat({
    required this.category,
    required this.count,
    required this.paise,
  });
}

String _money(int paise) {
  final negative = paise < 0;
  final value = paise.abs();
  final rupees = value ~/ 100;
  final cents = value % 100;
  final text = _group(rupees);
  final amount =
      cents == 0 ? text : '$text.${cents.toString().padLeft(2, '0')}';
  return '${negative ? '-' : ''}₹$amount';
}

String _group(int n) {
  final digits = n.toString();
  if (digits.length <= 3) return digits;
  final tail = digits.substring(digits.length - 3);
  var head = digits.substring(0, digits.length - 3);
  final parts = <String>[];
  while (head.length > 2) {
    parts.insert(0, head.substring(head.length - 2));
    head = head.substring(0, head.length - 2);
  }
  if (head.isNotEmpty) parts.insert(0, head);
  return '${parts.join(',')},$tail';
}
