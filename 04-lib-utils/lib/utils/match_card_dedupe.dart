import '../models/tournament_models.dart';

/// Collapses duplicate fixture cards (same round + same two teams) that can
/// appear after a double knockout generation. Prefers the match with more
/// progress so taps open the scoreboard people actually scored on.
List<LiveMatch> dedupeMatchCards(Iterable<LiveMatch> input) {
  final list = input.toList();
  if (list.length < 2) return list;

  bool placeholder(String name) {
    final n = name.trim();
    return n.isEmpty || n == 'TBD' || n == 'BYE';
  }

  final bestByKey = <String, LiveMatch>{};
  final keepAlways = <String>{};
  for (final m in list) {
    if (placeholder(m.teamA) && placeholder(m.teamB)) {
      keepAlways.add(m.id);
      continue;
    }
    final teams = [m.teamA, m.teamB]..sort();
    final key =
        '${m.tournamentId}|${m.category.name}|${m.round}|${teams.join('|')}';
    final prev = bestByKey[key];
    if (prev == null || _progress(m) > _progress(prev)) {
      bestByKey[key] = m;
    }
  }

  final keep = {...keepAlways, ...bestByKey.values.map((m) => m.id)};
  return [for (final m in list) if (keep.contains(m.id)) m];
}

int _progress(LiveMatch m) {
  var s = 0;
  if (m.status == LiveMatchStatus.finished) s += 20;
  if (m.status == LiveMatchStatus.live) s += 10;
  if (m.teamA != 'TBD' && m.teamA != 'BYE') s += 2;
  if (m.teamB != 'TBD' && m.teamB != 'BYE') s += 2;
  s += m.periods.length * 3;
  s += m.scoreA + m.scoreB;
  return s;
}
