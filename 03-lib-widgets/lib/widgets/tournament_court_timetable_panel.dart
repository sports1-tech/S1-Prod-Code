import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/court_schedule_engine.dart';
import '../utils/open_match.dart';
import 'common.dart';
import 'auto_schedule_dialog.dart';
import 'court_timetable_board.dart';
import 'tournament_schedule_panel.dart';

const _allCourts = '__all__';

/// Organiser court planner: start time · interval · category · court · Generate.
/// End times are calculated automatically. Courts may host multiple categories
/// sequentially; overlaps on the same court are rejected.
class TournamentCourtTimetablePanel extends StatefulWidget {
  final Tournament tournament;

  const TournamentCourtTimetablePanel({super.key, required this.tournament});

  @override
  State<TournamentCourtTimetablePanel> createState() =>
      _TournamentCourtTimetablePanelState();
}

class _TournamentCourtTimetablePanelState
    extends State<TournamentCourtTimetablePanel> {
  late DateTime _day;
  late TimeOfDay _sessionStart;
  int _slotMinutes = 15;
  LeaderboardCategory? _category;
  String? _court;
  String? _filterError;
  bool _generating = false;
  bool _showCategoryLabels = false;

  Tournament get t => widget.tournament;

  @override
  void initState() {
    super.initState();
    _day = DateTime(t.start.year, t.start.month, t.start.day);
    _sessionStart = _defaultSessionStart(t);
    _category = t.categories.isEmpty ? null : t.categories.first;
    _court = _courts.isEmpty ? null : _courts.first;
  }

  @override
  void didUpdateWidget(covariant TournamentCourtTimetablePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tournament.id != widget.tournament.id ||
        oldWidget.tournament.courtCount != widget.tournament.courtCount) {
      _category = t.categories.isEmpty ? null : t.categories.first;
      _court = _courts.isEmpty ? null : _courts.first;
    }
  }

  static TimeOfDay _defaultSessionStart(Tournament t) {
    DateTime? earliest;
    for (final entry in t.categorySchedule) {
      final at = entry.startsAt.toLocal();
      if (earliest == null || at.isBefore(earliest)) earliest = at;
    }
    if (earliest != null &&
        (earliest.hour != 0 || earliest.minute != 0)) {
      return TimeOfDay(hour: earliest.hour, minute: earliest.minute);
    }
    final fromStart = TimeOfDay(hour: t.start.hour, minute: t.start.minute);
    if (fromStart.hour == 0 && fromStart.minute == 0) {
      return const TimeOfDay(hour: 9, minute: 0);
    }
    return fromStart;
  }

  List<LiveMatch> get _allMatches =>
      AppState.instance.matchesFor(t.id).where((m) {
        if (m.teamA == 'BYE' || m.teamB == 'BYE') return false;
        return true;
      }).toList();

  List<String> get _courts {
    final labels = t.isCricket ? t.pitchLabels : t.courtLabels;
    if (labels.isNotEmpty) return labels;
    return const ['Court 1'];
  }

  DateTime get _sessionStartAt => DateTime(
        _day.year,
        _day.month,
        _day.day,
        _sessionStart.hour,
        _sessionStart.minute,
      );

  Future<void> _pickDay() async {
    final first = DateTime(t.start.year, t.start.month, t.start.day)
        .subtract(const Duration(days: 1));
    final last = DateTime(t.end.year, t.end.month, t.end.day)
        .add(const Duration(days: 2));
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: first,
      lastDate: last.isBefore(first) ? first : last,
    );
    if (picked != null && mounted) {
      setState(() {
        _day = DateTime(picked.year, picked.month, picked.day);
        _filterError = null;
      });
    }
  }

  Future<void> _pickSessionStart() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _sessionStart,
    );
    if (picked != null && mounted) {
      setState(() {
        _sessionStart = picked;
        _filterError = null;
      });
    }
  }

  String? _validateFilters() {
    if (_category == null) return 'Select a category';
    if (_court == _allCourts) {
      if (_courts.length < 2) return 'Add at least two courts to use All courts';
    } else if (_court == null || _court!.trim().isEmpty) {
      return 'Select a court';
    }
    if (_slotMinutes < 5 || _slotMinutes > 180) {
      return 'Interval must be between 5 and 180 minutes';
    }
    return null;
  }

  Future<void> _generate() async {
    final validation = _validateFilters();
    if (validation != null) {
      setState(() => _filterError = validation);
      return;
    }
    if (_generating) return;
    setState(() {
      _generating = true;
      _filterError = null;
    });

    final err = _court == _allCourts
        ? AppState.instance.generateCourtTimetable(
            tournamentId: t.id,
            sessionStart: _sessionStartAt,
            slotMinutes: _slotMinutes,
            category: _category!,
            court: _courts.first,
            spreadCourts: _courts,
          )
        : AppState.instance.generateCourtTimetable(
            tournamentId: t.id,
            sessionStart: _sessionStartAt,
            slotMinutes: _slotMinutes,
            category: _category!,
            court: _court!,
          );

    if (!mounted) return;
    if (err != null) {
      setState(() {
        _generating = false;
        _filterError = err;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }

    final where = _court == _allCourts ? 'all courts' : _court;
    setState(() {
      _generating = false;
      _filterError = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Placed on $where. They are on the calendar below.')),
    );
  }

  Future<void> _editMatch(LiveMatch match) async {
    final courts = _courts;
    var court = match.court.trim().isEmpty ? courts.first : match.court.trim();
    var time = TimeOfDay.fromDateTime(match.startTime.toLocal());
    var slot = match.scheduleSlotMinutes.clamp(5, 180);
    var teamA = match.teamA;
    var teamB = match.teamB;
    var fixed = match.scheduleFixed;
    String? localError;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              title: const Text('Edit match'),
              content: SizedBox(
                width: 400,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${match.category.shortLabel} · ${match.round}',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: teamA,
                        decoration: const InputDecoration(
                          labelText: 'Side A',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (v) => teamA = v,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        initialValue: teamB,
                        decoration: const InputDecoration(
                          labelText: 'Side B',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (v) => teamB = v,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: courts.contains(court) ? court : courts.first,
                        decoration: const InputDecoration(
                          labelText: 'Court',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: [
                          for (final c in courts)
                            DropdownMenuItem(value: c, child: Text(c)),
                        ],
                        onChanged: (v) {
                          if (v != null) setLocal(() => court = v);
                        },
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: time,
                          );
                          if (picked != null) setLocal(() => time = picked);
                        },
                        icon: const Icon(Icons.schedule, size: 18),
                        label: Text(
                          'Start · ${time.format(ctx)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<int>(
                        value: slot,
                        decoration: const InputDecoration(
                          labelText: 'Duration (minutes)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: [
                          for (final m in const [
                            10, 15, 20, 25, 30, 35, 40, 45, 50, 60, 75, 90
                          ])
                            DropdownMenuItem(
                              value: m,
                              child: Text('$m min'),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setLocal(() => slot = v);
                        },
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Keep fixed time'),
                        subtitle: const Text(
                          'Automatic court updates will not move this match',
                        ),
                        value: fixed,
                        onChanged: (v) => setLocal(() => fixed = v),
                      ),
                      if (localError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          localError!,
                          style: const TextStyle(
                            color: Color(0xFFB45309),
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () async {
                    final start = DateTime(
                      _day.year,
                      _day.month,
                      _day.day,
                      time.hour,
                      time.minute,
                    );
                    final state = AppState.instance;
                    final err = state.assignMatchSchedule(
                      match.id,
                      startTime: start,
                      court: court,
                      slotMinutes: slot,
                      scheduleFixed: fixed,
                      teamA: teamA,
                      teamB: teamB,
                    );
                    if (err == null) {
                      if (ctx.mounted) Navigator.pop(ctx, true);
                      return;
                    }

                    final cascade = state.delayCascadePreview(
                      match.id,
                      startTime: start,
                      court: court,
                      slotMinutes: slot,
                      teamA: teamA,
                      teamB: teamB,
                    );
                    if (cascade == null) {
                      setLocal(() => localError = err);
                      return;
                    }

                    final delayLabel = cascade.delayMinutes == 1
                        ? '1 minute'
                        : '${cascade.delayMinutes} minutes';
                    final count = cascade.subsequent.length;
                    final move = await showDialog<bool>(
                      context: ctx,
                      builder: (askCtx) => AlertDialog(
                        title: const Text('Delay later matches?'),
                        content: Text(
                          '${cascade.conflictSummary}\n\n'
                          'Move the next $count match'
                          '${count == 1 ? '' : 'es'} on ${cascade.court} '
                          'forward by $delayLabel as well?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(askCtx, false),
                            child: const Text('No, keep times'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(askCtx, true),
                            child: const Text('Yes, shift them'),
                          ),
                        ],
                      ),
                    );
                    if (move != true) {
                      setLocal(() => localError = err);
                      return;
                    }

                    final cascadeErr = state.assignMatchScheduleWithDelayCascade(
                      match.id,
                      startTime: start,
                      court: court,
                      slotMinutes: slot,
                      scheduleFixed: fixed,
                      teamA: teamA,
                      teamB: teamB,
                    );
                    if (cascadeErr != null) {
                      setLocal(() => localError = cascadeErr);
                      return;
                    }
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
    if (ok == true && mounted) setState(() {});
  }

  void _dropMatch(LiveMatch match, String court, DateTime start) {
    if (match.status == LiveMatchStatus.finished) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Finished matches stay on their original time')),
      );
      return;
    }
    final slot = CourtScheduleEngine.slotMinutesOf(
      match,
      fallback: _slotMinutes,
    );
    final String? err;
    if (CourtScheduleEngine.isFinalRound(match) && match.court.trim().isEmpty) {
      err = AppState.instance.scheduleFinalMatch(
        matchId: match.id,
        startTime: start,
        court: court,
        slotMinutes: slot,
      );
    } else {
      err = AppState.instance.assignMatchSchedule(
        match.id,
        startTime: start,
        court: court,
        slotMinutes: slot,
      );
    }
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    setState(() {});
  }

  void _publishDay(List<LiveMatch> placed) {
    if (placed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Place matches before publishing.')),
      );
      return;
    }
    final identity = (String name) =>
        AppState.instance.timetablePlayerIdentity(t.id, name);
    final clashes = CourtScheduleEngine.restClashes(
      matches: placed,
      identityOf: identity,
    );
    final overlaps = CourtScheduleEngine.courtOverlaps(matches: placed);
    final umpires = CourtScheduleEngine.umpireOverlaps(matches: placed);
    if (clashes.isNotEmpty || overlaps.isNotEmpty || umpires.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Resolve scheduling conflicts before publishing.'),
        ),
      );
      return;
    }
    var published = 0;
    for (final m in placed) {
      if (m.status == LiveMatchStatus.finished || m.scheduleFixed) continue;
      final err = AppState.instance.assignMatchSchedule(
        m.id,
        scheduleFixed: true,
        slotMinutes: CourtScheduleEngine.slotMinutesOf(
          m,
          fallback: _slotMinutes,
        ),
      );
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
        return;
      }
      published++;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          published == 0
              ? 'This timetable is already published.'
              : 'Published $published matches. Auto schedule will leave them in place.',
        ),
      ),
    );
    setState(() {});
  }

  Future<void> _scheduleFinal(LiveMatch match) async {
    final gate = AppState.instance.finalsSchedulingEligibility(
      tournamentId: t.id,
      category: match.category,
    );
    if (!gate.eligible) {
      final names = gate.outstanding
          .map((s) => '${s.round}: ${s.teamA} vs ${s.teamB}')
          .join('\n');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Complete all semifinals first.\n$names',
          ),
        ),
      );
      return;
    }

    final courts = _courts;
    var court = courts.first;
    var time = _sessionStart;
    var slot = _slotMinutes;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              title: Text('Schedule ${match.category.shortLabel} Final'),
              content: SizedBox(
                width: 360,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${match.teamA} vs ${match.teamB}'),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      value: court,
                      decoration: const InputDecoration(
                        labelText: 'Court',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final c in courts)
                          DropdownMenuItem(value: c, child: Text(c)),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => court = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: ctx,
                          initialTime: time,
                        );
                        if (picked != null) setLocal(() => time = picked);
                      },
                      icon: const Icon(Icons.schedule, size: 18),
                      label: Text('Start · ${time.format(ctx)}'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: slot,
                      decoration: const InputDecoration(
                        labelText: 'Duration (minutes)',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final m in const [15, 20, 30, 45, 60])
                          DropdownMenuItem(value: m, child: Text('$m min')),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => slot = v);
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
    if (ok != true || !mounted) return;
    final start = DateTime(
      _day.year,
      _day.month,
      _day.day,
      time.hour,
      time.minute,
    );
    final err = AppState.instance.scheduleFinalMatch(
      matchId: match.id,
      startTime: start,
      court: court,
      slotMinutes: slot,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(err ?? 'Final scheduled')),
    );
    if (err == null) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) => _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 720;
    final courts = _courts;
    final placed = _allMatches.where((m) {
      final local = m.startTime.toLocal();
      final onDay = local.year == _day.year &&
          local.month == _day.month &&
          local.day == _day.day;
      return onDay && courts.contains(m.court.trim());
    }).toList();
    final unplaced = _allMatches.where((m) {
      if (m.status == LiveMatchStatus.finished) return false;
      if (CourtScheduleEngine.isFinalRound(m)) return false;
      if (m.teamA == 'BYE' || m.teamB == 'BYE') return false;
      final court = m.court.trim();
      return court.isEmpty || !courts.contains(court);
    }).toList()
      ..sort((a, b) {
        final byCat = a.category.index.compareTo(b.category.index);
        if (byCat != 0) return byCat;
        return a.fixtureOrder.compareTo(b.fixtureOrder);
      });

    final finals = _allMatches
        .where(CourtScheduleEngine.isFinalRound)
        .toList()
      ..sort((a, b) => a.category.index.compareTo(b.category.index));

    return SoftCard(
      padding: EdgeInsets.fromLTRB(phone ? 14 : 20, 18, phone ? 14 : 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t.isCricket ? 'Pitch timetable' : 'Court timetable',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            t.isCricket
                ? 'Pick a start time, interval, category, and pitch, then Generate. '
                    'Choose All pitches to fill every pitch in the same wave.'
                : 'Pick a start time, interval, category, and court, then Generate. '
                    'Every upcoming match in that draw is lined up on the calendar. '
                    'Choose All courts to fill every court in the same wave. '
                    'Drag a match if you need to move it.',
            style: TextStyle(
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          _FilterPanel(
            dayLabel: Fmt.dateShort(_day),
            startLabel: _sessionStart.format(context),
            slotMinutes: _slotMinutes,
            categories: t.categories,
            category: _category,
            courts: courts,
            court: _court,
            error: _filterError,
            generating: _generating,
            onPickDay: _pickDay,
            onPickStart: _pickSessionStart,
            onSlotChanged: (v) => setState(() {
              _slotMinutes = v;
              _filterError = null;
            }),
            onCategoryChanged: (v) => setState(() {
              _category = v;
              _filterError = null;
            }),
            onCourtChanged: (v) => setState(() {
              _court = v;
              _filterError = null;
            }),
            onGenerate: _generate,
          ),
            const SizedBox(height: 20),
          if (_allMatches.isNotEmpty) ...[
            CourtTimetableBoard(
              tournament: t,
              day: _day,
              courts: courts,
              dayMatches: placed,
              unplacedCount: unplaced.length +
                  finals.where((f) => f.court.trim().isEmpty).length,
              scheduling: _generating,
              onPickDay: _pickDay,
              onAutoSchedule: () => showAutoScheduleDialog(context, t),
              onPublish: () => _publishDay(placed),
              onEdit: _editMatch,
              onView: (m) => openMatchScoreboard(context, m.id),
            ),
            const SizedBox(height: 18),
          ],
          if (_allMatches.isEmpty)
            const EmptyStateBox(
              'Generate the draw first, then come back here to place matches on courts.',
            )
          else ...[
            Text(
              'Drag to move · ${Fmt.dateShort(_day)}',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 10),
            _CalendarBoard(
              courts: courts,
              day: _day,
              sessionStart: _sessionStart,
              placed: placed,
              unplaced: unplaced,
              onEdit: _editMatch,
              onDrop: _dropMatch,
            ),
            if (finals.isNotEmpty) ...[
              const SizedBox(height: 22),
              Text(
                'Finals (manual)',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Finals stay TBD for court and time until you schedule them '
                'after all required semifinals are completed.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 10),
              for (final f in finals)
                _FinalRow(
                  match: f,
                  onSchedule: () => _scheduleFinal(f),
                  onEdit: f.court.trim().isEmpty ? null : () => _editMatch(f),
                ),
            ],
          ],
          const SizedBox(height: 22),
          InkWell(
            onTap: () =>
                setState(() => _showCategoryLabels = !_showCategoryLabels),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(
                    _showCategoryLabels
                        ? Icons.expand_less
                        : Icons.expand_more,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'Category day labels (optional)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_showCategoryLabels) ...[
            const SizedBox(height: 8),
            TournamentSchedulePanel(tournament: t),
          ],
        ],
      ),
    );
  }
}

