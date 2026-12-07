import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'keyboard_safe.dart';

/// Organizer: set the day and time each category plays.
class TournamentSchedulePanel extends StatefulWidget {
  final Tournament tournament;

  const TournamentSchedulePanel({super.key, required this.tournament});

  @override
  State<TournamentSchedulePanel> createState() =>
      _TournamentSchedulePanelState();
}

class _TournamentSchedulePanelState extends State<TournamentSchedulePanel> {
  final _notes = <LeaderboardCategory, TextEditingController>{};
  LeaderboardCategory? _category;

  Tournament get t => widget.tournament;

  List<LeaderboardCategory> get _categories => t.categories.isNotEmpty
      ? t.categories
      : const [LeaderboardCategory.mensSingles];

  LeaderboardCategory get _selected {
    final cats = _categories;
    if (_category != null && cats.contains(_category)) return _category!;
    return cats.first;
  }

  @override
  void initState() {
    super.initState();
    _category = _categories.first;
    _syncNotes();
  }

  @override
  void didUpdateWidget(covariant TournamentSchedulePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final cats = _categories;
    if (_category == null || !cats.contains(_category)) {
      _category = cats.first;
    }
    _syncNotes();
  }

  @override
  void dispose() {
    for (final c in _notes.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncNotes() {
    for (final c in _categories) {
      final existing = _notes[c];
      final text = t.scheduleFor(c)?.note ?? '';
      if (existing == null) {
        _notes[c] = TextEditingController(text: text);
      } else if (existing.text != text &&
          !existing.selection.isValid) {
        // Don't clobber while the organizer is typing.
        existing.text = text;
      }
    }
  }

  Future<void> _pickDate(LeaderboardCategory category) async {
    final current = t.scheduleFor(category)?.startsAt ?? t.start;
    final first = DateTime(t.start.year, t.start.month, t.start.day);
    final last = DateTime(t.end.year, t.end.month, t.end.day);
    var initial = DateTime(current.year, current.month, current.day);
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last.isBefore(first) ? first : last,
    );
    if (picked == null || !mounted) return;
    final hasTime = t.scheduleFor(category) != null;
    _save(
      category,
      DateTime(
        picked.year,
        picked.month,
        picked.day,
        hasTime ? current.hour : 9,
        hasTime ? current.minute : 0,
      ),
    );
  }

  Future<void> _pickTime(LeaderboardCategory category) async {
    final current = t.scheduleFor(category)?.startsAt ??
        DateTime(t.start.year, t.start.month, t.start.day, 9);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (picked == null || !mounted) return;
    _save(
      category,
      DateTime(
        current.year,
        current.month,
        current.day,
        picked.hour,
        picked.minute,
      ),
    );
  }

  void _save(LeaderboardCategory category, DateTime startsAt) {
    AppState.instance.setCategorySchedule(
      tournamentId: t.id,
      category: category,
      startsAt: startsAt,
      note: _notes[category]?.text ?? t.scheduleFor(category)?.note ?? '',
    );
  }

  void _saveNote(LeaderboardCategory category) {
    final slot = t.scheduleFor(category);
    if (slot == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pick a day and time first'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    AppState.instance.setCategorySchedule(
      tournamentId: t.id,
      category: category,
      startsAt: slot.startsAt,
      note: _notes[category]?.text ?? '',
    );
  }

  void _clear(LeaderboardCategory category) {
    _notes[category]?.clear();
    AppState.instance.setCategorySchedule(
      tournamentId: t.id,
      category: category,
      startsAt: null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cats = _categories;
    final selected = _selected;
    final note = _notes.putIfAbsent(
      selected,
      () => TextEditingController(text: t.scheduleFor(selected)?.note ?? ''),
    );

    return SoftCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.calendar_month_outlined,
                  color: AppColors.navy, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Schedule',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Scroll sideways to pick a category, then set day and time. '
            'Published on the tournament page.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          if (cats.length > 1) ...[
            const SizedBox(height: 14),
            SizedBox(
              height: 52,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: cats.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final c = cats[i];
                  final isSelected = c == selected;
                  final hasSlot = t.scheduleFor(c) != null;
                  return Material(
                    color: isSelected
                        ? AppColors.court.withValues(alpha: 0.14)
                        : AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: () => setState(() => _category = c),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? AppColors.court.withValues(alpha: 0.55)
                                : AppColors.divider,
                            width: isSelected ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              c.shortLabel,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                                color: isSelected
                                    ? AppColors.court
                                    : AppColors.navy,
                              ),
                            ),
                            if (hasSlot) ...[
                              const SizedBox(width: 6),
                              Icon(
                                Icons.check_circle,
                                size: 14,
                                color: isSelected
                                    ? AppColors.court
                                    : AppColors.textSecondary,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 14),
          _ScheduleRow(
            category: selected,
            slot: t.scheduleFor(selected),
            note: note,
            onPickDate: () => _pickDate(selected),
            onPickTime: () => _pickTime(selected),
            onSaveNote: () => _saveNote(selected),
            onClear:
                t.scheduleFor(selected) == null ? null : () => _clear(selected),
          ),
        ],
      ),
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  final LeaderboardCategory category;
  final CategoryScheduleEntry? slot;
  final TextEditingController note;
  final VoidCallback onPickDate;
  final VoidCallback onPickTime;
  final VoidCallback onSaveNote;
  final VoidCallback? onClear;

  const _ScheduleRow({
    required this.category,
    required this.slot,
    required this.note,
    required this.onPickDate,
    required this.onPickTime,
    required this.onSaveNote,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${category.shortLabel} · ${category.label}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                    fontSize: 14,
                  ),
                ),
              ),
              if (onClear != null)
                IconButton(
                  tooltip: 'Clear schedule',
                  onPressed: onClear,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 18),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: onPickDate,
                icon: const Icon(Icons.event, size: 18),
                label: Text(
                  slot == null ? 'Pick day' : Fmt.weekdayDate(slot!.startsAt),
                ),
              ),
              OutlinedButton.icon(
                onPressed: onPickTime,
                icon: const Icon(Icons.schedule, size: 18),
                label: Text(
                  slot == null ? 'Pick time' : Fmt.time12(slot!.startsAt),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: note,
            textInputAction: TextInputAction.done,
            onTap: () => scrollFocusedFieldIntoView(context),
            onSubmitted: (_) => onSaveNote(),
            decoration: InputDecoration(
              hintText: 'Note for players (reporting time, courts…)',
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: IconButton(
                tooltip: 'Save note',
                onPressed: onSaveNote,
                icon: const Icon(Icons.check, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Public overview: category play times set by the organizer.
class TournamentScheduleCard extends StatelessWidget {
  final Tournament tournament;

  const TournamentScheduleCard({super.key, required this.tournament});

  @override
  Widget build(BuildContext context) {
    final rows = tournament.publishedSchedule;
    if (rows.isEmpty) return const SizedBox.shrink();

    return SoftCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.calendar_month_outlined,
                  color: AppColors.navy, size: 20),
              SizedBox(width: 8),
              Text(
                'Schedule',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Category play times from the organizer.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 14),
          for (final s in rows) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 52,
                  child: Text(
                    s.category.shortLabel,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.court,
                      fontSize: 13,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.category.label,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        Fmt.scheduleWhen(s.startsAt),
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      if (s.note.trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          s.note.trim(),
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (s != rows.last) const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}
