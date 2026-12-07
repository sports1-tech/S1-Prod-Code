import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import 'common.dart';

/// Loads a tournament from a share URL before showing not-found.
class TournamentShareGate extends StatefulWidget {
  final String tournamentId;
  final Widget Function(BuildContext context, Tournament tournament) builder;
  final String missingLabel;

  const TournamentShareGate({
    super.key,
    required this.tournamentId,
    required this.builder,
    this.missingLabel = 'Tournament not found',
  });

  @override
  State<TournamentShareGate> createState() => _TournamentShareGateState();
}

class _TournamentShareGateState extends State<TournamentShareGate> {
  bool _lookupDone = false;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant TournamentShareGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tournamentId != widget.tournamentId) {
      _lookupDone = false;
      _resolve();
    }
  }

  Future<void> _resolve() async {
    await AppState.instance.ensureTournament(widget.tournamentId);
    if (mounted) setState(() => _lookupDone = true);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final tournament =
            AppState.instance.tournamentById(widget.tournamentId);
        if (tournament != null) {
          return widget.builder(context, tournament);
        }
        if (!_lookupDone || !AppState.instance.liveFeedReady) {
          return Padding(
            padding: EdgeInsets.symmetric(vertical: 64),
            child: Center(
              child: CircularProgressIndicator(color: AppColors.court),
            ),
          );
        }
        return PageWidth(
          child: EmptyStateBox(widget.missingLabel),
        );
      },
    );
  }
}