class _FilterPanel extends StatelessWidget {
  final String dayLabel;
  final String startLabel;
  final int slotMinutes;
  final List<LeaderboardCategory> categories;
  final LeaderboardCategory? category;
  final List<String> courts;
  final String? court;
  final String? error;
  final bool generating;
  final VoidCallback onPickDay;
  final VoidCallback onPickStart;
  final ValueChanged<int> onSlotChanged;
  final ValueChanged<LeaderboardCategory?> onCategoryChanged;
  final ValueChanged<String?> onCourtChanged;
  final VoidCallback onGenerate;

  const _FilterPanel({
    required this.dayLabel,
    required this.startLabel,
    required this.slotMinutes,
    required this.categories,
    required this.category,
    required this.courts,
    required this.court,
    required this.error,
    required this.generating,
    required this.onPickDay,
    required this.onPickStart,
    required this.onSlotChanged,
    required this.onCategoryChanged,
    required this.onCourtChanged,
    required this.onGenerate,
  });

  @override
  Widget build(BuildContext context) {
    final fields = <Widget>[
      _LabeledField(
        label: 'Start date',
        child: _ChipButton(
          icon: Icons.calendar_today_outlined,
          label: dayLabel,
          onTap: onPickDay,
        ),
      ),
      _LabeledField(
        label: 'Start time',
        child: _ChipButton(
          icon: Icons.play_arrow_rounded,
          label: startLabel,
          onTap: onPickStart,
        ),
      ),
      _LabeledField(
        label: 'Interval (min)',
        child: DropdownButtonFormField<int>(
          value: slotMinutes,
          isExpanded: true,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          items: [
            for (final m in const [10, 15, 20, 25, 30, 35, 40, 45, 50, 60])
              DropdownMenuItem(value: m, child: Text('$m')),
          ],
          onChanged: (v) {
            if (v != null) onSlotChanged(v);
          },
        ),
      ),
      _LabeledField(
        label: 'Category',
        child: DropdownButtonFormField<LeaderboardCategory>(
          value: category != null && categories.contains(category)
              ? category
              : (categories.isEmpty ? null : categories.first),
          isExpanded: true,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          items: [
            for (final c in categories)
              DropdownMenuItem(value: c, child: Text(c.shortLabel)),
          ],
          onChanged: onCategoryChanged,
        ),
      ),
      _LabeledField(
        label: courts.any((c) => c.startsWith('Pitch')) ? 'Pitch' : 'Court',
        child: DropdownButtonFormField<String>(
          value: court == _allCourts && courts.length > 1
              ? _allCourts
              : court != null && courts.contains(court)
                  ? court
                  : (courts.isEmpty ? null : courts.first),
          isExpanded: true,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          items: [
            if (courts.length > 1)
              DropdownMenuItem(
                value: _allCourts,
                child: Text(
                  courts.any((c) => c.startsWith('Pitch'))
                      ? 'All pitches'
                      : 'All courts',
                ),
              ),
            for (final c in courts)
              DropdownMenuItem(value: c, child: Text(c)),
          ],
          onChanged: onCourtChanged,
        ),
      ),
    ];

    Widget generateButton({required bool expand}) {
      final button = SizedBox(
        height: 44,
        child: FilledButton.icon(
          onPressed: generating ? null : onGenerate,
          icon: generating
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_awesome, size: 18),
          label: Text(generating ? 'Saving…' : 'Generate'),
        ),
      );
      // A stretch column already gives the stacked button the full panel width.
      // On one row, align left so the button keeps its own width.
      return expand ? button : Align(alignment: Alignment.centerLeft, child: button);
    }

