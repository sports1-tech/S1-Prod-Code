import 'dart:ui';

import 'package:flutter/material.dart';

import '../models/auto_schedule_config.dart';
import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/auto_schedule_engine.dart';
import '../utils/court_schedule_engine.dart';

Future<bool?> showAutoScheduleDialog(
  BuildContext context,
  Tournament tournament,
) {
  return showGeneralDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Auto Schedule',
    barrierColor: const Color(0x66101828),
    pageBuilder: (context, _, __) => AutoScheduleDialog(tournament: tournament),
    transitionBuilder: (context, anim, _, child) {
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
        child: FadeTransition(opacity: anim, child: child),
      );
    },
  );
}

class AutoScheduleDialog extends StatefulWidget {
  final Tournament tournament;

  const AutoScheduleDialog({super.key, required this.tournament});

  @override
  State<AutoScheduleDialog> createState() => _AutoScheduleDialogState();
}

class _AutoScheduleDialogState extends State<AutoScheduleDialog> {
  late AutoScheduleConfig _config;
  AutoSchedulePlan? _plan;
  int _step = 0;
  bool _busy = false;
  bool _dirty = false;
  String? _error;

  Tournament get t =>
      AppState.instance.tournamentById(widget.tournament.id) ??
      widget.tournament;

  List<String> get _courts =>
      t.isCricket ? t.pitchLabels : t.courtLabels;

  @override
  void initState() {
    super.initState();
    _config = AutoScheduleEngine.initialFor(
      tournament: t,
      courts: _courts,
    );
  }

  List<LiveMatch> get _matches => AppState.instance.matchesFor(t.id);

  Set<String> get _deferredIds {
    final ids = <String>{};
    for (final m in _matches) {
      if (!CourtScheduleEngine.isFinalRound(m)) continue;
      if (m.scheduleFixed || m.status != LiveMatchStatus.upcoming) continue;
      final gate = AppState.instance.finalsSchedulingEligibility(
        tournamentId: t.id,
        category: m.category,
      );
      if (!gate.eligible) ids.add(m.id);
    }
    return ids;
  }

  void _setConfig(AutoScheduleConfig next) {
    setState(() {
      _config = next;
      _dirty = true;
      _error = null;
    });
  }

  Future<void> _close() async {
    if (_dirty || (_plan != null && _step > 0)) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Discard this setup?'),
          content: const Text(
            'Closing now leaves the current timetable unchanged.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep editing'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Discard'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    Navigator.pop(context, false);
  }

  Future<void> _pickRange() async {
    await _pickDate(start: true);
    if (!mounted) return;
    if (_config.startDate != _config.endDate ||
        t.start != t.end) {
      await _pickDate(start: false);
    }
  }

  Future<void> _pickDate({required bool start}) async {
    final first = AutoScheduleConfig.dateOnly(t.start);
    final last = AutoScheduleConfig.dateOnly(t.end);
    final current = start ? _config.startDate : _config.endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: first,
      lastDate: last.isBefore(first) ? first : last,
    );
    if (picked == null) return;
    final day = AutoScheduleConfig.dateOnly(picked);
    _setConfig(start
        ? _config.copyWith(startDate: day)
        : _config.copyWith(endDate: day));
  }

  Future<void> _pickClock({required bool start}) async {
    final minutes = start ? _config.startMinutes : _config.endMinutes;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (picked == null) return;
    final value = picked.hour * 60 + picked.minute;
    _setConfig(start
        ? _config.copyWith(startMinutes: value)
        : _config.copyWith(endMinutes: value));
  }

  Future<void> _saveDraft() async {
    final err = AppState.instance.saveAutoScheduleConfig(t.id, _config);
    if (!mounted) return;
    setState(() => _error = err);
    if (err == null) {
      setState(() => _dirty = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Auto Schedule draft saved.')),
      );
    }
  }

