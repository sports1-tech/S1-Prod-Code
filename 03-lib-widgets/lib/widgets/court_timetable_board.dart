import 'dart:async';

import 'package:flutter/material.dart';

import '../models/registration_kyc.dart';
import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/court_schedule_engine.dart';
import '../utils/player_label.dart';

/// Court-by-court timetable: Gantt, match list, rest check, player schedule.
///
/// Colours stay on the Sports1 blue. The grid reads real match times.
class CourtTimetableBoard extends StatefulWidget {
  final Tournament tournament;
  final DateTime day;
  final List<String> courts;
  final List<LiveMatch> dayMatches;
  final int unplacedCount;
  final bool scheduling;
  final VoidCallback onPickDay;
  final VoidCallback onAutoSchedule;
  final VoidCallback onPublish;
  final ValueChanged<LiveMatch> onEdit;
  final ValueChanged<LiveMatch> onView;

  const CourtTimetableBoard({
    super.key,
    required this.tournament,
    required this.day,
    required this.courts,
    required this.dayMatches,
    required this.unplacedCount,
    required this.scheduling,
    required this.onPickDay,
    required this.onAutoSchedule,
    required this.onPublish,
    required this.onEdit,
    required this.onView,
  });

  @override
  State<CourtTimetableBoard> createState() => _CourtTimetableBoardState();
}

enum _BoardView { court, list }

class _CourtTimetableBoardState extends State<CourtTimetableBoard> {
  _BoardView _view = _BoardView.court;
  String _category = 'all';
  String _court = 'all';
  bool _checked = false;
  String _sig = '';
  final _playerSearch = TextEditingController();
  final _listSearch = TextEditingController();
  OverlayEntry? _popup;
  Timer? _closeTimer;
  bool _pinned = false;

  @override
  void initState() {
    super.initState();
    _sig = _signature(widget.dayMatches);
  }

  @override
  void didUpdateWidget(covariant CourtTimetableBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _signature(widget.dayMatches);
    if (next != _sig || oldWidget.unplacedCount != widget.unplacedCount) {
      _sig = next;
      _checked = false;
      _hidePopup();
    }
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    _popup?.remove();
    _popup = null;
    _playerSearch.dispose();
    _listSearch.dispose();
    super.dispose();
  }

  static String _signature(List<LiveMatch> matches) {
    return [
      for (final m in matches)
        '${m.id}|${m.startTime.millisecondsSinceEpoch}|${m.court}|'
            '${m.status.name}|${m.playedEndedAt?.millisecondsSinceEpoch ?? 0}|'
            '${m.umpireId ?? ""}|${m.scheduleSlotMinutes}|${m.teamA}|${m.teamB}',
    ].join(';');
  }

  String Function(String) get _identity =>
      (name) => AppState.instance.timetablePlayerIdentity(
            widget.tournament.id,
            name,
          );

