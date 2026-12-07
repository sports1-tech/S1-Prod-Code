import 'package:flutter/foundation.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'page_meta.dart';

const _brand = 'sports1';

/// Browser tab label. Route-specific wording stays in share/search tags.
const browserTabTitle = 'Sports1 - Play.Compete.Connect';
const _defaultTitle = browserTabTitle;
const _defaultDescription =
    'Discover local tournaments across multiple sports, register and pay '
    'online, follow live scores, draws and results, and check player rankings '
    'on sports1.';

String _clip(String text, int max) {
  final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (clean.length <= max) return clean;
  return '${clean.substring(0, max - 1).trimRight()}…';
}

({String title, String description}) _tournamentMeta(Tournament t,
    {bool live = false}) {
  final sport = t.sport.label;
  final place = t.location.trim();
  final when = Fmt.range(t.start, t.end);
  final where = place.isEmpty ? '' : ' in $place';
  final title = live
      ? '${t.name} – Live $sport Scores | $_brand'
      : '${t.name} – $sport Tournament$where | $_brand';
  final lead = live
      ? 'Live $sport scores, draws and results for ${t.name}'
      : switch (t.status) {
          TournamentStatus.completed => 'Results, draws and winners of the '
              '${t.name} $sport tournament',
          TournamentStatus.live =>
            '${t.name} $sport tournament is live now – follow scores and draws',
          _ => 'Register for the ${t.name} $sport tournament',
        };
  final about = t.description.trim();
  final description = [
    '$lead$where, $when.',
    if (about.isNotEmpty) about,
  ].join(' ');
  return (title: _clip(title, 70), description: _clip(description, 158));
}

({String title, String description}) _metaFor(Uri uri) {
  final path = uri.path;
  final parts = uri.pathSegments;
  final state = AppState.instance;

  if (parts.length == 2 && (parts[0] == 'tournament' || parts[0] == 'live')) {
    final t = state.tournamentById(parts[1]);
    if (t != null) return _tournamentMeta(t, live: parts[0] == 'live');
  }

  return switch (path) {
    '/tournaments' => (
        title: 'Sports Tournaments Near You – Upcoming & Live | $_brand',
        description: 'Browse upcoming, live and completed sports '
            'tournaments in India. Filter by sport, city, date and category, '
            'then register online on sports1.',
      ),
    '/live' => (
        title: 'Live Tournament Scores & Results Today | $_brand',
        description: 'Follow live match scores, court-by-court '
            'updates, draws and results from tournaments on sports1.',
      ),
    '/leaderboard' => (
        title: 'Player Rankings & Leaderboard | $_brand',
        description: 'See player rankings, wins and match history '
            'across categories and sports on sports1.',
      ),
    '/organizer' || '/organizer/host' => (
        title: 'Host a Sports Tournament – Organiser Tools | $_brand',
        description: 'Run your tournament on sports1: online '
            'registration and payments, automatic draws, live scoring and '
            'results for players and spectators.',
      ),
    '/privacy' => (
        title: 'Privacy Policy | $_brand',
        description: 'How sports1 collects, uses and protects your data.',
      ),
    '/terms' => (
        title: 'Terms of Use | $_brand',
        description: 'The terms for using sports1 as a player or organiser.',
      ),
    '/support' => (
        title: 'Help Center – Refunds, Withdrawals & Cancellations | $_brand',
        description: 'Answers on refunds, withdrawing from a tournament, '
            'tournament and match cancellation, fees and payments, and how '
            'to contact the sports1 team.',
      ),
    '/payments' => (
        title: 'Payments & Refunds | $_brand',
        description: 'Entry fees, the sports1 convenience fee, how to pay, '
            'and how refunds work for tournaments on sports1.',
      ),
    '/' || '' => (
        title:
            'sports1 – Sports Tournaments in India, Registration & Live Scores',
        description: _defaultDescription,
      ),
    _ => (title: _defaultTitle, description: _defaultDescription),
  };
}

/// Current page title, fed to a [Title] widget so Flutter's own app title
/// does not overwrite it on rebuild.
final pageTitle = ValueNotifier<String>(_defaultTitle);

String? _lastKey;

/// Applies the title and description for [uri] to the page head (web only).
void syncPageMeta(Uri uri) {
  final meta = _metaFor(uri);
  final key = '${uri.path}|${meta.title}|${meta.description}';
  if (key == _lastKey) return;
  _lastKey = key;
  pageTitle.value = browserTabTitle;
  applyPageMeta(
    title: meta.title,
    description: meta.description,
    path: uri.path.isEmpty ? '/' : uri.path,
  );
}