    final errorText = error == null
        ? null
        : Text(
            error!,
            style: const TextStyle(
              color: Color(0xFFB45309),
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              height: 1.35,
            ),
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final stack = !width.isFinite || width < 860;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (stack)
              for (final f in fields) ...[
                f,
                const SizedBox(height: 10),
              ]
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < fields.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: fields[i]),
                  ],
                ],
              ),
            if (!stack) const SizedBox(height: 12),
            generateButton(expand: stack),
            if (errorText != null) ...[
              const SizedBox(height: 8),
              errorText,
            ],
          ],
        );
      },
    );
  }
}

class _LabeledField extends StatelessWidget {
  final String label;
  final Widget child;

  const _LabeledField({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        child,
      ],
    );
  }
}

class _ChipButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ChipButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceMuted,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 44,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(icon, size: 16, color: AppColors.navy),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                      fontSize: 13,
                    ),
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

class _CalendarBoard extends StatefulWidget {
  final List<String> courts;
  final DateTime day;
  final TimeOfDay sessionStart;
  final List<LiveMatch> placed;
  final List<LiveMatch> unplaced;
  final ValueChanged<LiveMatch> onEdit;
  final void Function(LiveMatch match, String court, DateTime start) onDrop;

  const _CalendarBoard({
    required this.courts,
    required this.day,
    required this.sessionStart,
    required this.placed,
    required this.unplaced,
    required this.onEdit,
    required this.onDrop,
  });

