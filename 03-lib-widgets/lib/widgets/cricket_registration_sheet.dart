import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Public team registration for cricket tournaments.
Future<bool> showCricketRegistration(
  BuildContext context,
  Tournament tournament,
) async {
  if (!tournament.isCricket) return false;
  if (!tournament.acceptsRegistration) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Registration is closed.')),
    );
    return false;
  }
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _CricketRegistrationSheet(tournament: tournament),
  );
  return result == true;
}

class _CricketRegistrationSheet extends StatefulWidget {
  final Tournament tournament;

  const _CricketRegistrationSheet({required this.tournament});

  @override
  State<_CricketRegistrationSheet> createState() =>
      _CricketRegistrationSheetState();
}

class _CricketRegistrationSheetState extends State<_CricketRegistrationSheet> {
  late CricketCategory _category;
  final _teamName = TextEditingController();
  final _playerName = TextEditingController();
  final _players = <CricketPlayer>[];
  String? _captainId;
  String? _vcId;

  @override
  void initState() {
    super.initState();
    final cats = widget.tournament.cricket?.categories ?? CricketCategory.defaults;
    _category = cats.first;
  }

  @override
  void dispose() {
    _teamName.dispose();
    _playerName.dispose();
    super.dispose();
  }

  void _addPlayer() {
    final name = _playerName.text.trim();
    if (name.isEmpty) return;
    final max = widget.tournament.cricket?.maxSquadSize ?? 15;
    if (_players.length >= max) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Max squad is $max')),
      );
      return;
    }
    final id = 'P${DateTime.now().microsecondsSinceEpoch}';
    setState(() {
      _players.add(CricketPlayer(id: id, name: name));
      _captainId ??= id;
      _playerName.clear();
    });
  }

  void _submit() {
    final user = AppState.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to register a team')),
      );
      return;
    }
    final team = CricketTeam(
      id: 'CT${DateTime.now().microsecondsSinceEpoch}',
      tournamentId: widget.tournament.id,
      category: _category,
      name: _teamName.text.trim(),
      captainPlayerId: _captainId,
      viceCaptainPlayerId: _vcId,
      players: List.of(_players),
      registeredByUserId: user.id,
    );
    final err = AppState.instance.upsertCricketTeam(team);
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final cfg = widget.tournament.cricket ?? CricketTournamentConfig();
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Register your team',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              '${widget.tournament.name} · ${cfg.matchFormat.label}'
              '${cfg.resolvedOvers > 0 ? ' · ${cfg.resolvedOvers} overs' : ''}',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<CricketCategory>(
              value: _category,
              decoration: const InputDecoration(
                labelText: 'Category',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final c in cfg.categories)
                  DropdownMenuItem(value: c, child: Text(c.label)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _category = v);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _teamName,
              decoration: const InputDecoration(
                labelText: 'Team name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Squad', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _playerName,
                    decoration: const InputDecoration(
                      hintText: 'Player name',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _addPlayer(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _addPlayer, child: const Text('Add')),
              ],
            ),
            for (final p in _players)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.name),
                trailing: Wrap(
                  children: [
                    TextButton(
                      onPressed: () => setState(() => _captainId = p.id),
                      child: Text(_captainId == p.id ? 'C ✓' : 'Set C'),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _vcId = p.id),
                      child: Text(_vcId == p.id ? 'VC ✓' : 'Set VC'),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _submit,
              child: const Text('Submit team'),
            ),
          ],
        ),
      ),
    );
  }
}
