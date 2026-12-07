import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'delete_tournament_dialog.dart';
import 'organizer_tour.dart';

/// Forest greens from the organiser dashboard reference.
abstract final class DeskColors {
  static Color get page =>
      AppColors.pick(const Color(0xFFF3F6F4), AppColors.background);
  static const forest = Color(0xFF1B4332);
  static const forestDeep = Color(0xFF0E2A22);
  static const leaf = Color(0xFF2D6A4F);
  static const mint = Color(0xFF74C69D);
  static Color get pale =>
      AppColors.pick(const Color(0xFFE7F6EE), const Color(0xFF173A2C));
  static Color get line =>
      AppColors.pick(const Color(0xFFE6EBE8), AppColors.divider);
  static Color get ink =>
      AppColors.pick(const Color(0xFF14241C), AppColors.textPrimary);
  static Color get muted =>
      AppColors.pick(const Color(0xFF6B7280), AppColors.textSecondary);
  static Color get hatch =>
      AppColors.pick(const Color(0xFFD5DDD8), const Color(0xFF2A3A33));
}

/// Organiser home: KPI cards, a tappable week chart, and the events you host.
class OrganizerHomeBoard extends StatefulWidget {
  final AppState state;
  final List<Tournament> mine;
  final VoidCallback onSeeAll;
  final VoidCallback onOpenEntries;

  const OrganizerHomeBoard({
    super.key,
    required this.state,
    required this.mine,
    required this.onSeeAll,
    required this.onOpenEntries,
  });

  @override
  State<OrganizerHomeBoard> createState() => _OrganizerHomeBoardState();
}

class _OrganizerHomeBoardState extends State<OrganizerHomeBoard> {
  int _day = DateTime.now().weekday % 7;
  int _slice = 0;
  String _query = '';

  List<Registration> get _entries {
    final ids = widget.mine.map((t) => t.id).toSet();
    return widget.state.registrations
        .where((r) => ids.contains(r.tournamentId))
        .toList();
  }

