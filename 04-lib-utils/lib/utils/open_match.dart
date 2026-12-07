import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';

/// Opens a match scoreboard by stable match id (never by list index).
///
/// Uses [GoRouter.push] so navigating between scoreboards always carries the
/// correct id — duplicate knockout fixtures previously made [go] land on the
/// wrong match when labels looked identical.
void openMatchScoreboard(BuildContext context, String matchId) {
  final id = matchId.trim();
  if (id.isEmpty) return;

  final match = AppState.instance.matchById(id);
  if (match == null) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('That match is no longer available')),
    );
    return;
  }

  final path = '/match/$id';
  final location =
      match.status == LiveMatchStatus.live ? '$path?view=board' : path;
  final current = GoRouterState.of(context).uri.path;
  if (current == path) {
    context.pushReplacement(location);
    return;
  }
  context.push(location);
}