  List<LiveMatch> get _visible {
    return widget.dayMatches.where((m) {
      if (_category != 'all' && m.category.name != _category) return false;
      if (_court != 'all' && m.court.trim() != _court) return false;
      if (_view == _BoardView.list && _listSearch.text.trim().isNotEmpty) {
        final q = _listSearch.text.trim().toLowerCase();
        final hay =
            '${m.teamA} ${m.teamB} ${m.category.shortLabel} ${m.round} ${m.court} ${m.umpireName ?? ''}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  void _runCheck() {
    setState(() => _checked = true);
  }

  void _hidePopup() {
    _closeTimer?.cancel();
    _popup?.remove();
    _popup = null;
    _pinned = false;
  }

  void _scheduleClose() {
    if (_pinned) return;
    _closeTimer?.cancel();
    _closeTimer = Timer(const Duration(milliseconds: 220), () {
      if (mounted) _hidePopup();
    });
  }

  void _openPopup(LiveMatch match, Offset global, {required bool pinned}) {
    _closeTimer?.cancel();
    _popup?.remove();
    _popup = null;
    _pinned = pinned;
    final box = Overlay.of(context).context.findRenderObject() as RenderBox;
    final local = box.globalToLocal(global);
    final size = box.size;
    const width = 300.0;
    const height = 360.0;
    var left = local.dx + 8;
    var top = local.dy + 8;
    if (left + width > size.width - 8) left = size.width - width - 8;
    if (top + height > size.height - 8) top = local.dy - height - 8;
    if (left < 8) left = 8;
    if (top < 8) top = 8;

    _popup = OverlayEntry(
      builder: (ctx) => Stack(
        children: [
          if (pinned)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _hidePopup,
              ),
            ),
          Positioned(
            left: left,
            top: top,
            width: width,
            child: MouseRegion(
              onEnter: (_) => _closeTimer?.cancel(),
              onExit: (_) => _scheduleClose(),
              child: _MatchPopup(
                match: match,
                onView: () {
                  _hidePopup();
                  widget.onView(match);
                },
                onEdit: match.status == LiveMatchStatus.finished
                    ? null
                    : () {
                        _hidePopup();
                        widget.onEdit(match);
                      },
              ),
            ),
          ),
        ],
      ),
    );
    Overlay.of(context).insert(_popup!);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final courts = _court == 'all'
        ? widget.courts
        : widget.courts.where((c) => c == _court).toList();
    final clashes = CourtScheduleEngine.restClashes(
      matches: widget.dayMatches,
      identityOf: _identity,
    );
    final overlaps = CourtScheduleEngine.courtOverlaps(matches: widget.dayMatches);
    final umpires = CourtScheduleEngine.umpireOverlaps(matches: widget.dayMatches);
    final playerClashes = clashes.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _ViewToggle(
              court: _view == _BoardView.court,
              onCourt: () => setState(() => _view = _BoardView.court),
              onList: () => setState(() => _view = _BoardView.list),
            ),
            SizedBox(
              width: 168,
              child: DropdownButtonFormField<String>(
                key: const Key('timetable-category-filter'),
                value: _category,
                isExpanded: true,
                decoration: _fieldDecoration(),
                items: [
                  const DropdownMenuItem(
                    value: 'all',
                    child: Text('All categories'),
                  ),
                  for (final c in widget.tournament.categories)
                    DropdownMenuItem(
                      value: c.name,
                      child: Text(c.shortLabel),
                    ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _category = v);
                },
              ),
            ),
            SizedBox(
              width: 156,
              child: DropdownButtonFormField<String>(
                key: const Key('timetable-court-filter'),
                value: _court,
                isExpanded: true,
                decoration: _fieldDecoration(),
                items: [
                  DropdownMenuItem(
                    value: 'all',
                    child: Text(widget.tournament.isCricket
                        ? 'All pitches'
                        : 'All courts'),
                  ),
                  for (final c in widget.courts)
                    DropdownMenuItem(value: c, child: Text(c)),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _court = v);
                },
              ),
            ),
            OutlinedButton.icon(
              onPressed: widget.onPickDay,
              icon: const Icon(Icons.calendar_today_outlined, size: 16),
              label: Text(Fmt.date(widget.day)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const Key('timetable-conflict-check'),
              onPressed: _runCheck,
              icon: const Icon(Icons.fact_check_outlined, size: 18),
              label: const Text('Conflict Check'),
            ),
            FilledButton.icon(
              onPressed: widget.scheduling ? null : widget.onAutoSchedule,
              icon: const Icon(Icons.auto_awesome_outlined, size: 18),
              label: const Text('Auto Schedule'),
            ),
            FilledButton.icon(
              onPressed: widget.onPublish,
              icon: const Icon(Icons.publish_outlined, size: 18),
              label: const Text('Publish Timetable'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _ConflictBanner(
          checked: _checked,
          placed: widget.dayMatches.length,
          unplaced: widget.unplacedCount,
          playerClashes: playerClashes,
          courtOverlaps: overlaps.length,
          umpireOverlaps: umpires.length,
          clashes: clashes,
        ),
        const SizedBox(height: 14),
        if (_view == _BoardView.court)
          _Gantt(
            courts: courts.isEmpty ? widget.courts : courts,
            day: widget.day,
            matches: visible,
            onHover: (m, pos) => _openPopup(m, pos, pinned: false),
            onLeave: _scheduleClose,
            onTap: (m, pos) => _openPopup(m, pos, pinned: true),
          )
        else
          _MatchList(
            matches: visible,
            search: _listSearch,
            onChanged: () => setState(() {}),
            onOpen: (m, pos) => _openPopup(m, pos, pinned: true),
          ),
        const SizedBox(height: 8),
        _Legend(),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final schedule = _PlayerSchedule(
              matches: widget.dayMatches,
              search: _playerSearch,
              identity: _identity,
              onChanged: () => setState(() {}),
              onOpen: widget.onEdit,
            );
            final alerts = _PlayerAlerts(
              tournamentId: widget.tournament.id,
              matches: widget.dayMatches,
              clashes: clashes,
              onOpen: widget.onView,
            );
            if (constraints.maxWidth < 860) {
              return Column(
                children: [
                  schedule,
                  const SizedBox(height: 12),
                  alerts,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: schedule),
                const SizedBox(width: 14),
                Expanded(flex: 2, child: alerts),
              ],
            );
          },
        ),
      ],
    );
  }
}