  List<int> _weekCounts() {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: now.weekday % 7));
    final counts = List<int>.filled(7, 0);
    for (final r in _entries) {
      final day = DateTime(
        r.registeredAt.year,
        r.registeredAt.month,
        r.registeredAt.day,
      );
      final index = day.difference(start).inDays;
      if (index >= 0 && index < 7) counts[index]++;
    }
    return counts;
  }

  @override
  Widget build(BuildContext context) {
    final mine = widget.mine;
    final live = mine.where((t) => t.status == TournamentStatus.live).length;
    final completed =
        mine.where((t) => t.status == TournamentStatus.completed).length;
    final upcoming = mine
        .where((t) =>
            t.status == TournamentStatus.upcoming ||
            t.status == TournamentStatus.draft)
        .length;
    final user = widget.state.currentUser;
    final withdrawals = user == null
        ? 0
        : widget.state.withdrawalsForOrganizer(user.id).length;
    final waitlist = user == null
        ? 0
        : widget.state.waitlistForOrganizer(user.id).length;
    final week = _weekCounts();
    final activity =
        widget.state.umpireActivityFor(mine.map((t) => t.id).toList());
    final alerts = activity
        .where((a) =>
            a.$2.isMajor &&
            a.$1.status == LiveMatchStatus.live &&
            DateTime.now().toUtc().difference(a.$2.at) <
                const Duration(minutes: 30))
        .toList();
    final query = _query.trim().toLowerCase();
    final shown = query.isEmpty
        ? mine
        : mine.where((t) => t.name.toLowerCase().contains(query)).toList();
    final phone = MediaQuery.sizeOf(context).width < 720;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Header(
          phone: phone,
          query: _query,
          onQuery: (v) => setState(() => _query = v),
          onCreate: () => context.go('/organizer/select-sport'),
          onSpectator: () => context.go('/organizer/spectator'),
        ),
        const SizedBox(height: 16),
        if (alerts.isNotEmpty) ...[
          _MajorAlert(alerts: alerts, state: widget.state),
          const SizedBox(height: 14),
        ],
        _Kpis(
          phone: phone,
          total: mine.length,
          completed: completed,
          live: live,
          upcoming: upcoming,
          withdrawals: withdrawals,
          waitlist: waitlist,
          onTotal: widget.onSeeAll,
          onCompleted: widget.onSeeAll,
          onLive: () {
            final running =
                mine.where((t) => t.status == TournamentStatus.live);
            if (running.isEmpty) {
              widget.onSeeAll();
            } else {
              context.go('/organizer/manage/${running.first.id}');
            }
          },
          onUpcoming: widget.onSeeAll,
          onWithdrawals: widget.onOpenEntries,
          onWaitlist: widget.onOpenEntries,
        ),
        const SizedBox(height: 14),
        if (phone) ...[
          _WeekCard(
            counts: week,
            selected: _day,
            onSelect: (i) => setState(() => _day = i),
          ),
          const SizedBox(height: 14),
          _ReminderCard(mine: mine),
          const SizedBox(height: 14),
          _EventList(mine: shown, onSeeAll: widget.onSeeAll),
          const SizedBox(height: 14),
          _PlayersCard(state: widget.state, mine: mine, entries: _entries),
          const SizedBox(height: 14),
          _Split(
            completed: completed,
            live: live,
            upcoming: upcoming,
            selected: _slice,
            onSelect: (i) => setState(() => _slice = i),
          ),
          const SizedBox(height: 14),
          _LiveDuration(mine: mine),
          const SizedBox(height: 14),
          _UmpireFeed(activity: activity, state: widget.state),
        ] else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: _WeekCard(
                  counts: week,
                  selected: _day,
                  onSelect: (i) => setState(() => _day = i),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(flex: 4, child: _ReminderCard(mine: mine)),
              const SizedBox(width: 14),
              Expanded(
                  flex: 4,
                  child: _EventList(mine: shown, onSeeAll: widget.onSeeAll)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: _PlayersCard(
                  state: widget.state,
                  mine: mine,
                  entries: _entries,
                  onAll: widget.onOpenEntries,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 4,
                child: _Split(
                  completed: completed,
                  live: live,
                  upcoming: upcoming,
                  selected: _slice,
                  onSelect: (i) => setState(() => _slice = i),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(flex: 4, child: _LiveDuration(mine: mine)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 9,
                child: _UmpireFeed(activity: activity, state: widget.state),
              ),
              const SizedBox(width: 14),
              Expanded(flex: 4, child: _Formats()),
            ],
          ),
        ],
        if (phone) ...[
          const SizedBox(height: 14),
          _Formats(),
        ],
      ],
    );
  }
}

class _Header extends StatelessWidget {
  final bool phone;
  final String query;
  final ValueChanged<String> onQuery;
  final VoidCallback onCreate;
  final VoidCallback onSpectator;

  const _Header({
    required this.phone,
    required this.query,
    required this.onQuery,
    required this.onCreate,
    required this.onSpectator,
  });

