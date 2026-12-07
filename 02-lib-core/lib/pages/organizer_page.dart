import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';
import '../widgets/delete_tournament_dialog.dart';
import '../widgets/organizer_dashboard.dart';
import '../widgets/organizer_home_board.dart';
import '../widgets/organizer_tour.dart';
import '../widgets/tournament_widgets.dart';

export 'create_tournament_wizard.dart' show CreateTournamentPage;

/// Organiser home: create from a real format, then manage what you host.
class OrganizerPage extends StatefulWidget {
  const OrganizerPage({super.key});

  @override
  State<OrganizerPage> createState() => _OrganizerPageState();
}

enum _Desk { home, tournaments, registrations }

class _OrganizerPageState extends State<OrganizerPage> {
  _Desk _desk = _Desk.home;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      fillViewport: true,
      showFooter: false,
      body: ListenableBuilder(
        listenable: AppState.instance,
        builder: (context, _) {
          final state = AppState.instance;
          final user = state.currentUser;
          final mine = user == null
              ? <Tournament>[]
              : _sorted(state.organizedBy(user.id));
          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 900;
              final content = wide
                  ? constraints.maxWidth - 232 - 44
                  : constraints.maxWidth - 32;
              final body = _body(state, mine, wide, content);
              if (!wide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const OrganizerTourLauncher(),
                    _phoneNav(),
                    Expanded(child: body),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _sidebar(),
                  Expanded(child: body),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _body(
    AppState state,
    List<Tournament> mine,
    bool wide,
    double content,
  ) {
    return ColoredBox(
      color: DeskColors.page,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
            wide ? 22 : 16, wide ? 18 : 14, wide ? 22 : 16, 28),
        children: [
          if (wide) const OrganizerTourLauncher(),
          switch (_desk) {
            _Desk.home => _home(state, mine),
            _Desk.tournaments => _tournamentList(mine, content < 600),
            _Desk.registrations => _registrations(state, mine),
          },
        ],
      ),
    );
  }

  Widget _sidebar() {
    return Container(
      width: 232,
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(
          right: BorderSide(color: DeskColors.line),
          left: BorderSide(color: DeskColors.forest, width: 6),
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 18, 12, 18),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(10, 0, 10, 6),
            child: Text(
              'sports1',
              style: TextStyle(
                color: DeskColors.forest,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(10, 0, 10, 16),
            child: Text(
              'ORGANISER',
              style: TextStyle(
                color: DeskColors.muted,
                fontWeight: FontWeight.w700,
                fontSize: 11,
                letterSpacing: 0.8,
              ),
            ),
          ),
          _nav(Icons.home_outlined, 'Dashboard', _Desk.home),
          _nav(Icons.emoji_events_outlined, 'Tournaments', _Desk.tournaments),
          _nav(Icons.people_outline, 'Registrations', _Desk.registrations),
          const SizedBox(height: 8),
          TourAnchor(
            id: 'spectator',
            child: _link(
              Icons.tv_outlined,
              'Spectator screen',
              () => context.go('/organizer/spectator'),
            ),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () => showOrganizerTour(context, markSeen: false),
            icon: const Icon(Icons.play_circle_outline, size: 18),
            label: const Text('Take the tour'),
          ),
        ],
      ),
    );
  }

