import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'keyboard_safe.dart';

/// Organizer scoring defaults on the umpires desk. Deuce stays until changed.
class TournamentScoringEditor extends StatefulWidget {
  final Tournament tournament;

  const TournamentScoringEditor({super.key, required this.tournament});

  @override
  State<TournamentScoringEditor> createState() =>
      _TournamentScoringEditorState();
}

class _TournamentScoringEditorState extends State<TournamentScoringEditor> {
  late final TextEditingController _sets;
  late final TextEditingController _points;
  late final TextEditingController _deuceCap;
  late bool _deuceEnabled;
  var _dirty = false;

  Tournament get t => widget.tournament;

  @override
  void initState() {
    super.initState();
    _sets = TextEditingController(text: '${t.bestOf}');
    _points = TextEditingController(text: '${t.pointsToWin}');
    _deuceEnabled = t.deuceEnabled;
    _deuceCap = TextEditingController(text: '${t.resolvedDeuceCap}');
    _sets.addListener(_markDirty);
    _points.addListener(_markDirty);
    _deuceCap.addListener(_markDirty);
  }

  @override
  void didUpdateWidget(covariant TournamentScoringEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dirty && oldWidget.tournament.id == t.id) {
      if (_sets.text != '${t.bestOf}') _sets.text = '${t.bestOf}';
      if (_points.text != '${t.pointsToWin}') _points.text = '${t.pointsToWin}';
      if (_deuceEnabled != t.deuceEnabled) {
        _deuceEnabled = t.deuceEnabled;
      }
      if (_deuceCap.text != '${t.resolvedDeuceCap}') {
        _deuceCap.text = '${t.resolvedDeuceCap}';
      }
    }
  }

  @override
  void dispose() {
    _sets.dispose();
    _points.dispose();
    _deuceCap.dispose();
    super.dispose();
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  int get _parsedPoints =>
      (int.tryParse(_points.text) ?? t.pointsToWin).clamp(1, 99);

  void _save() {
    final bestOf = (int.tryParse(_sets.text) ?? t.bestOf).clamp(1, 7);
    final points = _parsedPoints;
    var cap = (int.tryParse(_deuceCap.text) ?? t.resolvedDeuceCap).clamp(1, 99);
    if (_deuceEnabled && cap < points) cap = points;
    AppState.instance.updateTournamentScoring(
      tournamentId: t.id,
      bestOf: bestOf,
      pointsToWin: points,
      deuceEnabled: _deuceEnabled,
      deuceCap: cap,
    );
    setState(() => _dirty = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Scoring saved. Upcoming matches use this system until you change it.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Scoring system',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Applies to every upcoming match. Deuce stays fixed until you save a new system here.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            t.scoringRulesLabel,
            style: TextStyle(
              color: AppColors.court,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _sets,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  scrollPadding: keyboardScrollPadding(context),
                  onTap: () => scrollFocusedFieldIntoView(context),
                  decoration: const InputDecoration(
                    labelText: 'Sets (best of)',
                    hintText: '3',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _points,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  scrollPadding: keyboardScrollPadding(context),
                  onTap: () => scrollFocusedFieldIntoView(context),
                  decoration: const InputDecoration(
                    labelText: 'Points per game',
                    hintText: '15 or 21',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Deuce',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              _deuceEnabled
                  ? 'Win by 2 until the deuce cap — stays until you change it'
                  : 'First to points — no win-by-2',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
              ),
            ),
            value: _deuceEnabled,
            activeColor: AppColors.court,
            onChanged: (v) => setState(() {
              _deuceEnabled = v;
              _dirty = true;
            }),
          ),
          if (_deuceEnabled)
            TextField(
              controller: _deuceCap,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              scrollPadding: keyboardScrollPadding(context),
              onTap: () => scrollFocusedFieldIntoView(context),
              decoration: InputDecoration(
                labelText: 'Deuce cap',
                hintText: '${_parsedPoints < 21 ? 21 : 30}',
                helperText: 'Example: 15 points, deuce till 21 → enter 21',
                border: const OutlineInputBorder(),
              ),
            ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _dirty ? _save : null,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: const Text('Save scoring system'),
            ),
          ),
        ],
      ),
    );
  }
}