  @override
  Widget build(BuildContext context) {
    final user = AppState.instance.currentUser;
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Dashboard',
          style: TextStyle(
            color: DeskColors.ink,
            fontWeight: FontWeight.w800,
            fontSize: 26,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Your tournaments, entries and live courts, in one place.',
          style: TextStyle(color: DeskColors.muted, fontSize: 13.5),
        ),
      ],
    );
    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!phone)
          SizedBox(
            width: 220,
            height: 40,
            child: TextField(
              onChanged: onQuery,
              decoration: InputDecoration(
                hintText: 'Search tournaments',
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 18),
                filled: true,
                fillColor: AppColors.surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide(color: DeskColors.line),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide(color: DeskColors.line),
                ),
              ),
            ),
          ),
        if (user != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: const Color(0xFFF4C7A8),
                child: Text(
                  user.initials,
                  style: TextStyle(
                    color: DeskColors.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ),
              if (!phone) ...[
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                    Text(
                      user.email,
                      style: TextStyle(
                        color: DeskColors.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        TourAnchor(
          id: 'create',
          child: FilledButton.icon(
            onPressed: onCreate,
            style: FilledButton.styleFrom(
              backgroundColor: DeskColors.forest,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add tournament'),
          ),
        ),
        OutlinedButton.icon(
          onPressed: onSpectator,
          style: OutlinedButton.styleFrom(
            foregroundColor: DeskColors.ink,
            side: BorderSide(color: DeskColors.line),
            backgroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          icon: const Icon(Icons.tv_outlined, size: 18),
          label: const Text('Live screen'),
        ),
      ],
    );
    if (phone) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          const SizedBox(height: 12),
          TextField(
            onChanged: onQuery,
            decoration: InputDecoration(
              hintText: 'Search tournaments',
              isDense: true,
              prefixIcon: const Icon(Icons.search, size: 18),
              filled: true,
              fillColor: AppColors.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide(color: DeskColors.line),
              ),
            ),
          ),
          const SizedBox(height: 10),
          actions,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: title),
        actions,
      ],
    );
  }
}

class _Kpis extends StatelessWidget {
  final bool phone;
  final int total;
  final int completed;
  final int live;
  final int upcoming;
  final int withdrawals;
  final int waitlist;
  final VoidCallback onTotal;
  final VoidCallback onCompleted;
  final VoidCallback onLive;
  final VoidCallback onUpcoming;
  final VoidCallback onWithdrawals;
  final VoidCallback onWaitlist;

  const _Kpis({
    required this.phone,
    required this.total,
    required this.completed,
    required this.live,
    required this.upcoming,
    required this.withdrawals,
    required this.waitlist,
    required this.onTotal,
    required this.onCompleted,
    required this.onLive,
    required this.onUpcoming,
    required this.onWithdrawals,
    required this.onWaitlist,
  });

  @override
  Widget build(BuildContext context) {
    const r = Radius.circular(18);
    final cards = [
      _Kpi(
        label: 'Total tournaments',
        value: '$total',
        caption: 'Hosted on this account',
        filled: true,
        onTap: onTotal,
        radius: phone
            ? const BorderRadius.only(topLeft: r)
            : const BorderRadius.horizontal(left: r),
        border: phone
            ? Border(
                right: BorderSide(color: DeskColors.line),
                bottom: BorderSide(color: DeskColors.line),
              )
            : Border(right: BorderSide(color: DeskColors.line)),
      ),
      _Kpi(
        label: 'Completed',
        value: '$completed',
        caption: 'Finished events',
        onTap: onCompleted,
        radius: BorderRadius.zero,
        border: phone
            ? Border(
                bottom: BorderSide(color: DeskColors.line),
              )
            : Border(right: BorderSide(color: DeskColors.line)),
      ),
      _Kpi(
        label: 'Live now',
        value: '$live',
        caption: live == 1 ? 'Event in play' : 'Events in play',
        onTap: onLive,
        radius: phone
            ? const BorderRadius.only(topRight: r)
            : BorderRadius.zero,
        border: phone
            ? Border(
                left: BorderSide(color: DeskColors.line),
                bottom: BorderSide(color: DeskColors.line),
              )
            : Border(right: BorderSide(color: DeskColors.line)),
      ),
      _Kpi(
        label: 'Upcoming',
        value: '$upcoming',
        caption: 'Drafts and events still to start',
        onTap: onUpcoming,
        radius: BorderRadius.zero,
        border: phone
            ? Border(
                right: BorderSide(color: DeskColors.line),
                top: BorderSide(color: DeskColors.line),
              )
            : Border(right: BorderSide(color: DeskColors.line)),
      ),
      _Kpi(
        label: 'Waitlist',
        value: '$waitlist',
        caption: waitlist == 0
            ? 'No waitlisted players'
            : waitlist == 1
                ? 'Player queued for a full category'
                : 'Players queued for full categories',
        onTap: onWaitlist,
        radius: phone
            ? const BorderRadius.only(bottomLeft: r)
            : BorderRadius.zero,
        border: phone
            ? Border(
                right: BorderSide(color: DeskColors.line),
                top: BorderSide(color: DeskColors.line),
              )
            : Border(right: BorderSide(color: DeskColors.line)),
      ),
      _Kpi(
        label: 'Withdrawals',
        value: '$withdrawals',
        caption: withdrawals == 0
            ? 'No player withdrawals yet'
            : withdrawals == 1
                ? 'Player left an event'
                : 'Players left events',
        onTap: onWithdrawals,
        radius: phone
            ? const BorderRadius.only(bottomRight: r)
            : const BorderRadius.horizontal(right: r),
        border: phone
            ? Border(
                left: BorderSide(color: DeskColors.line),
                top: BorderSide(color: DeskColors.line),
              )
            : null,
      ),
    ];
    if (phone) {
      return Column(
        children: [
          Row(children: [
            Expanded(child: cards[0]),
            Expanded(child: cards[1]),
            Expanded(child: cards[2]),
          ]),
          Row(children: [
            Expanded(child: cards[3]),
            Expanded(child: cards[4]),
            Expanded(child: cards[5]),
          ]),
        ],
      );
    }
    return Row(
      children: [
        for (final card in cards) Expanded(child: card),
      ],
    );
  }
}

