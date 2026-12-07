import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Organizer panel: list / add / edit cricket teams with squad + captain/VC.
class CricketTeamsPanel extends StatelessWidget {
  final String tournamentId;

  const CricketTeamsPanel({super.key, required this.tournamentId});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final t = AppState.instance.tournamentById(tournamentId);
        if (t == null || !t.isCricket) {
          return const Text('Not a cricket tournament');
        }
        final cfg = t.cricket ?? CricketTournamentConfig();
        final teams = AppState.instance.cricketTeamsFor(tournamentId);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Teams',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => _openEditor(context, t, cfg),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add team'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Register squads with a captain and vice-captain. '
              'Max ${cfg.maxSquadSize} players · ${cfg.playersPerSide} playing.',
              style: TextStyle(color: AppColors.textSecondary, height: 1.35),
            ),
            const SizedBox(height: 16),
            if (teams.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text('No teams yet. Add the first squad to get started.'),
              )
            else
              for (final team in teams)
                _TeamTile(
                  team: team,
                  onEdit: () => _openEditor(context, t, cfg, existing: team),
                  onDelete: () {
                    AppState.instance.removeCricketTeam(team.id);
                  },
                ),
            const SizedBox(height: 8),
            Text(
              'When squads are in, open Fixtures to build the schedule.',
              style: TextStyle(color: AppColors.textSecondary, height: 1.35),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openEditor(
    BuildContext context,
    Tournament tournament,
    CricketTournamentConfig cfg, {
    CricketTeam? existing,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _TeamEditorSheet(
        tournament: tournament,
        cfg: cfg,
        existing: existing,
      ),
    );
  }
}

class _TeamTile extends StatelessWidget {
  final CricketTeam team;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _TeamTile({
    required this.team,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AppColors.divider),
      ),
      child: ListTile(
        title: Text(team.displayName,
            style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(
          '${team.category.label} · ${team.players.length} players'
          '${team.captain != null ? ' · C: ${team.captain!.name}' : ''}'
          '${team.viceCaptain != null ? ' · VC: ${team.viceCaptain!.name}' : ''}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(onPressed: onEdit, icon: const Icon(Icons.edit_outlined)),
            IconButton(
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }
}

class _TeamEditorSheet extends StatefulWidget {
  final Tournament tournament;
  final CricketTournamentConfig cfg;
  final CricketTeam? existing;

  const _TeamEditorSheet({
    required this.tournament,
    required this.cfg,
    this.existing,
  });

  @override
  State<_TeamEditorSheet> createState() => _TeamEditorSheetState();
}

class _TeamEditorSheetState extends State<_TeamEditorSheet> {
  late final TextEditingController _name;
  late CricketCategory _category;
  late List<CricketPlayer> _players;
  String? _captainId;
  String? _vcId;
  final _playerName = TextEditingController();

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _category = e?.category ??
        widget.cfg.categories.firstOrNull ??
        CricketCategory.open;
    _players = [
      for (final p in e?.players ?? const <CricketPlayer>[])
        CricketPlayer(
          id: p.id,
          name: p.name,
          phone: p.phone,
          email: p.email,
          role: p.role,
        ),
    ];
    _captainId = e?.captainPlayerId;
    _vcId = e?.viceCaptainPlayerId;
  }

  @override
  void dispose() {
    _name.dispose();
    _playerName.dispose();
    super.dispose();
  }

  void _addPlayer() {
    final name = _playerName.text.trim();
    if (name.isEmpty) return;
    if (_players.length >= widget.cfg.maxSquadSize) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Max squad is ${widget.cfg.maxSquadSize}'),
        ),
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

  void _save() {
    final team = CricketTeam(
      id: widget.existing?.id ??
          'CT${DateTime.now().microsecondsSinceEpoch}',
      tournamentId: widget.tournament.id,
      category: _category,
      name: _name.text.trim(),
      captainPlayerId: _captainId,
      viceCaptainPlayerId: _vcId,
      players: _players,
      registeredByUserId: AppState.instance.currentUser?.id ?? '',
      registeredAt: widget.existing?.registeredAt ?? DateTime.now(),
      paymentStatus: widget.existing?.paymentStatus ?? 'free',
      amountPaid: widget.existing?.amountPaid ?? 0,
      seed: widget.existing?.seed,
      onWaitlist: widget.existing?.onWaitlist ?? false,
    );
    final err = AppState.instance.upsertCricketTeam(team);
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.existing == null ? 'Add team' : 'Edit team',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Team name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<CricketCategory>(
              value: _category,
              decoration: const InputDecoration(
                labelText: 'Category',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final c in widget.cfg.categories)
                  DropdownMenuItem(value: c, child: Text(c.label)),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() => _category = v);
              },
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
            const SizedBox(height: 10),
            for (final p in _players)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.name),
                subtitle: Text(
                  [
                    if (_captainId == p.id) 'Captain',
                    if (_vcId == p.id) 'Vice-captain',
                  ].join(' · '),
                ),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      onPressed: () => setState(() => _captainId = p.id),
                      child: Text(
                        _captainId == p.id ? 'C ✓' : 'C',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: _captainId == p.id
                              ? AppColors.brand
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _vcId = p.id),
                      child: Text(
                        _vcId == p.id ? 'VC ✓' : 'VC',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: _vcId == p.id
                              ? AppColors.brand
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() {
                        _players.removeWhere((x) => x.id == p.id);
                        if (_captainId == p.id) _captainId = null;
                        if (_vcId == p.id) _vcId = null;
                      }),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _save,
              child: const Text('Save team'),
            ),
          ],
        ),
      ),
    );
  }
}