  Future<void> _generate() async {
    final problem = _config.validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final pool = _matches.where((m) {
      if (m.teamA == 'BYE' || m.teamB == 'BYE') return false;
      if (m.status != LiveMatchStatus.upcoming || m.scheduleFixed) return false;
      return !_deferredIds.contains(m.id);
    });
    if (pool.isEmpty && _deferredIds.isEmpty) {
      setState(() => _error = 'Generate the draw before building a timetable.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    final plan = AutoScheduleEngine.schedule(
      config: _config,
      matches: _matches,
      umpires: t.umpires,
      identityOf: (name) =>
          AppState.instance.timetablePlayerIdentity(t.id, name),
      deferredMatchIds: _deferredIds,
    );
    setState(() {
      _busy = false;
      _plan = plan;
      _step = 1;
    });
  }

  Future<void> _apply({required bool lock}) async {
    final plan = _plan;
    if (plan == null) return;
    setState(() => _busy = true);
    final err = AppState.instance.applyAutoSchedule(
      tournamentId: t.id,
      plan: plan,
      config: _config,
      lock: lock,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
    if (err != null) return;
    if (!lock) {
      setState(() => _dirty = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Draft timetable saved. It is not approved yet.')),
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Timetable approved'),
        content: const Text(
          'This is now the official court timetable. '
          'Later edits use the timetable on the organiser desk.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
      ),
    );
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 980;
    final width = wide ? size.width * 0.86 : size.width - 16;
    final height = size.height * (wide ? 0.94 : 0.96);
    return Center(
      child: Material(
        color: Colors.transparent,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: width.clamp(320, 1240),
            maxHeight: height,
          ),
          child: Container(
            width: width.clamp(320, 1240),
            height: height,
            decoration: BoxDecoration(
              color: const Color(0xFFF7F9FC),
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x330C2340),
                  blurRadius: 28,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              children: [
                _header(),
                if (_error != null)
                  Container(
                    width: double.infinity,
                    color: const Color(0xFFFFF6E8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: Color(0xFF8A5A12),
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: _step == 0
                        ? _configure(wide)
                        : _step == 1
                            ? _preview()
                            : _approve(),
                  ),
                ),
                _footer(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 10, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.brand,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Auto Schedule',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Create an intelligent court timetable with no player clashes and a minimum rest period.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: _steps(),
            ),
          ),
          IconButton(
            onPressed: _busy ? null : _close,
            icon: const Icon(Icons.close, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _steps() {
    const labels = ['Configure', 'Preview & Review', 'Approve'];
    final phone = MediaQuery.sizeOf(context).width < 720;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0)
            Container(
              width: phone ? 16 : 40,
              height: 2,
              margin: const EdgeInsets.only(top: 11),
              color: i <= _step ? AppColors.brand : const Color(0xFFD5DEE8),
            ),
          _StepDot(index: i, label: labels[i], current: _step),
        ],
      ],
    );
  }

  Widget _configure(bool wide) {
    final left = _leftColumn();
    final mid = _middleColumn();
    final right = _rightColumn();
    return SingleChildScrollView(
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: left),
                const SizedBox(width: 12),
                Expanded(child: mid),
                const SizedBox(width: 12),
                Expanded(child: right),
              ],
            )
          : Column(
              children: [
                left,
                const SizedBox(height: 12),
                mid,
                const SizedBox(height: 12),
                right,
              ],
            ),
    );
  }

  Widget _leftColumn() {
    final range = _config.startDate == _config.endDate
        ? Fmt.date(_config.startDate)
        : '${Fmt.dateShort(_config.startDate)} – ${Fmt.date(_config.endDate)}';
    return Column(
      children: [
        _card(
          icon: Icons.calendar_month_outlined,
          title: 'Tournament Schedule',
          child: Row(
            children: [
              Expanded(
                child: _miniField(
                  'Tournament Dates',
                  range,
                  Icons.calendar_today_outlined,
                  _pickRange,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _miniField(
                  'Start Time',
                  _clock(_config.startMinutes),
                  Icons.schedule,
                  () => _pickClock(start: true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _miniField(
                  'End Time',
                  _clock(_config.endMinutes),
                  Icons.schedule,
                  () => _pickClock(start: false),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _courtCard(),
        const SizedBox(height: 12),
        _durationCard(),
      ],
    );
  }

  Widget _courtCard() {
    final selected = _config.courts.length;
    final total = _courts.length;
    final all = selected == total && total > 0;
    return _card(
      icon: Icons.grid_view_rounded,
      title: 'Court Availability',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Select the courts to include in auto scheduling.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ),
              Checkbox(
                value: all,
                activeColor: AppColors.brand,
                visualDensity: VisualDensity.compact,
                onChanged: (v) {
                  _setConfig(_config.copyWith(
                    courts: v == true ? List<String>.from(_courts) : [],
                  ));
                },
              ),
              const Text(
                'Select All',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
              ),
              const SizedBox(width: 8),
              Text(
                '$selected / $total ${t.isCricket ? 'Pitches' : 'Courts'}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppColors.brand,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth < 460 ? 2 : 4;
              return GridView.count(
            crossAxisCount: cols,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2.6,
            children: [
              for (final court in _courts)
                _courtTile(court, _config.courts.contains(court)),
            ],
          );
            },
          ),
        ],
      ),
    );
  }

  Widget _courtTile(String court, bool on) {
    return InkWell(
      onTap: () {
        final next = List<String>.from(_config.courts);
        if (on) {
          next.remove(court);
        } else {
          next.add(court);
        }
        next.sort((a, b) => _courts.indexOf(a).compareTo(_courts.indexOf(b)));
        _setConfig(_config.copyWith(courts: next));
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: on ? const Color(0xFFE7F1FB) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: on ? AppColors.brand : AppColors.divider,
          ),
        ),
        child: Row(
          children: [
            Icon(
              on ? Icons.check_box : Icons.check_box_outline_blank,
              size: 18,
              color: on ? AppColors.brand : AppColors.textSecondary,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                court,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                  color: AppColors.navy,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _durationCard() {
    return _card(
      icon: Icons.timer_outlined,
      title: 'Match Duration (Estimated)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Used for scheduling. Actual duration can vary on match day.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
          ),
          const SizedBox(height: 8),
          const Row(
            children: [
              Expanded(
                child: Text(
                  'Category',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              SizedBox(
                width: 92,
                child: Text(
                  'Duration (min)',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          for (final c in _orderedCategories())
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _dot(c),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _categoryTitle(c),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 108,
                    child: DropdownButtonFormField<int>(
                      value: _config.durationFor(c.name),
                      isDense: true,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final m in const [30, 35, 40, 45, 50, 55, 60])
                          DropdownMenuItem(value: m, child: Text('$m')),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        final next = Map<String, int>.from(
                          _config.durationByCategory,
                        );
                        next[c.name] = v;
                        _setConfig(_config.copyWith(durationByCategory: next));
                      },
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _middleColumn() {
    return Column(
      children: [
        _card(
          icon: Icons.people_outline,
          title: 'Player Scheduling Rules',
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF3EEFF),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Minimum Player Rest (Across All Categories)',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Ensures a player gets at least this break between two matches.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 118,
                child: DropdownButtonFormField<int>(
                  value: _config.restMinutes,
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final m in const [10, 15, 20, 25, 30, 45, 60])
                      DropdownMenuItem(value: m, child: Text('$m min')),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      _setConfig(_config.copyWith(restMinutes: v));
                    }
                  },
                ),
              ),
            ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _card(
          icon: Icons.tune,
          title: 'Scheduling Preferences',
          child: Column(
            children: [
              _toggle(
                Icons.balance,
                'Balance match distribution across courts',
                _config.balanceCourts,
                (v) => _setConfig(_config.copyWith(balanceCourts: v)),
              ),
              _toggle(
                Icons.flag_outlined,
                'Prioritise earlier rounds (R1 → QF → SF → F)',
                _config.prioritiseEarlierRounds,
                (v) => _setConfig(_config.copyWith(prioritiseEarlierRounds: v)),
              ),
              _toggle(
                Icons.sports,
                'Automatically assign available umpires',
                _config.assignUmpires,
                (v) => _setConfig(_config.copyWith(assignUmpires: v)),
              ),
              _toggle(
                Icons.free_breakfast_outlined,
                'Add breaks between sessions',
                _config.breaksEnabled,
                (v) => _setConfig(_config.copyWith(breaksEnabled: v)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _breaksCard(),
        const SizedBox(height: 12),
        _priorityCard(),
      ],
    );
  }

  Widget _breaksCard() {
    return _card(
      icon: Icons.free_breakfast_outlined,
      title: 'Session Breaks (Optional)',
      trailing: TextButton.icon(
        onPressed: _addBreak,
        icon: const Icon(Icons.add, size: 16),
        label: const Text('Add Break'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Add fixed break times (e.g. Lunch, Ceremony).',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
          ),
          if (_config.breaks.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'No breaks yet.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
              ),
            ),
          for (final b in _config.breaks)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  const Icon(Icons.coffee_outlined, size: 16, color: AppColors.brand),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${b.name}  ·  ${_clock(b.startMinutes)} – ${_clock(b.endMinutes)} (${b.durationMinutes} min)',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit break',
                    onPressed: () => _editBreak(b),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                  ),
                  IconButton(
                    tooltip: 'Delete break',
                    onPressed: () {
                      _setConfig(_config.copyWith(
                        breaks: [
                          for (final item in _config.breaks)
                            if (item.id != b.id) item,
                        ],
                      ));
                    },
                    icon: const Icon(Icons.delete_outline, size: 18),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _priorityCard() {
    final cats = _orderedCategories();
    return _card(
      icon: Icons.low_priority,
      title: 'Category Priority (Drag to Reorder)',
      child: SizedBox(
        height: cats.isEmpty ? 40 : cats.length * 48.0,
        child: ReorderableListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          buildDefaultDragHandles: false,
          onReorder: (oldIndex, newIndex) {
            if (newIndex > oldIndex) newIndex--;
            final order = List<String>.from(_config.categoryOrder);
            final item = order.removeAt(oldIndex);
            order.insert(newIndex, item);
            _setConfig(_config.copyWith(categoryOrder: order));
          },
          children: [
            for (var i = 0; i < cats.length; i++)
              Container(
                key: ValueKey(cats[i].name),
                height: 44,
                margin: const EdgeInsets.only(bottom: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: _rowTint(cats[i]),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 11,
                      backgroundColor: AppColors.brand,
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _dot(cats[i]),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _categoryTitle(cats[i]),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    ReorderableDragStartListener(
                      index: i,
                      child: const Icon(
                        Icons.drag_indicator,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _rightColumn() {
    final countable = [
      for (final m in _matches)
        if (m.teamA != 'BYE' && m.teamB != 'BYE') m,
    ];
    var minutes = 0;
    for (final m in countable) {
      if (m.status != LiveMatchStatus.upcoming || m.scheduleFixed) continue;
      if (_deferredIds.contains(m.id)) continue;
      minutes += _config.durationFor(m.category.name);
    }
    final finish = AutoScheduleEngine.estimateFinish(
      config: _config,
      totalMinutes: minutes,
    );
    final finishLabel = _config.validate() != null
        ? '–'
        : finish == null
            ? 'Doesn’t fit'
            : '~ ${_clock(finish.hour * 60 + finish.minute)}';
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF6F3FF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE4DCF8)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.insights_outlined, size: 18, color: AppColors.brand),
                  SizedBox(width: 6),
                  Text(
                    'Schedule Summary',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _stat(Icons.event_note_outlined, 'Total Matches', '${countable.length}'),
              _stat(Icons.category_outlined, 'Categories', '${t.categories.length}'),
              _stat(Icons.grid_view_rounded, 'Courts Selected', '${_config.courts.length}'),
              _stat(Icons.timer_outlined, 'Minimum Rest', '${_config.restMinutes} min'),
              _stat(Icons.schedule, 'Estimated Finish', finishLabel, accent: true),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _card(
          icon: Icons.checklist_rtl,
          title: 'What Happens Next?',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _check('Distribute matches across selected courts.'),
              _check('Prevent player clashes (all categories).'),
              _check('Ensure minimum ${_config.restMinutes}-minute rest.'),
              _check('Optimise court utilisation.'),
              const _check('Generate a draft timetable for review.'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _preview() {
    final plan = _plan;
    if (plan == null) return const SizedBox.shrink();
    final audit = AutoScheduleEngine.audit(
      plan: plan,
      config: _config,
      matches: _matches,
      identityOf: (name) =>
          AppState.instance.timetablePlayerIdentity(t.id, name),
    );
    final byCourt = <String, List<AutoPlacement>>{};
    for (final court in _config.courts) {
      byCourt[court] = [];
    }
    for (final p in plan.placements) {
      byCourt.putIfAbsent(p.court, () => []).add(p);
    }
    for (final list in byCourt.values) {
      list.sort((a, b) => a.start.compareTo(b.start));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _pill('Scheduled', '${audit.scheduled}'),
            _pill('Unscheduled', '${audit.unscheduled}'),
            _pill('Courts used', '${audit.courtsUsed}'),
            _pill('Player clashes', '${audit.playerConflicts}'),
            _pill('Rest issues', '${audit.restViolations}'),
            _pill(
              'Finish',
              audit.finish == null
                  ? '–'
                  : _clock(audit.finish!.hour * 60 + audit.finish!.minute),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final entry in byCourt.entries)
                      _courtColumn(entry.key, entry.value),
                  ],
                ),
              ),
              if (plan.unscheduled.isNotEmpty || plan.deferred.isNotEmpty)
                SizedBox(
                  width: 280,
                  child: ListView(
                    children: [
                      if (plan.unscheduled.isNotEmpty)
                        const Text(
                          'Could not schedule',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      for (final item in plan.unscheduled)
                        _missedTile(item, warn: true),
                      if (plan.deferred.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'Left for later',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        for (final item in plan.deferred)
                          _missedTile(item, warn: false),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _courtColumn(String court, List<AutoPlacement> items) {
    return DragTarget<String>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (details) => _dropOnCourt(details.data, court),
      builder: (context, candidate, _) {
        return Container(
          width: 250,
          margin: const EdgeInsets.only(right: 10),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: candidate.isEmpty ? Colors.white : const Color(0xFFE7F1FB),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                court,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  children: [
                    for (final p in items) _placementTile(p),
                    if (items.isEmpty)
                      const Text(
                        'Drop a match here',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _placementTile(AutoPlacement p) {
    final match = _match(p.matchId);
    final colors = match == null
        ? (AppColors.brand, Colors.white)
        : _tone(match.category);
    return Draggable<String>(
      data: p.matchId,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(width: 220, child: _placementBody(p, match, colors)),
      ),
      childWhenDragging: Opacity(
        opacity: 0.35,
        child: _placementBody(p, match, colors),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _placementBody(p, match, colors),
      ),
    );
  }

  Widget _placementBody(
    AutoPlacement p,
    LiveMatch? match,
    (Color, Color) colors,
  ) {
    return Material(
      color: colors.$1,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: () => _editPlacement(p),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_clock(p.start.hour * 60 + p.start.minute)} – ${_clock(p.end.hour * 60 + p.end.minute)}',
                style: TextStyle(
                  color: colors.$2,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
              Text(
                match == null
                    ? p.matchId
                    : '${match.category.shortLabel} · ${CourtScheduleEngine.roundCode(match.round)}',
                style: TextStyle(color: colors.$2, fontSize: 12),
              ),
              Text(
                match == null ? '' : '${match.teamA} vs ${match.teamB}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.$2,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
              Text(
                p.umpireName == null || p.umpireName!.trim().isEmpty
                    ? 'Umpire unassigned'
                    : p.umpireName!,
                style: TextStyle(
                  color: colors.$2.withValues(alpha: 0.9),
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _missedTile(UnscheduledMatch item, {required bool warn}) {
    final match = _match(item.matchId);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: warn ? const Color(0xFFFFF6E8) : AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            match == null
                ? item.matchId
                : '${match.category.shortLabel} ${match.round}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
          ),
          if (match != null)
            Text(
              '${match.teamA} vs ${match.teamB}',
              style: const TextStyle(fontSize: 12),
            ),
          Text(item.reason, style: const TextStyle(fontSize: 12)),
          Text(
            item.suggestion,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _approve() {
    final plan = _plan;
    if (plan == null) return const SizedBox.shrink();
    final audit = AutoScheduleEngine.audit(
      plan: plan,
      config: _config,
      matches: _matches,
      identityOf: (name) =>
          AppState.instance.timetablePlayerIdentity(t.id, name),
    );
    final byCategory = <String, int>{};
    for (final p in plan.placements) {
      final match = _match(p.matchId);
      final key = match?.category.shortLabel ?? 'Match';
      byCategory[key] = (byCategory[key] ?? 0) + 1;
    }
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Approve the timetable',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${Fmt.date(_config.startDate)} – ${Fmt.date(_config.endDate)} · '
            '${_clock(_config.startMinutes)} – ${_clock(_config.endMinutes)}',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _pill('Matches', '${audit.scheduled}'),
              _pill('Courts', '${audit.courtsUsed}'),
              _pill(
                'Finish',
                audit.finish == null
                    ? '–'
                    : _clock(audit.finish!.hour * 60 + audit.finish!.minute),
              ),
              for (final entry in byCategory.entries)
                _pill(entry.key, '${entry.value}'),
            ],
          ),
          const SizedBox(height: 14),
          if (audit.canApprove)
            const Text(
              'Rest, courts, breaks, and hours all check out. '
              'Approving makes this the official timetable.',
              style: TextStyle(fontWeight: FontWeight.w700, height: 1.4),
            )
          else
            for (final line in audit.blocking)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  line,
                  style: const TextStyle(
                    color: Color(0xFF8A5A12),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _footer() {
    final audit = _plan == null
        ? null
        : AutoScheduleEngine.audit(
            plan: _plan!,
            config: _config,
            matches: _matches,
            identityOf: (name) =>
                AppState.instance.timetablePlayerIdentity(t.id, name),
          );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          TextButton(
            onPressed: _busy ? null : _close,
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
          if (_step == 0) ...[
            OutlinedButton(
              onPressed: _busy ? null : _saveDraft,
              child: const Text('Save as Draft'),
            ),
            _generateButton(),
          ] else if (_step == 1) ...[
            TextButton(
              onPressed: _busy ? null : () => setState(() => _step = 0),
              child: const Text('Back to Configure'),
            ),
            OutlinedButton(
              onPressed: _busy ? null : _generate,
              child: const Text('Regenerate'),
            ),
            OutlinedButton(
              onPressed: _busy ? null : () => _apply(lock: false),
              child: const Text('Save Changes'),
            ),
            FilledButton(
              onPressed: _busy || audit == null || !audit.canApprove
                  ? null
                  : () => setState(() => _step = 2),
              child: const Text('Proceed to Approve'),
            ),
          ] else ...[
            TextButton(
              onPressed: _busy ? null : () => setState(() => _step = 1),
              child: const Text('Back'),
            ),
            FilledButton(
              key: const Key('auto-schedule-approve'),
              onPressed: _busy || audit == null || !audit.canApprove
                  ? null
                  : () => _apply(lock: true),
              child: const Text('Approve timetable'),
            ),
          ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _generateButton() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF7C3AED), Color(0xFF6D28D9)],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: TextButton.icon(
        key: const Key('auto-schedule-generate'),
        onPressed: _busy ? null : _generate,
        icon: _busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.bolt_rounded, color: Colors.white, size: 18),
        label: const Text(
          'Generate Timetable  →',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  Future<void> _dropOnCourt(String matchId, String court) async {
    final plan = _plan;
    final current = plan?.placementFor(matchId);
    if (plan == null || current == null || current.court == court) return;
    var moved = AutoScheduleEngine.moveMatch(
      plan: plan,
      config: _config,
      matches: _matches,
      umpires: t.umpires,
      matchId: matchId,
      court: court,
      start: current.start,
      identityOf: (name) =>
          AppState.instance.timetablePlayerIdentity(t.id, name),
    );
    if (moved.plan == null) {
      var day = _config.startDate;
      final last = _config.endDate;
      while (!day.isAfter(last) && moved.plan == null) {
        var minute = _config.startMinutes;
        while (minute + current.slotMinutes <= _config.endMinutes &&
            moved.plan == null) {
          final start = DateTime(
            day.year,
            day.month,
            day.day,
            minute ~/ 60,
            minute % 60,
          );
          moved = AutoScheduleEngine.moveMatch(
            plan: plan,
            config: _config,
            matches: _matches,
            umpires: t.umpires,
            matchId: matchId,
            court: court,
            start: start,
            identityOf: (name) =>
                AppState.instance.timetablePlayerIdentity(t.id, name),
          );
          minute += 5;
        }
        day = day.add(const Duration(days: 1));
      }
    }
    if (!mounted) return;
    if (moved.plan == null) {
      setState(() => _error = moved.error ?? 'That court cannot take this match.');
      return;
    }
    setState(() {
      _plan = moved.plan;
      _error = null;
      _dirty = true;
    });
  }

  Future<void> _editPlacement(AutoPlacement placement) async {
    final match = _match(placement.matchId);
    if (match == null) return;
    var court = placement.court;
    var time = TimeOfDay(hour: placement.start.hour, minute: placement.start.minute);
    String? umpireId = placement.umpireId;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              title: Text('${match.category.shortLabel} · ${match.round}'),
              content: SizedBox(
                width: 360,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${match.teamA} vs ${match.teamB}'),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: court,
                      decoration: const InputDecoration(
                        labelText: 'Court',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final c in _config.courts)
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
                      label: Text(time.format(ctx)),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String?>(
                      value: umpireId,
                      decoration: const InputDecoration(
                        labelText: 'Umpire',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('Unassigned'),
                        ),
                        for (final u in t.umpires)
                          DropdownMenuItem(value: u.id, child: Text(u.name)),
                      ],
                      onChanged: (v) => setLocal(() => umpireId = v),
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
    if (saved != true || _plan == null) return;
    final start = DateTime(
      placement.start.year,
      placement.start.month,
      placement.start.day,
      time.hour,
      time.minute,
    );
    final moved = AutoScheduleEngine.moveMatch(
      plan: _plan!,
      config: _config,
      matches: _matches,
      umpires: t.umpires,
      matchId: placement.matchId,
      court: court,
      start: start,
      umpireId: umpireId,
      clearUmpire: umpireId == null,
      identityOf: (name) =>
          AppState.instance.timetablePlayerIdentity(t.id, name),
    );
    if (!mounted) return;
    if (moved.plan == null) {
      setState(() => _error = moved.error);
      return;
    }
    setState(() {
      _plan = moved.plan;
      _error = null;
      _dirty = true;
    });
  }

  Future<void> _addBreak() => _breakDialog(null);

  Future<void> _editBreak(AutoBreak existing) => _breakDialog(existing);

  Future<void> _breakDialog(AutoBreak? existing) async {
    var name = existing?.name ?? 'Lunch Break';
    var start = existing?.startMinutes ?? 13 * 60;
    var end = existing?.endMinutes ?? 13 * 60 + 30;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            Future<void> pick(bool isStart) async {
              final current = isStart ? start : end;
              final picked = await showTimePicker(
                context: ctx,
                initialTime: TimeOfDay(
                  hour: current ~/ 60,
                  minute: current % 60,
                ),
              );
              if (picked == null) return;
              setLocal(() {
                final value = picked.hour * 60 + picked.minute;
                if (isStart) {
                  start = value;
                } else {
                  end = value;
                }
              });
            }

            final duration = end - start;
            return AlertDialog(
              title: Text(existing == null ? 'Add break' : 'Edit break'),
              content: SizedBox(
                width: 340,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      initialValue: name,
                      decoration: const InputDecoration(
                        labelText: 'Break name',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => name = v,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => pick(true),
                      child: Text('Start · ${_clock(start)}'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => pick(false),
                      child: Text('End · ${_clock(end)}'),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      duration > 0 ? '$duration min' : 'End must be after start',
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
                  onPressed: duration > 0 && name.trim().isNotEmpty
                      ? () => Navigator.pop(ctx, true)
                      : null,
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
    if (saved != true) return;
    final next = AutoBreak(
      id: existing?.id ?? 'break-${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
      startMinutes: start,
      endMinutes: end,
    );
    final list = [
      for (final b in _config.breaks)
        if (b.id != next.id) b,
      next,
    ];
    _setConfig(_config.copyWith(breaks: list, breaksEnabled: true));
  }

  List<LeaderboardCategory> _orderedCategories() {
    final byName = {for (final c in t.categories) c.name: c};
    final ordered = <LeaderboardCategory>[];
    for (final name in _config.categoryOrder) {
      final c = byName.remove(name);
      if (c != null) ordered.add(c);
    }
    ordered.addAll(byName.values);
    return ordered;
  }

  LiveMatch? _match(String id) {
    for (final m in _matches) {
      if (m.id == id) return m;
    }
    return null;
  }
}

class _StepDot extends StatelessWidget {
  final int index;
  final String label;
  final int current;

  const _StepDot({
    required this.index,
    required this.label,
    required this.current,
  });

  @override
  Widget build(BuildContext context) {
    final done = index < current;
    final active = index == current;
    final phone = MediaQuery.sizeOf(context).width < 720;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done || active ? AppColors.brand : Colors.white,
              border: Border.all(
                color: done || active ? AppColors.brand : const Color(0xFFC5D0DC),
                width: active ? 0 : 1.4,
              ),
            ),
            child: done
                ? const Icon(Icons.check, size: 14, color: Colors.white)
                : Text(
                    '${index + 1}',
                    style: TextStyle(
                      color: active ? Colors.white : AppColors.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
          if (!phone) ...[
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                color: active ? AppColors.navy : AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _card extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget child;
  final Widget? trailing;

  const _card({
    required this.icon,
    required this.title,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.brand),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _check extends StatelessWidget {
  final String text;
  const _check(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle, size: 16, color: Color(0xFF146C43)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 12.5, height: 1.3)),
          ),
        ],
      ),
    );
  }
}

Widget _miniField(
  String label,
  String value,
  IconData icon,
  VoidCallback onTap,
) {
  return InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Icon(icon, size: 14, color: AppColors.brand),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Widget _toggle(
  IconData icon,
  String title,
  bool value,
  ValueChanged<bool> onChanged,
) {
  return SwitchListTile(
    contentPadding: EdgeInsets.zero,
    dense: true,
    secondary: Icon(icon, size: 18, color: value ? AppColors.brand : AppColors.textSecondary),
    title: Text(
      title,
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
    ),
    value: value,
    activeColor: AppColors.brand,
    onChanged: onChanged,
  );
}

Widget _stat(IconData icon, String label, String value, {bool accent = false}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: accent ? const Color(0xFF6D28D9) : AppColors.navy,
          ),
        ),
      ],
    ),
  );
}

Widget _pill(String label, String value) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.divider),
    ),
    child: Text(
      '$label · $value',
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
    ),
  );
}

String _clock(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  final ap = h >= 12 ? 'PM' : 'AM';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${m.toString().padLeft(2, '0')} $ap';
}

String _categoryTitle(LeaderboardCategory category) {
  final name = category.band.family == CategoryFamily.open
      ? category.kind.label
      : category.label;
  return '$name (${category.shortLabel})';
}

Color _rowTint(LeaderboardCategory category) {
  return switch (category.kind) {
    CategoryEventKind.mensDoubles ||
    CategoryEventKind.boysDoubles =>
      const Color(0xFFD6E8F7),
    CategoryEventKind.mixedDoubles => const Color(0xFFEDE4F7),
    CategoryEventKind.womensDoubles ||
    CategoryEventKind.girlsDoubles =>
      const Color(0xFFF3E8FF),
    _ => const Color(0xFFEAF3FB),
  };
}

Color _dot(LeaderboardCategory category) {
  return switch (category.kind) {
    CategoryEventKind.mensDoubles ||
    CategoryEventKind.boysDoubles =>
      AppColors.brand,
    CategoryEventKind.mixedDoubles => AppColors.inkSoft,
    CategoryEventKind.womensDoubles ||
    CategoryEventKind.girlsDoubles =>
      const Color(0xFFB9A6E8),
    _ => const Color(0xFF7EB6E8),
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
    _ => (const Color(0xFFD6E8F7), AppColors.brand),
  };
}