InputDecoration _fieldDecoration() {
  return const InputDecoration(
    isDense: true,
    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    border: OutlineInputBorder(),
  );
}

String _clock(DateTime d) {
  final local = d.toLocal();
  final ap = local.hour >= 12 ? 'PM' : 'AM';
  final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final m = local.minute.toString().padLeft(2, '0');
  return '$h:$m $ap';
}

String _pretty(String raw) {
  return raw.split(RegExp(r'\s+')).map((w) {
    if (w.isEmpty) return w;
    final head = w[0].toUpperCase();
    return '$head${w.substring(1)}';
  }).join(' ');
}

String _statusLabel(LiveMatch m) {
  return switch (m.status) {
    LiveMatchStatus.finished => 'Completed',
    LiveMatchStatus.live => 'Live',
    LiveMatchStatus.upcoming => 'Upcoming',
  };
}

(Color, Color) _tone(LeaderboardCategory category) {
  return switch (category.kind) {
    CategoryEventKind.mensDoubles ||
    CategoryEventKind.boysDoubles =>
      (AppColors.brand, Colors.white),
    CategoryEventKind.mixedDoubles => (AppColors.inkSoft, Colors.white),
    CategoryEventKind.womensDoubles ||
    CategoryEventKind.girlsDoubles =>
      (const Color(0xFFD9E7F5), AppColors.inkSoft),
    CategoryEventKind.womensSingles ||
    CategoryEventKind.girlsSingles =>
      (const Color(0xFFEEF5FB), AppColors.brand),
    _ => (const Color(0xFFD6E8F7), AppColors.brand),
  };
}

class _ViewToggle extends StatelessWidget {
  final bool court;
  final VoidCallback onCourt;
  final VoidCallback onList;

