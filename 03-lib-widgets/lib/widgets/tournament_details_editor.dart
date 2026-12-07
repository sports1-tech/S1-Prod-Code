import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/venue_maps.dart';
import 'common.dart';
import 'venue_places_field.dart';

/// Organizer: change tournament venue and event start/end dates.
class TournamentDetailsEditor extends StatefulWidget {
  final Tournament tournament;

  const TournamentDetailsEditor({super.key, required this.tournament});

  @override
  State<TournamentDetailsEditor> createState() =>
      _TournamentDetailsEditorState();
}

class _TournamentDetailsEditorState extends State<TournamentDetailsEditor> {
  late final TextEditingController _location;
  late final TextEditingController _mapsUrl;
  late DateTime _start;
  late DateTime _end;
  var _dirty = false;

  Tournament get t => widget.tournament;

  @override
  void initState() {
    super.initState();
    _location = TextEditingController(text: t.location);
    _mapsUrl = TextEditingController(text: t.mapsUrl ?? '');
    _start = DateTime(t.start.year, t.start.month, t.start.day);
    _end = DateTime(t.end.year, t.end.month, t.end.day);
    _location.addListener(_markDirty);
    _mapsUrl.addListener(_markDirty);
  }

  @override
  void didUpdateWidget(covariant TournamentDetailsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dirty) return;
    if (_location.text != t.location) _location.text = t.location;
    final maps = t.mapsUrl ?? '';
    if (_mapsUrl.text != maps) _mapsUrl.text = maps;
    final start = DateTime(t.start.year, t.start.month, t.start.day);
    final end = DateTime(t.end.year, t.end.month, t.end.day);
    if (_start != start || _end != end) {
      setState(() {
        _start = start;
        _end = end;
      });
    }
  }

  @override
  void dispose() {
    _location.dispose();
    _mapsUrl.dispose();
    super.dispose();
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  InputDecoration _dec(String label, String? hint) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
        isDense: true,
      );

  Future<void> _pickDate({
    required DateTime initial,
    required DateTime firstDate,
    required ValueChanged<DateTime> onPicked,
  }) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(firstDate) ? firstDate : initial,
      firstDate: firstDate,
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (picked == null || !mounted) return;
    onPicked(DateTime(picked.year, picked.month, picked.day));
    setState(() => _dirty = true);
  }

  void _save() {
    final venue = _location.text.trim();
    if (venue.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Venue is required'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final pasted = _mapsUrl.text.trim();
    String? mapsUrl;
    if (pasted.isNotEmpty) {
      mapsUrl = VenueMaps.normalizePaste(pasted);
      if (mapsUrl == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Paste a valid Google Maps link'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }

    final err = AppState.instance.updateTournamentDetails(
      tournamentId: t.id,
      location: venue,
      mapsUrl: mapsUrl,
      start: _start,
      end: _end,
    );
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), behavior: SnackBarBehavior.floating),
      );
      return;
    }
    setState(() => _dirty = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Dates and venue saved'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
    );
    // Allow keeping past start dates for live/completed events.
    final startFirst = _start.isBefore(today) ? _start : today;

    return SoftCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.place_outlined, color: AppColors.navy, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Dates & venue',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              FilledButton.tonal(
                onPressed: _dirty ? _save : null,
                child: const Text('Save'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Change where and when the tournament runs. Shown on the public page.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          VenuePlacesField(
            location: _location,
            mapsUrl: _mapsUrl,
            decoration: _dec,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _mapsUrl,
            decoration: _dec(
              'Google Maps link (optional)',
              'Auto-filled from a suggestion, or paste Share → Copy link',
            ),
            keyboardType: TextInputType.url,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _DateField(
                  label: 'Event start',
                  value: _start,
                  onTap: () => _pickDate(
                    initial: _start,
                    firstDate: startFirst,
                    onPicked: (d) {
                      setState(() {
                        _start = d;
                        if (_end.isBefore(_start)) _end = _start;
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _DateField(
                  label: 'Event end',
                  value: _end,
                  onTap: () => _pickDate(
                    initial: _end.isBefore(_start) ? _start : _end,
                    firstDate: _start,
                    onPicked: (d) => setState(() => _end = d),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${Fmt.weekdayDate(_start)} → ${Fmt.weekdayDate(_end)}'
            '${_dirty ? ' · unsaved changes' : ''}',
            style: TextStyle(
              color: _dirty ? AppColors.court : AppColors.textSecondary,
              fontSize: 12.5,
              fontWeight: _dirty ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  final String label;
  final DateTime value;
  final VoidCallback onTap;

  const _DateField({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
          suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
        ),
        child: Text(
          Fmt.weekdayDate(value),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
          ),
        ),
      ),
    );
  }
}
