import '../models/tournament_models.dart';
import 'tournament_standings.dart';

/// BWF-style round titles for a public draw sheet.
String bwfRoundTitle(String round) {
  final r = round.trim().toLowerCase();
  if (r.contains('semi')) return 'SEMI FINALS';
  if (r.contains('quarter')) return 'QUARTER FINALS';
  if (r.contains('round of 64')) return 'ROUND OF 64';
  if (r.contains('round of 32')) return 'ROUND OF 32';
  if (r.contains('round of 16')) return 'ROUND OF 16';
  if (r == 'final' || r.contains('final')) return 'FINAL';
  return round.trim().toUpperCase();
}

/// Sets to print on a BWF draw cell (completed games + live game).
List<(int, int)> bwfScoreSets(LiveMatch match) {
  final out = List<(int, int)>.from(match.periods);
  if (match.status == LiveMatchStatus.live) {
    out.add((match.scoreA, match.scoreB));
  } else if (match.status == LiveMatchStatus.finished && out.isEmpty) {
    if (match.scoreA > 0 || match.scoreB > 0) {
      out.add((match.scoreA, match.scoreB));
    }
  }
  return out;
}

/// Rounds in tree order (first round → final). Each round is ordered so
/// matches `2i` and `2i+1` feed match `i` in the next round (BWF draw).
List<List<LiveMatch>> buildBwfBracketRounds(List<LiveMatch> matches) {
  if (matches.isEmpty) return const [];
  final grouped = groupKnockoutByRound(matches);
  final roundNames = grouped.keys.toList()
    ..sort((a, b) {
      final ma = grouped[a]!.first.fixtureOrder;
      final mb = grouped[b]!.first.fixtureOrder;
      return ma.compareTo(mb);
    });
  if (roundNames.isEmpty) return const [];

  final first = List<LiveMatch>.from(grouped[roundNames.first]!)
    ..sort((a, b) => a.fixtureOrder.compareTo(b.fixtureOrder));
  final rounds = <List<LiveMatch>>[first];

  for (var r = 1; r < roundNames.length; r++) {
    final prev = rounds.last;
    final pool = List<LiveMatch>.from(grouped[roundNames[r]]!)
      ..sort((a, b) => a.fixtureOrder.compareTo(b.fixtureOrder));
    final nextRound = <LiveMatch>[];
    final used = <String>{};

    for (var i = 0; i < prev.length; i += 2) {
      final feeder = prev[i];
      LiveMatch? found;
      final nextId = feeder.knockoutNextMatchId;
      if (nextId != null && nextId.isNotEmpty) {
        for (final m in pool) {
          if (m.id == nextId) {
            found = m;
            break;
          }
        }
      }
      if (found == null) {
        for (final m in pool) {
          if (!used.contains(m.id)) {
            found = m;
            break;
          }
        }
      }
      if (found != null && used.add(found.id)) {
        nextRound.add(found);
      }
    }
    for (final m in pool) {
      if (used.add(m.id)) nextRound.add(m);
    }
    rounds.add(nextRound);
  }
  return rounds;
}