  @override
  State<_CalendarBoard> createState() => _CalendarBoardState();
}

class _CalendarBoardState extends State<_CalendarBoard> {
  static const _rowHeight = 72.0;
  static const _headerHeight = 48.0;
  static const _pxPerMinute = _rowHeight / 30;

  final Map<String, GlobalKey> _laneKeys = {};
  String? _dragId;
  String? _hoverCourt;
  DateTime? _hoverStart;

  GlobalKey _laneKey(String court) =>
      _laneKeys.putIfAbsent(court, GlobalKey.new);

  LiveMatch? _matchById(String id) {
    for (final m in widget.placed) {
      if (m.id == id) return m;
    }
    for (final m in widget.unplaced) {
      if (m.id == id) return m;
    }
    return null;
  }

  ({DateTime start, DateTime end}) get _window =>
      CourtScheduleEngine.calendarWindow(
        day: widget.day,
        sessionStart: widget.sessionStart,
        starts: [for (final m in widget.placed) m.startTime.toLocal()],
        ends: [for (final m in widget.placed) m.plannedEndTime.toLocal()],
      );

  DateTime? _startFor(String court, Offset global, LiveMatch match) {
    final box = _laneKey(court).currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final local = box.globalToLocal(global);
    final window = _window;
    final maxMins = window.end.difference(window.start).inMinutes -
        CourtScheduleEngine.slotMinutesOf(match);
    var start = CourtScheduleEngine.snapPointerToStart(
      gridStart: window.start,
      localDy: local.dy,
      pxPerMinute: _pxPerMinute,
    );
    final cap = window.start.add(Duration(minutes: maxMins < 0 ? 0 : maxMins));
    if (start.isAfter(cap)) start = cap;
    return start;
  }