  Widget _phoneNav() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
      child: Row(
        children: [
          _tab(Icons.home_outlined, 'Dashboard',
              selected: _desk == _Desk.home,
              onTap: () => setState(() => _desk = _Desk.home)),
          _tab(Icons.emoji_events_outlined, 'Tournaments',
              selected: _desk == _Desk.tournaments,
              onTap: () => setState(() => _desk = _Desk.tournaments)),
          _tab(Icons.people_outline, 'Entries',
              selected: _desk == _Desk.registrations,
              onTap: () => setState(() => _desk = _Desk.registrations)),
          _tab(Icons.tv_outlined, 'Spectator',
              anchor: 'spectator',
              onTap: () => context.go('/organizer/spectator')),
        ],
      ),
    );
  }

  Widget _tab(
    IconData icon,
    String label, {
    bool selected = false,
    String? anchor,
    required VoidCallback onTap,
  }) {
    Widget tab = Material(
      color: selected ? DeskColors.pale : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 20,
                  color: selected ? DeskColors.forest : DeskColors.muted),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: selected ? DeskColors.forest : DeskColors.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (anchor != null) tab = TourAnchor(id: anchor, child: tab);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: tab,
      ),
    );
  }

  Widget _nav(IconData icon, String label, _Desk desk) {
    final selected = _desk == desk;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4, right: 6),
      child: Material(
        color: selected ? DeskColors.pale : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _desk = desk),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon,
                    size: 18,
                    color: selected ? DeskColors.forest : DeskColors.muted),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? DeskColors.forest : DeskColors.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _link(IconData icon, String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4, right: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: AppColors.textSecondary),
              const SizedBox(width: 10),
              Text(
                label,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _home(AppState state, List<Tournament> mine) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OrganizerHomeBoard(
          state: state,
          mine: mine,
          onSeeAll: () => setState(() => _desk = _Desk.tournaments),
          onOpenEntries: () => setState(() => _desk = _Desk.registrations),
        ),
        const SizedBox(height: 8),
        TourAnchor(
          id: 'demo',
          child: TextButton.icon(
            onPressed: () => _createDemo(context),
            icon: const Icon(Icons.science_outlined, size: 18),
            label: const Text('Create a demo tournament'),
          ),
        ),
      ],
    );
  }

  Widget _yours(
    List<Tournament> mine, {
    required bool preview,
    bool phone = false,
  }) {
    final shown = preview ? mine.take(4).toList() : mine;
    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Your tournaments',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              if (preview && mine.length > 4)
                TextButton(
                  onPressed: () => setState(() => _desk = _Desk.tournaments),
                  child: const Text('View all'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (shown.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Create a tournament and it will show up here.',
                style: TextStyle(color: AppColors.textSecondary, height: 1.4),
              ),
            )
          else
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              _TournamentRow(
                shown[i],
                anchorManage: i == 0 && preview,
                stacked: phone,
              ),
            ],
        ],
      ),
    );
  }

  Widget _tournamentList(List<Tournament> mine, bool phone) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Your tournaments',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: () => context.go('/organizer/select-sport'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.court,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.add),
              label: const Text('Create'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (mine.isEmpty)
          const EmptyStateBox(
            'Create a tournament or a demo tournament to start managing entries, the draw and live scores.',
          )
        else
          _yours(mine, preview: false, phone: phone),
      ],
    );
  }

  Widget _registrations(AppState state, List<Tournament> mine) {
    if (mine.isEmpty) {
      return const EmptyStateBox(
        'Registrations and payments show up here after you host a tournament.',
      );
    }
    return TourAnchor(
      id: 'dashboard',
      child: OrganizerDashboard(
        tournaments: mine,
        registrations: [
          for (final t in mine) ...state.registrationsFor(t.id),
        ],
      ),
    );
  }

  Widget _panel({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: child,
    );
  }

  List<Tournament> _sorted(List<Tournament> mine) {
    int rank(TournamentStatus status) => switch (status) {
          TournamentStatus.live => 0,
          TournamentStatus.upcoming => 1,
          TournamentStatus.draft => 2,
          TournamentStatus.completed => 3,
        };
    final copy = [...mine];
    copy.sort((a, b) {
      final byStatus = rank(a.status).compareTo(rank(b.status));
      if (byStatus != 0) return byStatus;
      return a.start.compareTo(b.start);
    });
    return copy;
  }

  Future<void> _createDemo(BuildContext context) async {
    var format = TournamentFormat.knockout;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              title: const Text('Create demo tournament'),
              content: SizedBox(
                width: 360,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pick a format. Each demo uses Men\'s Singles with '
                      'sample players and 2 umpires — then open Manage to '
                      'generate fixtures.',
                      style: TextStyle(height: 1.4),
                    ),
                    const SizedBox(height: 14),
                    for (final f in TournamentFormatX.hostable)
                      RadioListTile<TournamentFormat>(
                        value: f,
                        groupValue: format,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          f.label,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          f == TournamentFormat.league ||
                                  f == TournamentFormat.roundRobin
                              ? '${f.shortPitch} · 8 players'
                              : '${f.shortPitch} · 16 players'
                                  '${f == TournamentFormat.multistage ? ' · pools of 4' : ''}',
                        ),
                        onChanged: (v) {
                          if (v == null) return;
                          setLocal(() => format = v);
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
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Create demo'),
                ),
              ],
            );
          },
        );
      },
    );
    if (confirmed != true || !context.mounted) return;

    final id = AppState.instance.createDemoTournament(format: format);
    if (!context.mounted) return;
    if (id == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to create a demo tournament')),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Demo ready — ${format.label}, Men\'s Singles. '
          'Generate fixtures from Manage to start testing.',
        ),
      ),
    );
    context.go('/organizer/manage/$id');
  }
}

class _TournamentRow extends StatelessWidget {
  final Tournament tournament;
  final bool anchorManage;

  /// Phone layout: status badge moves under the name so the title keeps room.
  final bool stacked;

  const _TournamentRow(
    this.tournament, {
    this.anchorManage = false,
    this.stacked = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final manage = Padding(
      padding: const EdgeInsets.only(left: 8),
      child: FilledButton.icon(
        onPressed: () => context.go('/organizer/manage/${t.id}'),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.court,
          foregroundColor: Colors.white,
          padding: EdgeInsets.symmetric(horizontal: stacked ? 12 : 16),
          minimumSize: const Size(0, 38),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
          elevation: 1,
        ),
        iconAlignment: IconAlignment.end,
        icon: const Icon(Icons.arrow_forward_rounded, size: 16),
        label: const Text('Manage'),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.court.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(t.format.icon, color: AppColors.court, size: 18),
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
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  '${t.format.label} · ${Fmt.range(t.start, t.end)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                if (stacked) ...[
                  const SizedBox(height: 6),
                  StatusBadge(t.status),
                ],
              ],
            ),
          ),
          if (!stacked) StatusBadge(t.status),
          IconButton(
            tooltip: 'Delete tournament',
            onPressed: () => confirmAndDeleteTournament(context, t),
            icon: Icon(
              Icons.delete_outline,
              color: AppColors.live,
              size: 20,
            ),
          ),
          anchorManage ? TourAnchor(id: 'manage', child: manage) : manage,
        ],
      ),
    );
  }
}