  const _ViewToggle({
    required this.court,
    required this.onCourt,
    required this.onList,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _seg('Court View', court, onCourt),
          _seg('Match List', !court, onList),
        ],
      ),
    );
  }

  Widget _seg(String label, bool on, VoidCallback tap) {
    return Padding(
      padding: const EdgeInsets.all(3),
      child: Material(
        color: on ? AppColors.brand : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: tap,
          borderRadius: BorderRadius.circular(9),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              label,
              style: TextStyle(
                color: on ? Colors.white : AppColors.textSecondary,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConflictBanner extends StatelessWidget {
  final bool checked;
  final int placed;
  final int unplaced;
  final int playerClashes;
  final int courtOverlaps;
  final int umpireOverlaps;
  final List<PlayerRestClash> clashes;

  const _ConflictBanner({
    required this.checked,
    required this.placed,
    required this.unplaced,
    required this.playerClashes,
    required this.courtOverlaps,
    required this.umpireOverlaps,
    required this.clashes,
  });

  @override
  Widget build(BuildContext context) {
    final clear = playerClashes == 0 &&
        courtOverlaps == 0 &&
        umpireOverlaps == 0 &&
        unplaced == 0 &&
        placed > 0;
    final Color bg;
    final Color border;
    final Color ink;
    final IconData icon;
    final String title;
    final String body;
    if (!checked) {
      bg = AppColors.surfaceMuted;
      border = AppColors.divider;
      ink = AppColors.navy;
      icon = Icons.hourglass_empty_rounded;
      title = 'Conflict check has not been run';
      body = 'Court overlaps, umpire overlaps, and the 15-minute rest rule '
          'are checked when you press Conflict Check.';
    } else if (placed == 0 && unplaced == 0) {
      bg = AppColors.surfaceMuted;
      border = AppColors.divider;
      ink = AppColors.navy;
      icon = Icons.event_busy_outlined;
      title = 'No matches to check';
      body = 'Generate the draw, then place matches on the timetable.';
    } else if (clear) {
      bg = const Color(0xFFE7F6EE);
      border = const Color(0xFFB7E4C7);
      ink = const Color(0xFF146C43);
      icon = Icons.check_circle_outline;
      title = 'No Scheduling Conflicts';
      body = 'All matches are scheduled with a minimum 15-minute rest '
          'between a player’s matches.';
    } else {
      bg = const Color(0xFFFFF6E8);
      border = const Color(0xFFF0D3A4);
      ink = const Color(0xFF8A5A12);
      icon = Icons.warning_amber_rounded;
      title = 'Scheduling needs a look';
      final bits = <String>[
        if (playerClashes > 0)
          '$playerClashes player rest ${playerClashes == 1 ? 'clash' : 'clashes'}',
        if (courtOverlaps > 0)
          '$courtOverlaps court ${courtOverlaps == 1 ? 'overlap' : 'overlaps'}',
        if (umpireOverlaps > 0)
          '$umpireOverlaps umpire ${umpireOverlaps == 1 ? 'clash' : 'clashes'}',
        if (unplaced > 0) '$unplaced still unscheduled',
      ];
      body = bits.join(' · ');
    }

    return Container(
      key: const Key('timetable-conflict-status'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: ink, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: ink,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: TextStyle(
                    color: ink.withValues(alpha: 0.9),
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
                if (checked && clashes.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  for (final c in clashes.take(3))
                    Text(
                      '${_pretty(c.playerLabel)} · ${c.gapMinutes} min rest '
                      '(need ${c.requiredMinutes}) · '
                      '${c.later.category.shortLabel} ${CourtScheduleEngine.roundCode(c.later.round)}',
                      style: TextStyle(color: ink, fontSize: 12),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '15 min',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              Text(
                'Minimum rest',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 6),
              Text(
                checked ? '$playerClashes' : '–',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              Text(
                'Player clashes',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Gantt extends StatelessWidget {
  final List<String> courts;
  final DateTime day;
  final List<LiveMatch> matches;
  final void Function(LiveMatch match, Offset global) onHover;
  final VoidCallback onLeave;
  final void Function(LiveMatch match, Offset global) onTap;

  const _Gantt({
    required this.courts,
    required this.day,
    required this.matches,
    required this.onHover,
    required this.onLeave,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final starts = [for (final m in matches) m.startTime.toLocal()];
    final ends = [
      for (final m in matches) CourtScheduleEngine.effectiveEnd(m),
    ];
    final window = CourtScheduleEngine.calendarWindow(
      day: day,
      sessionStart: const TimeOfDay(hour: 9, minute: 0),
      starts: starts,
      ends: ends,
    );
    final slots = <DateTime>[];
    var cursor = window.start;
    while (cursor.isBefore(window.end)) {
      slots.add(cursor);
      cursor = cursor.add(const Duration(minutes: 30));
    }
    if (slots.isEmpty) slots.add(window.start);
    const slotW = 108.0;
    const rowH = 68.0;
    const headH = 36.0;
    final width = slots.length * slotW;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: headH + courts.length * rowH,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 92,
                child: Column(
                  children: [
                    const SizedBox(height: headH),
                    for (final court in courts)
                      SizedBox(
                        height: rowH,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: Text(
                              court,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                                color: AppColors.navy,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: width,
                    height: headH + courts.length * rowH,
                    child: Stack(
                      children: [
                        for (var i = 0; i < slots.length; i++)
                          Positioned(
                            left: i * slotW,
                            top: 0,
                            width: slotW,
                            height: headH,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _clock(slots[i]),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        for (var r = 0; r < courts.length; r++)
                          Positioned(
                            left: 0,
                            top: headH + r * rowH,
                            width: width,
                            height: rowH,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border(
                                  top: BorderSide(
                                    color: AppColors.divider.withValues(alpha: 0.8),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        for (final m in matches)
                          if (courts.contains(m.court.trim()))
                            _block(
                              m,
                              courts.indexOf(m.court.trim()),
                              window.start,
                              slotW,
                              rowH,
                              headH,
                            ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _block(
    LiveMatch match,
    int row,
    DateTime origin,
    double slotW,
    double rowH,
    double headH,
  ) {
    final start = match.startTime.toLocal();
    final end = CourtScheduleEngine.effectiveEnd(match);
    final minutes = start.difference(origin).inMinutes;
    final dur = end.difference(start).inMinutes.clamp(10, 24 * 60);
    final left = minutes / 30 * slotW;
    final width = (dur / 30 * slotW).clamp(78.0, 420.0);
    final colors = _tone(match.category);
    final code = CourtScheduleEngine.roundCode(match.round);
    return Positioned(
      left: left,
      top: headH + row * rowH + 10,
      width: width,
      height: rowH - 20,
      child: MouseRegion(
        onEnter: (e) => onHover(match, e.position),
        onExit: (_) => onLeave(),
        child: GestureDetector(
          key: Key('timetable-slot-${match.id}'),
          onTapUp: (d) => onTap(match, d.globalPosition),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.$1,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${match.category.kind.shortLabel} · $code',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.$2,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    '${_clock(start)} – ${_clock(end)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.$2.withValues(alpha: 0.9),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MatchList extends StatelessWidget {
  final List<LiveMatch> matches;
  final TextEditingController search;
  final VoidCallback onChanged;
  final void Function(LiveMatch match, Offset global) onOpen;

  const _MatchList({
    required this.matches,
    required this.search,
    required this.onChanged,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final rows = matches.toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('timetable-list-search'),
          controller: search,
          onChanged: (_) => onChanged(),
          decoration: const InputDecoration(
            isDense: true,
            prefixIcon: Icon(Icons.search, size: 18),
            hintText: 'Search players, courts, or rounds',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text(
              'No matches match these filters.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 36,
              dataRowMinHeight: 40,
              dataRowMaxHeight: 52,
              columns: const [
                DataColumn(label: Text('Time')),
                DataColumn(label: Text('Category')),
                DataColumn(label: Text('Round')),
                DataColumn(label: Text('Players')),
                DataColumn(label: Text('Court')),
                DataColumn(label: Text('Umpire')),
                DataColumn(label: Text('Status')),
              ],
              rows: [
                for (final m in rows)
                  DataRow(
                    cells: [
                      DataCell(Text(_clock(m.startTime.toLocal()))),
                      DataCell(Text(m.category.shortLabel)),
                      DataCell(Text(CourtScheduleEngine.roundCode(m.round))),
                      DataCell(
                        GestureDetector(
                          onTapUp: (d) => onOpen(m, d.globalPosition),
                          child: Text(
                            '${m.teamA} vs ${m.teamB}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.brand,
                            ),
                          ),
                        ),
                      ),
                      DataCell(Text(m.court)),
                      DataCell(Text(
                        m.hasUmpire ? m.umpireName!.trim() : 'Unassigned',
                      )),
                      DataCell(Text(_statusLabel(m))),
                    ],
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    const items = [
      ('MS', Color(0xFFD6E8F7)),
      ('MD', AppColors.brand),
      ('WD', Color(0xFFD9E7F5)),
      ('XD', AppColors.inkSoft),
    ];
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        for (final item in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: item.$2,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                item.$1,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _MatchPopup extends StatelessWidget {
  final LiveMatch match;
  final VoidCallback onView;
  final VoidCallback? onEdit;

  const _MatchPopup({
    required this.match,
    required this.onView,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final start = match.startTime.toLocal();
    final end = CourtScheduleEngine.effectiveEnd(match);
    final mins = end.difference(start).inMinutes;
    final actual = match.status == LiveMatchStatus.finished &&
        match.playedEndedAt != null;
    final sideA = LiveMatch.displayNamesOnSide(match.teamA);
    final sideB = LiveMatch.displayNamesOnSide(match.teamB);
    return Material(
      key: const Key('timetable-popup'),
      elevation: 8,
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${match.category.shortLabel} · ${CourtScheduleEngine.roundCode(match.round)}',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              match.court,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${_clock(start)} – ${_clock(end)}',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.navy,
              ),
            ),
            Text(
              actual ? 'Duration: $mins min' : 'Duration: $mins min (Est.)',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Players',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sideA.isEmpty ? match.teamA : sideA.join(' / '),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const Text('vs', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            Text(
              sideB.isEmpty ? match.teamB : sideB.join(' / '),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.sports, size: 16, color: AppColors.textSecondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    match.hasUmpire ? match.umpireName!.trim() : 'Unassigned',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  match.hasUmpire ? 'Assigned' : 'Unassigned',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: match.hasUmpire
                        ? const Color(0xFF146C43)
                        : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onView,
                    child: const Text('View Match'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: onEdit,
                    child: const Text('Edit Slot'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PlayerSchedule extends StatelessWidget {
  final List<LiveMatch> matches;
  final TextEditingController search;
  final String Function(String) identity;
  final VoidCallback onChanged;
  final ValueChanged<LiveMatch> onOpen;

  const _PlayerSchedule({
    required this.matches,
    required this.search,
    required this.identity,
    required this.onChanged,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final query = search.text.trim().toLowerCase();
    final names = <String>{};
    for (final m in matches) {
      names.addAll(CourtScheduleEngine.playerKeys(m));
    }
    final sorted = names.toList()..sort();
    final chosen = query.isEmpty
        ? (sorted.isEmpty ? '' : sorted.first)
        : sorted.cast<String?>().firstWhere(
              (n) => n!.contains(query),
              orElse: () => null,
            ) ??
            '';
    final mine = chosen.isEmpty
        ? <LiveMatch>[]
        : matches.where((m) {
            return CourtScheduleEngine.playerKeys(m).any(
              (k) => CourtScheduleEngine.sameParticipant(k, chosen, identity),
            );
          }).toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final categories = mine.map((m) => m.category.shortLabel).toSet().join(', ');
    int? gap;
    for (var i = 0; i < mine.length - 1; i++) {
      final g = CourtScheduleEngine.restGapMinutes(mine[i], mine[i + 1]);
      gap = gap == null ? g : (g < gap ? g : gap);
    }
    final compliant = gap != null && gap >= 15;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Player Schedule',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('timetable-player-search'),
            controller: search,
            onChanged: (_) => onChanged(),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              prefixIcon: const Icon(Icons.search, size: 18),
              hintText: sorted.isEmpty ? 'No players scheduled' : _pretty(sorted.first),
              border: const OutlineInputBorder(),
            ),
          ),
          if (chosen.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _pretty(chosen),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            Text(
              categories.isEmpty
                  ? 'No matches on this day'
                  : 'Playing in $categories',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (mine.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Search a player to see their day.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 32,
                dataRowMinHeight: 36,
                dataRowMaxHeight: 44,
                columns: const [
                  DataColumn(label: Text('Time')),
                  DataColumn(label: Text('Category')),
                  DataColumn(label: Text('Round')),
                  DataColumn(label: Text('Court')),
                  DataColumn(label: Text('Status')),
                ],
                rows: [
                  for (final m in mine)
                    DataRow(
                      cells: [
                        DataCell(
                          Text(
                            '${_clock(m.startTime.toLocal())} – ${_clock(CourtScheduleEngine.effectiveEnd(m))}',
                          ),
                          onTap: () => onOpen(m),
                        ),
                        DataCell(Text(m.category.shortLabel)),
                        DataCell(Text(CourtScheduleEngine.roundCode(m.round))),
                        DataCell(Text(m.court)),
                        DataCell(Text(_statusLabel(m))),
                      ],
                    ),
                ],
              ),
            ),
          if (gap != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Text(
                compliant
                    ? 'Rest: $gap min · Compliant'
                    : 'Rest: $gap min · Need 15 min',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: compliant
                      ? const Color(0xFF146C43)
                      : const Color(0xFF8A5A12),
                  fontSize: 12.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PlayerAlerts extends StatelessWidget {
  final String tournamentId;
  final List<LiveMatch> matches;
  final List<PlayerRestClash> clashes;
  final ValueChanged<LiveMatch> onOpen;

  const _PlayerAlerts({
    required this.tournamentId,
    required this.matches,
    required this.clashes,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final items = <_Alert>[];
    for (final c in clashes) {
      items.add(_Alert(
        title: '${_pretty(c.playerLabel)} – ${c.gapMinutes < 0 ? 'matches overlap' : 'only ${c.gapMinutes} min rest'}',
        detail:
            '${c.later.category.shortLabel} ${CourtScheduleEngine.roundCode(c.later.round)} · ${c.later.court}',
        icon: Icons.timelapse_outlined,
        color: const Color(0xFF8A5A12),
        match: c.later,
      ));
    }
    final now = DateTime.now();
    final regs = AppState.instance.registrationsFor(tournamentId);
    for (final m in matches) {
      if (m.status != LiveMatchStatus.upcoming) continue;
      final start = m.startTime.toLocal();
      final mins = start.difference(now).inMinutes;
      if (mins > 60 || mins < -5) continue;
      if (!m.hasUmpire) {
        items.add(_Alert(
          title: 'Umpire not assigned',
          detail:
              '${m.category.shortLabel} ${CourtScheduleEngine.roundCode(m.round)} · ${m.court} · ${_clock(start)}',
          icon: Icons.sports,
          color: AppColors.textSecondary,
          match: m,
        ));
      }
      for (final name in CourtScheduleEngine.playerKeys(m)) {
        Registration? reg;
        for (final r in regs) {
          final regName = PlayerLabel.bareName(r.playerName).trim().toLowerCase();
          if (regName == name.trim().toLowerCase()) {
            reg = r;
            break;
          }
        }
        if (reg == null) continue;
        if (reg.attendance == AttendanceStatus.present) continue;
        final due = mins <= 15;
        items.add(_Alert(
          title: reg.attendance == AttendanceStatus.absent
              ? '${_pretty(name)} – Marked absent'
              : due
                  ? '${_pretty(name)} – Check-in due in $mins min'
                  : '${_pretty(name)} – Not checked in',
          detail:
              '${m.category.shortLabel} ${CourtScheduleEngine.roundCode(m.round)} · ${_clock(start)}',
          icon: reg.attendance == AttendanceStatus.absent
              ? Icons.person_off_outlined
              : Icons.person_outline,
          color: const Color(0xFFB45309),
          match: m,
        ));
      }
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Player Alerts',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
              ),
              Text(
                '${items.length}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppColors.brand,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No rest, check-in, or umpire alerts for this day.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
              ),
            )
          else
            for (final item in items.take(6))
              InkWell(
                onTap: () => onOpen(item.match),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(item.icon, size: 18, color: item.color),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: AppColors.navy,
                              ),
                            ),
                            Text(
                              item.detail,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _Alert {
  final String title;
  final String detail;
  final IconData icon;
  final Color color;
  final LiveMatch match;

  const _Alert({
    required this.title,
    required this.detail,
    required this.icon,
    required this.color,
    required this.match,
  });
}