  void _hover(String court, DragTargetDetails<String> details) {
    final match = _matchById(details.data);
    if (match == null) return;
    final start = _startFor(court, details.offset, match);
    if (start == null) return;
    if (_hoverCourt == court && _hoverStart == start && _dragId == match.id) {
      return;
    }
    setState(() {
      _dragId = match.id;
      _hoverCourt = court;
      _hoverStart = start;
    });
  }

  void _drop(String court, DragTargetDetails<String> details) {
    final match = _matchById(details.data);
    final start = match == null ? null : _startFor(court, details.offset, match);
    setState(() {
      _dragId = null;
      _hoverCourt = null;
      _hoverStart = null;
    });
    if (match == null || start == null) return;
    if (match.status == LiveMatchStatus.finished) return;
    final sameCourt = match.court.trim() == court;
    final sameTime = match.startTime.toLocal().difference(start).inMinutes.abs() < 1;
    if (sameCourt && sameTime) return;
    widget.onDrop(match, court, start);
  }

  @override
  Widget build(BuildContext context) {
    final window = _window;
    final slots = window.end.difference(window.start).inMinutes ~/ 30;
    final gridHeight = slots * _rowHeight;
    final conflictIds = _conflicts(widget.placed);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.unplaced.isNotEmpty) ...[
          Text(
            'Not on a court — drag onto the grid',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in widget.unplaced)
                _DragChip(
                  match: m,
                  onDragStarted: () => setState(() => _dragId = m.id),
                  onDragEnd: () => setState(() {
                    _dragId = null;
                    _hoverCourt = null;
                    _hoverStart = null;
                  }),
                  onTap: () => widget.onEdit(m),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFF0E1525),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF243044)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                const gutter = 78.0;
                final available = (constraints.maxWidth - gutter).clamp(180.0, 4000.0);
                final natural = available / widget.courts.length;
                final lane = natural < 188 ? 188.0 : natural;
                final board = SizedBox(
                  width: lane * widget.courts.length,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final court in widget.courts)
                        SizedBox(
                          width: lane,
                          child: _CourtLane(
                            laneKey: _laneKey(court),
                            court: court,
                            matches: [
                              for (final m in widget.placed)
                                if (m.court.trim() == court) m,
                            ],
                            windowStart: window.start,
                            slots: slots,
                            gridHeight: gridHeight,
                            conflictIds: conflictIds,
                            dragId: _dragId,
                            hoverStart: _hoverCourt == court ? _hoverStart : null,
                            hoverMatch: _hoverCourt == court && _dragId != null
                                ? _matchById(_dragId!)
                                : null,
                            onEdit: widget.onEdit,
                            onHover: (details) => _hover(court, details),
                            onLeave: () {
                              if (_hoverCourt == court) {
                                setState(() {
                                  _hoverCourt = null;
                                  _hoverStart = null;
                                });
                              }
                            },
                            onDrop: (details) => _drop(court, details),
                            onDragStarted: (id) => setState(() => _dragId = id),
                            onDragEnd: () => setState(() {
                              _dragId = null;
                              _hoverCourt = null;
                              _hoverStart = null;
                            }),
                          ),
                        ),
                    ],
                  ),
                );
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _TimeGutter(
                      start: window.start,
                      slots: slots,
                      height: gridHeight,
                    ),
                    Expanded(
                      child: lane * widget.courts.length > available + 1
                          ? SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: board,
                            )
                          : board,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Set<String> _conflicts(List<LiveMatch> matches) {
    final ids = <String>{};
    final byCourt = <String, List<LiveMatch>>{};
    for (final m in matches) {
      byCourt.putIfAbsent(m.court.trim(), () => []).add(m);
    }
    for (final list in byCourt.values) {
      for (var i = 0; i < list.length; i++) {
        for (var j = i + 1; j < list.length; j++) {
          if (CourtScheduleEngine.windowsOverlap(list[i], list[j])) {
            ids.add(list[i].id);
            ids.add(list[j].id);
          }
        }
      }
    }
    return ids;
  }
}