class _Kpi extends StatelessWidget {
  final String label;
  final String value;
  final String caption;
  final bool filled;
  final VoidCallback onTap;
  final BorderRadius radius;
  final Border? border;

  const _Kpi({
    required this.label,
    required this.value,
    required this.caption,
    required this.onTap,
    required this.radius,
    this.filled = false,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.white : DeskColors.ink;
    final sub = filled ? Colors.white70 : DeskColors.muted;
    return Material(
      color: filled ? DeskColors.forest : AppColors.surface,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          decoration: BoxDecoration(
            borderRadius: radius,
            border:
                filled ? null : border ?? Border.all(color: DeskColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: sub,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Icon(Icons.north_east, size: 16, color: sub),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                value,
                style: TextStyle(
                  color: fg,
                  fontWeight: FontWeight.w800,
                  fontSize: 32,
                  height: 1,
                ),
              ),
              const SizedBox(height: 8),
              Text(caption, style: TextStyle(color: sub, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  final Color? color;

  const _Card({required this.child, this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: color ?? Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: color == null ? Border.all(color: DeskColors.line) : null,
      ),
      child: child,
    );
  }
}

class _WeekCard extends StatelessWidget {
  final List<int> counts;
  final int selected;
  final ValueChanged<int> onSelect;

  const _WeekCard({
    required this.counts,
    required this.selected,
    required this.onSelect,
  });

  static const _labels = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

  @override
  Widget build(BuildContext context) {
    final total = counts.fold<int>(0, (a, b) => a + b);
    final dayCount = counts[selected.clamp(0, 6)];
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Entries this week',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: DeskColors.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            total == 0
                ? 'Players show up here as they register.'
                : '$dayCount on ${_labels[selected]} · $total this week',
            style: TextStyle(color: DeskColors.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 150,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => onSelect(i),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (i == selected)
                            Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: DeskColors.forest,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '$dayCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                heightFactor: _factor(counts, i),
                                widthFactor: 0.62,
                                child: CustomPaint(
                                  painter: _BarPainter(
                                    filled: counts[i] > 0,
                                    emphasis: i == selected,
                                    tone: _tone(counts, i),
                                  ),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _labels[i],
                            style: TextStyle(
                              color: i == selected
                                  ? DeskColors.forest
                                  : DeskColors.muted,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static double _factor(List<int> counts, int i) {
    final maxCount = counts.fold<int>(0, math.max);
    if (maxCount == 0) return 0.18;
    return 0.12 + 0.88 * (counts[i] / maxCount);
  }

  static Color _tone(List<int> counts, int i) {
    if (counts[i] == 0) return DeskColors.hatch;
    final maxCount = counts.fold<int>(0, math.max);
    final t = counts[i] / maxCount;
    if (t > 0.66) return DeskColors.forest;
    if (t > 0.33) return DeskColors.leaf;
    return DeskColors.mint;
  }
}

class _BarPainter extends CustomPainter {
  final bool filled;
  final bool emphasis;
  final Color tone;

  const _BarPainter({
    required this.filled,
    required this.emphasis,
    required this.tone,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(10),
    );
    canvas.drawRRect(rect, Paint()..color = filled ? tone : DeskColors.hatch);
    if (!filled) {
      canvas.save();
      canvas.clipRRect(rect);
      final paint = Paint()
        ..color = const Color(0xFFC5CFC9)
        ..strokeWidth = 1.4;
      for (var x = -size.height; x < size.width; x += 7) {
        canvas.drawLine(
            Offset(x, size.height), Offset(x + size.height, 0), paint);
      }
      canvas.restore();
    }
    if (emphasis) {
      canvas.drawRRect(
        rect,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.18)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.filled != filled || old.emphasis != emphasis || old.tone != tone;
}

class _ReminderCard extends StatelessWidget {
  final List<Tournament> mine;

  const _ReminderCard({required this.mine});

  @override
  Widget build(BuildContext context) {
    Tournament? next;
    for (final t in mine) {
      if (t.status == TournamentStatus.live ||
          t.status == TournamentStatus.upcoming) {
        next = t;
        break;
      }
    }
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Up next',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: DeskColors.ink,
            ),
          ),
          const SizedBox(height: 12),
          if (next == null)
            Text(
              'No upcoming tournament. Add one when you are ready to open entries.',
              style: TextStyle(color: DeskColors.muted, height: 1.4),
            )
          else ...[
            Text(
              next.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: DeskColors.ink,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${Fmt.date(next.start)} · ${next.location.trim().isEmpty ? next.format.label : next.location.trim()}',
              style: TextStyle(color: DeskColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => context.go('/organizer/manage/${next!.id}'),
              style: FilledButton.styleFrom(
                backgroundColor: DeskColors.forest,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: Text(next.status == TournamentStatus.live
                  ? 'Open live desk'
                  : 'Open tournament'),
            ),
          ],
        ],
      ),
    );
  }
}

class _EventList extends StatelessWidget {
  final List<Tournament> mine;
  final VoidCallback onSeeAll;

  const _EventList({required this.mine, required this.onSeeAll});

  @override
  Widget build(BuildContext context) {
    final shown = mine.take(5).toList();
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Tournaments',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: DeskColors.ink,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => context.go('/organizer/select-sport'),
                child: const Text('+ New'),
              ),
            ],
          ),
          if (shown.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Nothing matches yet.',
                style: TextStyle(color: DeskColors.muted),
              ),
            )
          else
            for (final t in shown)
              InkWell(
                onTap: () => context.go('/organizer/manage/${t.id}'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _statusColor(t.status),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            Text(
                              Fmt.dateShort(t.start),
                              style: TextStyle(
                                color: DeskColors.muted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Delete tournament',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        onPressed: () =>
                            confirmAndDeleteTournament(context, t),
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: Color(0xFFDC2626),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          if (mine.length > 5)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                  onPressed: onSeeAll, child: const Text('View all')),
            ),
        ],
      ),
    );
  }

  static Color _statusColor(TournamentStatus status) => switch (status) {
        TournamentStatus.live => DeskColors.leaf,
        TournamentStatus.upcoming => const Color(0xFFF4B942),
        TournamentStatus.draft => DeskColors.muted,
        TournamentStatus.completed => const Color(0xFF9CA3AF),
      };
}

class _PlayersCard extends StatelessWidget {
  final AppState state;
  final List<Tournament> mine;
  final List<Registration> entries;
  final VoidCallback? onAll;

  const _PlayersCard({
    required this.state,
    required this.mine,
    required this.entries,
    this.onAll,
  });

  @override
  Widget build(BuildContext context) {
    final recent = [...entries]
      ..sort((a, b) => b.registeredAt.compareTo(a.registeredAt));
    final shown = recent.take(4).toList();
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Latest entries',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: DeskColors.ink,
                  ),
                ),
              ),
              if (onAll != null)
                TextButton(onPressed: onAll, child: const Text('All entries')),
            ],
          ),
          if (shown.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Entries appear here after a player registers.',
                style: TextStyle(color: DeskColors.muted, height: 1.35),
              ),
            )
          else
            for (final r in shown)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: DeskColors.pale,
                      child: Text(
                        _initials(r.playerName),
                        style: const TextStyle(
                          color: DeskColors.forest,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.playerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            state.tournamentById(r.tournamentId)?.name ??
                                r.category.shortLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: DeskColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _Pill(
                      r.isConfirmed ? 'Confirmed' : 'Pending',
                      r.isConfirmed
                          ? const Color(0xFFD8F3DC)
                          : const Color(0xFFFFE8D6),
                      r.isConfirmed
                          ? DeskColors.forest
                          : const Color(0xFF9A3412),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final letters = parts.take(2).map((p) => p[0].toUpperCase()).join();
    return letters.isEmpty ? '?' : letters;
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final Color background;
  final Color foreground;

  const _Pill(this.text, this.background, this.foreground);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: foreground,
          fontWeight: FontWeight.w700,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _Split extends StatelessWidget {
  final int completed;
  final int live;
  final int upcoming;
  final int selected;
  final ValueChanged<int> onSelect;

  const _Split({
    required this.completed,
    required this.live,
    required this.upcoming,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final parts = [completed, live, upcoming];
    final total = parts.fold<int>(0, (a, b) => a + b);
    final labels = ['Completed', 'Live', 'Upcoming'];
    final colors = [
      DeskColors.forest,
      DeskColors.mint,
      const Color(0xFFF4B942),
    ];
    final percent = total == 0 ? 0 : ((parts[selected] / total) * 100).round();
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tournament mix',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: DeskColors.ink,
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: SizedBox(
              width: 150,
              height: 150,
              child: GestureDetector(
                onTapUp: (d) {
                  if (total == 0) return;
                  onSelect(_hit(d.localPosition, const Size(150, 150), parts));
                },
                child: CustomPaint(
                  painter: _DonutPainter(
                    parts: parts,
                    colors: colors,
                    selected: selected,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$percent%',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 26,
                            color: DeskColors.ink,
                          ),
                        ),
                        Text(
                          labels[selected],
                          style: TextStyle(
                            color: DeskColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: [
              for (var i = 0; i < 3; i++)
                InkWell(
                  onTap: () => onSelect(i),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: colors[i],
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${labels[i]} ${parts[i]}',
                        style: TextStyle(
                          fontWeight:
                              i == selected ? FontWeight.w800 : FontWeight.w600,
                          fontSize: 12,
                          color: DeskColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static int _hit(Offset p, Size size, List<int> parts) {
    final center = Offset(size.width / 2, size.height / 2);
    var angle = math.atan2(p.dy - center.dy, p.dx - center.dx) + math.pi / 2;
    if (angle < 0) angle += math.pi * 2;
    final total = parts.fold<int>(0, (a, b) => a + b);
    if (total == 0) return 0;
    var cursor = 0.0;
    for (var i = 0; i < parts.length; i++) {
      final sweep = (parts[i] / total) * math.pi * 2;
      if (angle <= cursor + sweep || i == parts.length - 1) return i;
      cursor += sweep;
    }
    return 0;
  }
}

class _DonutPainter extends CustomPainter {
  final List<int> parts;
  final List<Color> colors;
  final int selected;

  const _DonutPainter({
    required this.parts,
    required this.colors,
    required this.selected,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final total = parts.fold<int>(0, (a, b) => a + b);
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt
      ..strokeWidth = 16;
    if (total == 0) {
      paint.color = DeskColors.hatch;
      canvas.drawArc(rect.deflate(12), 0, math.pi * 2, false, paint);
      return;
    }
    var start = -math.pi / 2;
    for (var i = 0; i < parts.length; i++) {
      final sweep = (parts[i] / total) * math.pi * 2;
      paint.color = colors[i].withValues(alpha: i == selected ? 1 : 0.45);
      paint.strokeWidth = i == selected ? 18 : 14;
      if (sweep > 0) {
        canvas.drawArc(rect.deflate(12), start, sweep, false, paint);
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.selected != selected || old.parts != parts;
}

/// How long the organiser's live tournament has been running.
class _LiveDuration extends StatefulWidget {
  final List<Tournament> mine;

  const _LiveDuration({required this.mine});

  @override
  State<_LiveDuration> createState() => _LiveDurationState();
}

class _LiveDurationState extends State<_LiveDuration> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    Tournament? live;
    for (final t in widget.mine) {
      if (t.status != TournamentStatus.live) continue;
      if (live == null || t.start.isBefore(live.start)) live = t;
    }
    Duration elapsed = Duration.zero;
    if (live != null) {
      elapsed = now.difference(live.start);
      if (elapsed.isNegative) elapsed = Duration.zero;
    }
    return _Card(
      color: DeskColors.forestDeep,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Time live',
            style: TextStyle(
              color: Colors.white70,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            live == null ? '—' : _clock(elapsed),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 28,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            live == null ? 'No tournament is live yet.' : live.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, height: 1.3),
          ),
          const SizedBox(height: 12),
          if (live != null)
            FilledButton(
              onPressed: () => context.go('/organizer/manage/${live!.id}'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: DeskColors.forestDeep,
              ),
              child: const Text('Open desk'),
            ),
        ],
      ),
    );
  }

  static String _clock(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}

class _Formats extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Start from a format',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: DeskColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Pick the draw sports1 already runs. You can change it on the first step.',
            style: TextStyle(color: DeskColors.muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final format in TournamentFormatX.hostable)
                ActionChip(
                  avatar: Icon(format.icon, size: 16, color: DeskColors.forest),
                  label: Text(format.label),
                  backgroundColor: DeskColors.pale,
                  side: BorderSide.none,
                  onPressed: () =>
                      context.go('/organizer/select-sport?format=${format.name}'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

(IconData, Color) _actionStyle(String kind) => switch (kind) {
      'shuttle' => (Icons.sports_tennis, const Color(0xFF0EA5E9)),
      'tube' => (Icons.inventory_2_outlined, DeskColors.leaf),
      'referee' => (Icons.campaign_outlined, const Color(0xFFD97706)),
      'sanction' => (Icons.style_outlined, const Color(0xFFDC2626)),
      'suspend' => (Icons.pause_circle_outline, const Color(0xFFDC2626)),
      'resume' => (Icons.play_circle_outline, DeskColors.leaf),
      'injury' => (Icons.medical_services_outlined, const Color(0xFFDC2626)),
      'timeout' => (Icons.timer_outlined, const Color(0xFF7C3AED)),
      'walkover' => (Icons.flag, const Color(0xFFD97706)),
      _ => (Icons.sports, DeskColors.muted),
    };

String _actionText(String text) => text.replaceAll(RegExp(r'\s+·\s+'), ' · ');

String _ago(DateTime at) {
  final diff = DateTime.now().toUtc().difference(at.toUtc());
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  return Fmt.dateShort(at.toLocal());
}

String _matchLine(AppState state, LiveMatch m) {
  final parts = [
    '${m.teamA} vs ${m.teamB}',
    if (m.court.trim().isNotEmpty) m.court.trim(),
    state.tournamentById(m.tournamentId)?.name ?? '',
  ].where((s) => s.isNotEmpty);
  return parts.join(' · ');
}

class _MajorAlert extends StatelessWidget {
  final List<(LiveMatch, UmpireActionEvent)> alerts;
  final AppState state;

  const _MajorAlert({required this.alerts, required this.state});

  @override
  Widget build(BuildContext context) {
    final (match, event) = alerts.first;
    final (icon, _) = _actionStyle(event.kind);
    return Material(
      color: AppColors.tint(const Color(0xFFFEF2F2)),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => context.go('/organizer/manage/${match.tournamentId}'),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFFCA5A5)),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(
                  color: Color(0xFFDC2626),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _actionText(event.text),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF991B1B),
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_matchLine(state, match)} · ${_ago(event.at)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF7F1D1D),
                        fontSize: 12.5,
                      ),
                    ),
                    if (alerts.length > 1)
                      Text(
                        alerts.length == 2
                            ? '1 more major call in the last 30 min'
                            : '${alerts.length - 1} more major calls in the last 30 min',
                        style: const TextStyle(
                          color: Color(0xFF991B1B),
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: Color(0xFF991B1B)),
            ],
          ),
        ),
      ),
    );
  }
}

class _UmpireFeed extends StatefulWidget {
  final List<(LiveMatch, UmpireActionEvent)> activity;
  final AppState state;

  const _UmpireFeed({required this.activity, required this.state});

  @override
  State<_UmpireFeed> createState() => _UmpireFeedState();
}

class _UmpireFeedState extends State<_UmpireFeed> {
  bool _majorOnly = false;
  bool _expanded = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.activity;
    final rows = _majorOnly ? all.where((a) => a.$2.isMajor).toList() : all;
    final shown = rows.take(_expanded ? 25 : 6).toList();
    int count(bool Function(UmpireActionEvent e) test) =>
        all.where((a) => test(a.$2)).length;
    final shuttles = count((e) => e.kind == 'shuttle');
    final tubes = count((e) => e.kind == 'tube');
    final major = count((e) => e.isMajor);

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Umpire activity',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: DeskColors.ink,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Every call your umpires make on the scoreboard.',
                      style: TextStyle(color: DeskColors.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'All',
                selected: !_majorOnly,
                onTap: () => setState(() => _majorOnly = false),
              ),
              const SizedBox(width: 6),
              _FilterChip(
                label: 'Major',
                selected: _majorOnly,
                onTap: () => setState(() => _majorOnly = true),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                  child: _MiniStat(
                      'Shuttle changes', shuttles, const Color(0xFF0EA5E9))),
              const SizedBox(width: 8),
              Expanded(child: _MiniStat('New tubes', tubes, DeskColors.leaf)),
              const SizedBox(width: 8),
              Expanded(
                  child:
                      _MiniStat('Major calls', major, const Color(0xFFDC2626))),
            ],
          ),
          const SizedBox(height: 10),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                _majorOnly
                    ? 'No injuries, faults or referee calls logged.'
                    : 'Shuttle changes, tubes, injuries and faults appear here as umpires log them.',
                style: TextStyle(color: DeskColors.muted, height: 1.4),
              ),
            )
          else
            for (final (match, event) in shown)
              _FeedRow(match: match, event: event, state: widget.state),
          if (rows.length > 6)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(_expanded ? 'Show less' : 'Show more'),
              ),
            ),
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
    return Material(
      color: selected ? DeskColors.forest : DeskColors.pale,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : DeskColors.forest,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _MiniStat(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 20,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: DeskColors.muted, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

class _FeedRow extends StatelessWidget {
  final LiveMatch match;
  final UmpireActionEvent event;
  final AppState state;

  const _FeedRow({
    required this.match,
    required this.event,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _actionStyle(event.kind);
    final major = event.isMajor;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: major ? const Color(0xFFFEF2F2) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => context.go('/organizer/manage/${match.tournamentId}'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 17, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              _actionText(event.text),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                                color: major
                                    ? const Color(0xFF991B1B)
                                    : DeskColors.ink,
                              ),
                            ),
                          ),
                          if (major) ...[
                            const SizedBox(width: 6),
                            const _Pill(
                              'Major',
                              Color(0xFFDC2626),
                              Colors.white,
                            ),
                          ],
                        ],
                      ),
                      Text(
                        _matchLine(state, match),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: DeskColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _ago(event.at),
                  style: TextStyle(
                    color: DeskColors.muted,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