class _TimeGutter extends StatelessWidget {
  final DateTime start;
  final int slots;
  final double height;

  const _TimeGutter({
    required this.start,
    required this.slots,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 78,
      child: Column(
        children: [
          const SizedBox(height: _CalendarBoardState._headerHeight),
          SizedBox(
            height: height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (var i = 0; i < slots; i++)
                  Positioned(
                    top: i * _CalendarBoardState._rowHeight - 8,
                    left: 0,
                    right: 8,
                    child: Text(
                      _clock(start.add(Duration(minutes: i * 30))),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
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
}

class _CourtLane extends StatelessWidget {
  final GlobalKey laneKey;
  final String court;
  final List<LiveMatch> matches;
  final DateTime windowStart;
  final int slots;
  final double gridHeight;
  final Set<String> conflictIds;
  final String? dragId;
  final DateTime? hoverStart;
  final LiveMatch? hoverMatch;
  final ValueChanged<LiveMatch> onEdit;
  final void Function(DragTargetDetails<String> details) onHover;
  final VoidCallback onLeave;
  final void Function(DragTargetDetails<String> details) onDrop;
  final ValueChanged<String> onDragStarted;
  final VoidCallback onDragEnd;

  const _CourtLane({
    required this.laneKey,
    required this.court,
    required this.matches,
    required this.windowStart,
    required this.slots,
    required this.gridHeight,
    required this.conflictIds,
    required this.dragId,
    required this.hoverStart,
    required this.hoverMatch,
    required this.onEdit,
    required this.onHover,
    required this.onLeave,
    required this.onDrop,
    required this.onDragStarted,
    required this.onDragEnd,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0xFF243044))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: _CalendarBoardState._headerHeight,
            alignment: Alignment.center,
            color: const Color(0xFF121A2B),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.circle, size: 8, color: Color(0xFF64748B)),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    court,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFE2E8F0),
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
          DragTarget<String>(
            onMove: onHover,
            onLeave: (_) => onLeave(),
            onAcceptWithDetails: onDrop,
            builder: (context, candidate, rejected) {
              return SizedBox(
                key: laneKey,
                height: gridHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Column(
                      children: [
                        for (var i = 0; i < slots; i++)
                          Container(
                            height: _CalendarBoardState._rowHeight,
                            decoration: const BoxDecoration(
                              border: Border(
                                top: BorderSide(color: Color(0xFF243044)),
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (hoverStart != null && hoverMatch != null)
                      Positioned(
                        top: _topFor(hoverStart!),
                        left: 6,
                        right: 6,
                        height: _heightFor(hoverMatch!),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: _accent(hoverMatch!).withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _accent(hoverMatch!)),
                          ),
                        ),
                      ),
                    for (final m in matches)
                      Positioned(
                        top: _topFor(m.startTime.toLocal()),
                        left: 6,
                        right: 6,
                        height: _heightFor(m),
                        child: _EventCard(
                          match: m,
                          conflict: conflictIds.contains(m.id),
                          faded: dragId == m.id,
                          onTap: () => onEdit(m),
                          onDragStarted: () => onDragStarted(m.id),
                          onDragEnd: onDragEnd,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  double _topFor(DateTime start) {
    final mins = start.difference(windowStart).inMinutes;
    return mins * _CalendarBoardState._pxPerMinute;
  }

  double _heightFor(LiveMatch match) {
    final mins = CourtScheduleEngine.slotMinutesOf(match);
    final h = mins * _CalendarBoardState._pxPerMinute - 6;
    return h < 46 ? 46 : h;
  }
}

class _DragChip extends StatelessWidget {
  final LiveMatch match;
  final VoidCallback onDragStarted;
  final VoidCallback onDragEnd;
  final VoidCallback onTap;

  const _DragChip({
    required this.match,
    required this.onDragStarted,
    required this.onDragEnd,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final card = _EventCard(
      match: match,
      conflict: false,
      faded: false,
      onTap: onTap,
      onDragStarted: onDragStarted,
      onDragEnd: onDragEnd,
      compact: true,
    );
    return SizedBox(width: 220, height: 64, child: card);
  }
}

class _EventCard extends StatelessWidget {
  final LiveMatch match;
  final bool conflict;
  final bool faded;
  final bool compact;
  final VoidCallback onTap;
  final VoidCallback onDragStarted;
  final VoidCallback onDragEnd;

  const _EventCard({
    required this.match,
    required this.conflict,
    required this.faded,
    required this.onTap,
    required this.onDragStarted,
    required this.onDragEnd,
    this.compact = false,
  });

  bool get _locked => match.status == LiveMatchStatus.finished;

  @override
  Widget build(BuildContext context) {
    final face = _face(faded: faded);
    if (_locked) return face;
    return Draggable<String>(
      data: match.id,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      onDragStarted: onDragStarted,
      onDragEnd: (_) => onDragEnd(),
      feedback: SizedBox(
        width: 210,
        child: Material(
          color: Colors.transparent,
          child: _face(faded: false),
        ),
      ),
      childWhenDragging: const SizedBox.shrink(),
      child: face,
    );
  }

  Widget _face({required bool faded}) {
    final accent = _accent(match);
    return Opacity(
      opacity: faded ? 0.28 : 1,
      child: Material(
        color: conflict ? const Color(0xFF3F2A12) : const Color(0xFF1A2438),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: accent, width: 3),
                top: const BorderSide(color: Color(0xFF334155)),
                right: const BorderSide(color: Color(0xFF334155)),
                bottom: const BorderSide(color: Color(0xFF334155)),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        _clock(match.startTime.toLocal()),
                        style: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          match.round,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (_badge(match) != null) _badge(match)!,
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_side(match.teamA)} vs ${_side(match.teamB)}',
                    maxLines: compact ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFF8FAFC),
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      height: 1.2,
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

Color _accent(LiveMatch match) {
  if (match.status == LiveMatchStatus.live) return const Color(0xFFFF4D6D);
  final round = match.round.toLowerCase();
  if (CourtScheduleEngine.isFinalRound(match)) return const Color(0xFFC084FC);
  if (round.contains('semi')) return const Color(0xFFFBBF24);
  if (round.contains('quarter')) return const Color(0xFF22D3EE);
  return const Color(0xFF818CF8);
}

Widget? _badge(LiveMatch match) {
  late final String label;
  late final Color bg;
  late final Color fg;
  if (match.status == LiveMatchStatus.live) {
    label = 'LIVE';
    bg = const Color(0xFF7F1D1D);
    fg = const Color(0xFFFECACA);
  } else if (CourtScheduleEngine.isFinalRound(match)) {
    label = 'Final';
    bg = const Color(0xFF14532D);
    fg = const Color(0xFFBBF7D0);
  } else if (match.scheduleFixed) {
    label = 'Fixed';
    bg = const Color(0xFF1E3A5F);
    fg = const Color(0xFFBFDBFE);
  } else {
    return null;
  }
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: TextStyle(color: fg, fontSize: 9, fontWeight: FontWeight.w800),
    ),
  );
}

String _side(String raw) {
  final name = raw.trim();
  return name.isEmpty ? 'TBD' : name;
}

String _clock(DateTime time) {
  final local = time.toLocal();
  final h12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final m = local.minute.toString().padLeft(2, '0');
  final ap = local.hour >= 12 ? 'PM' : 'AM';
  return '$h12:$m $ap';
}

class _FinalRow extends StatelessWidget {
  final LiveMatch match;
  final VoidCallback onSchedule;
  final VoidCallback? onEdit;

  const _FinalRow({
    required this.match,
    required this.onSchedule,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final court = match.court.trim().isEmpty ? 'TBD' : match.court;
    final hasTime = match.court.trim().isNotEmpty;
    final time = hasTime
        ? CourtScheduleEngine.formatRange(
            match.startTime.toLocal(),
            match.plannedEndTime.toLocal(),
          )
        : 'TBD';
    final teamA = match.teamA.trim().isEmpty ? 'TBD' : match.teamA;
    final teamB = match.teamB.trim().isEmpty ? 'TBD' : match.teamB;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${match.category.shortLabel} Final',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                Text(
                  '$teamA vs $teamB',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
                Text(
                  'Court: $court · Time: $time',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (onEdit != null)
            TextButton(onPressed: onEdit, child: const Text('Edit'))
          else
            FilledButton(
              onPressed: onSchedule,
              child: const Text('Schedule'),
            ),
        ],
      ),
    );
  }
}
