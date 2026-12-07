import 'dart:math';

import '../models/tournament_models.dart';

/// One scheduled match before ids are assigned.
class ScheduledFixture {
  final String key;
  final String teamA;
  final String teamB;
  final String round;
  final int fixtureOrder;
  final String? knockoutNextKey;
  final bool knockoutWinnerToSideA;
  final MatchStage stage;
  final String? groupId;
  final int bestOf;

  const ScheduledFixture({
    required this.key,
    required this.teamA,
    required this.teamB,
    required this.round,
    required this.fixtureOrder,
    this.knockoutNextKey,
    this.knockoutWinnerToSideA = true,
    this.stage = MatchStage.group,
    this.groupId,
    this.bestOf = 3,
  });
}

String knockoutRoundLabel(int roundIndex, int totalRounds) {
  final remaining = totalRounds - roundIndex;
  return switch (remaining) {
    1 => 'Final',
    2 => 'Semi final',
    3 => 'Quarter final',
    4 => 'Round of 16',
    5 => 'Round of 32',
    _ => 'Round ${roundIndex + 1}',
  };
}

/// Knockout match length by round. Round of 16 and later are best of 3.
int bestOfForKnockoutRound(String round) {
  final r = round.toLowerCase();
  if (r.contains('round of 16') ||
      r.contains('quarter') ||
      r.contains('semi') ||
      r == 'final' ||
      r.contains('final')) {
    return 3;
  }
  // Earlier rounds (R32+) stay best of 3 as well for badminton consistency.
  return 3;
}

/// Fisher–Yates shuffle — used so draws are not registration-order.
List<String> shuffledEntrants(List<String> entrants, [Random? random]) {
  final rng = random ?? Random();
  final list = List<String>.from(entrants);
  for (var i = list.length - 1; i > 0; i--) {
    final j = rng.nextInt(i + 1);
    final tmp = list[i];
    list[i] = list[j];
    list[j] = tmp;
  }
  return list;
}

/// Remap a power-of-two seed list so first-round KO pairs are
/// (1st vs 3rd), (2nd vs 4th) in every block of four, then (5th vs 7th),
/// (6th vs 8th), and so on.
///
/// Bracket matches consume consecutive slots (0–1), (2–3), … so this writes:
/// `[1st, 3rd, 2nd, 4th, 5th, 7th, 6th, 8th, …]`.
List<String> arrangeFirstVsThirdBracket(List<String> paddedSeeds) {
  final n = paddedSeeds.length;
  final out = List<String>.from(paddedSeeds);
  for (var base = 0; base + 3 < n; base += 4) {
    final first = paddedSeeds[base];
    final second = paddedSeeds[base + 1];
    final third = paddedSeeds[base + 2];
    final fourth = paddedSeeds[base + 3];
    out[base] = first;
    out[base + 1] = third;
    out[base + 2] = second;
    out[base + 3] = fourth;
  }
  return out;
}

/// Fixed single-elim seed order for a power-of-two bracket (16 / 32 / 64 / …).
///
/// Positions are 1-based in the draw sheet:
/// - Seed 1 → position 1
/// - Seed 2 → position N
/// - Seed 3 → position N/2 + 1
/// - Seed 4 → position N/2
///
/// Size 16 → seeds at positions `[1,16,9,8,…]` so first-round geometry keeps
/// Seed 1 and Seed 2 in opposite halves (final only), with 3 and 4 in the
/// remaining quarters. Same rule scales to 32, 64, 128, 256, and 512.
List<int> standardSeedOrder(int bracketSize) {
  assert(bracketSize >= 2 && (bracketSize & (bracketSize - 1)) == 0);
  if (bracketSize == 2) return const [1, 2];
  var seeds = <int>[1, 2];
  while (seeds.length < bracketSize) {
    final next = <int>[];
    final sum = seeds.length * 2 + 1;
    for (var i = 0; i < seeds.length; i++) {
      final s = seeds[i];
      if (i.isEven) {
        next.add(s);
        next.add(sum - s);
      } else {
        next.add(sum - s);
        next.add(s);
      }
    }
    seeds = next;
  }
  return seeds;
}

/// Entrant with optional organizer seed number (1 = top seed).
class SeededEntrant {
  final String name;
  final int? seed;

  const SeededEntrant({required this.name, this.seed});
}

/// Place seeded + unseeded players into classic bracket slots with BYEs.
///
/// Organizer seeds keep their numbers. Unseeded players are shuffled into the
/// remaining seed numbers. Extra slots (pad to power of two) become BYEs so
/// top seeds receive byes when the field is short.
///
/// Semifinal exception: a 4-slot bracket is always drawn as 1 vs 3 and 2 vs 4
/// (not classic 1v4 / 2v3).
List<String> classicSeededKnockoutSlots(
  List<SeededEntrant> entrants, [
  Random? random,
]) {
  if (entrants.length < 2) return const [];
  final rng = random ?? Random();
  final playerCount = entrants.length;
  final bracketSize = _nextPowerOfTwo(playerCount);
  final seedPositions = standardSeedOrder(bracketSize);

  final assigned = <int, String>{};
  final usedNames = <String>{};
  for (final e in entrants) {
    final s = e.seed;
    if (s == null || s < 1 || s > playerCount) continue;
    if (assigned.containsKey(s)) continue;
    if (usedNames.contains(e.name)) continue;
    assigned[s] = e.name;
    usedNames.add(e.name);
  }

  final unseeded = shuffledEntrants(
    [
      for (final e in entrants)
        if (!usedNames.contains(e.name)) e.name,
    ],
    rng,
  );
  var u = 0;
  for (var s = 1; s <= playerCount; s++) {
    if (assigned.containsKey(s)) continue;
    if (u < unseeded.length) {
      assigned[s] = unseeded[u++];
    }
  }
  for (var s = playerCount + 1; s <= bracketSize; s++) {
    assigned[s] = 'BYE';
  }

  // Organizer rule: 4-player knockout = semis as 1v3 and 2v4.
  if (bracketSize == 4) {
    return arrangeFirstVsThirdBracket([
      assigned[1] ?? 'BYE',
      assigned[2] ?? 'BYE',
      assigned[3] ?? 'BYE',
      assigned[4] ?? 'BYE',
    ]);
  }

  return [for (final s in seedPositions) assigned[s] ?? 'BYE'];
}

int _nextPowerOfTwo(int n) {
  var size = 1;
  while (size < n) {
    size *= 2;
  }
  return size;
}

/// Classic BWF bracket slots from an ordered list (index 0 = seed 1, …).
///
/// Pads to the next power of two with BYEs and places entrants using
/// [standardSeedOrder] so top seeds are separated (1 vs 2 only in the final).
List<String> orderedKnockoutSlots(List<String> orderedEntrants, [Random? random]) {
  if (orderedEntrants.length < 2) return const [];
  final seeded = [
    for (var i = 0; i < orderedEntrants.length; i++)
      SeededEntrant(name: orderedEntrants[i], seed: i + 1),
  ];
  return classicSeededKnockoutSlots(seeded, random);
}

/// Build first-round knockout slots: shuffle draw order, then fixed seed
/// placement (seed 1 at top, seed 2 at bottom, etc.).
List<String> randomKnockoutSeeds(List<String> entrants, [Random? random]) {
  final rng = random ?? Random();
  final players = shuffledEntrants(entrants, rng);
  return orderedKnockoutSlots(players, rng);
}

/// Keep advancer / seed order (A1, B1, C1…). For a 4-player semifinal
/// bracket, pair 1v3 and 2v4; larger fields use classic BWF placement.
List<String> fixedKnockoutSeeds(List<String> entrants) {
  final ordered = List<String>.from(entrants);
  final bracketSize = _nextPowerOfTwo(ordered.length);
  final padded = [
    ...ordered,
    for (var i = ordered.length; i < bracketSize; i++) 'BYE',
  ];
  if (bracketSize == 4) {
    return arrangeFirstVsThirdBracket(padded);
  }
  return orderedKnockoutSlots(ordered);
}

/// Split entrants into labelled pools (A, B, C…).
/// Entrants are shuffled first so pools are not consecutive registration blocks.
List<MapEntry<String, List<String>>> splitIntoGroups(
  List<String> entrants,
  int groupSize, {
  Random? random,
}) {
  final pool = shuffledEntrants(entrants, random);
  if (groupSize <= 0 || pool.length <= groupSize) {
    return [MapEntry('All', pool)];
  }

  final groups = <MapEntry<String, List<String>>>[];
  var labelIndex = 0;
  for (var i = 0; i < pool.length; i += groupSize) {
    final end = (i + groupSize > pool.length) ? pool.length : i + groupSize;
    final label = String.fromCharCode(65 + labelIndex);
    groups.add(MapEntry(label, pool.sublist(i, end)));
    labelIndex++;
  }
  return groups;
}

/// Interleave group advancers for cross-pool knockout seeding (A1, B1, C1, A2…).
List<String> interleaveAdvancers(Map<String, List<String>> byGroup) {
  if (byGroup.isEmpty) return const [];
  final keys = byGroup.keys.toList()..sort();
  final lists = keys.map((k) => byGroup[k]!).toList();
  final maxRank = lists.map((l) => l.length).reduce((a, b) => a > b ? a : b);
  final out = <String>[];
  for (var rank = 0; rank < maxRank; rank++) {
    for (final list in lists) {
      if (rank < list.length) out.add(list[rank]);
    }
  }
  return out;
}

/// Single-elimination bracket.
///
/// * [randomize] true → shuffle, then classic BWF seed placement
/// * [randomize] false → keep advancer order + classic BWF placement
/// * [seededEntrants] non-null → organizer seeds + classic placement (ignores [randomize])
///
/// Exception: any 4-slot bracket (semifinals) is always 1 vs 3 and 2 vs 4.
List<ScheduledFixture> scheduleKnockout(
  List<String> entrants, {
  MatchStage stage = MatchStage.knockout,
  String? groupId,
  int orderOffset = 0,
  Random? random,
  bool randomize = true,
  List<SeededEntrant>? seededEntrants,
}) {
  final names = seededEntrants != null
      ? seededEntrants.map((e) => e.name).toList()
      : entrants;
  if (names.length < 2) return const [];

  final seeds = seededEntrants != null
      ? classicSeededKnockoutSlots(seededEntrants, random)
      : randomize
          ? randomKnockoutSeeds(entrants, random)
          : fixedKnockoutSeeds(entrants);
  final bracketSize = seeds.length;

  final totalRounds = bracketSize.bitLength - 1;
  final roundCounts = <int>[
    for (var r = 0; r < totalRounds; r++) bracketSize >> (r + 1),
  ];

  final specs = <String, ScheduledFixture>{};
  var order = orderOffset;

  for (var r = 0; r < totalRounds; r++) {
    for (var i = 0; i < roundCounts[r]; i++) {
      final key = 'ko-r$r-m$i';
      String teamA = 'TBD';
      String teamB = 'TBD';

      if (r == 0) {
        teamA = seeds[i * 2];
        teamB = seeds[i * 2 + 1];
      }

      String? nextKey;
      var winnerToA = true;
      if (r < totalRounds - 1) {
        final nextRound = r + 1;
        final nextIndex = i ~/ 2;
        nextKey = 'ko-r$nextRound-m$nextIndex';
        winnerToA = i.isEven;
      }

      final roundLabel = knockoutRoundLabel(r, totalRounds);
      specs[key] = ScheduledFixture(
        key: key,
        teamA: teamA,
        teamB: teamB,
        round: roundLabel,
        fixtureOrder: order++,
        knockoutNextKey: nextKey,
        knockoutWinnerToSideA: winnerToA,
        stage: stage,
        groupId: groupId,
        bestOf: bestOfForKnockoutRound(roundLabel),
      );
    }
  }

  for (final entry in specs.entries) {
    final fx = entry.value;
    if (!entry.key.startsWith('ko-r0-')) continue;
    if (fx.knockoutNextKey == null) continue;
    final aBye = fx.teamA == 'BYE';
    final bBye = fx.teamB == 'BYE';
    if (!aBye && !bBye) continue;

    final winner = aBye ? fx.teamB : fx.teamA;
    if (winner == 'BYE') continue;
    final next = specs[fx.knockoutNextKey!];
    if (next == null) continue;

    if (fx.knockoutWinnerToSideA) {
      specs[fx.knockoutNextKey!] = ScheduledFixture(
        key: next.key,
        teamA: winner,
        teamB: next.teamB,
        round: next.round,
        fixtureOrder: next.fixtureOrder,
        knockoutNextKey: next.knockoutNextKey,
        knockoutWinnerToSideA: next.knockoutWinnerToSideA,
        stage: next.stage,
        groupId: next.groupId,
        bestOf: next.bestOf,
      );
    } else {
      specs[fx.knockoutNextKey!] = ScheduledFixture(
        key: next.key,
        teamA: next.teamA,
        teamB: winner,
        round: next.round,
        fixtureOrder: next.fixtureOrder,
        knockoutNextKey: next.knockoutNextKey,
        knockoutWinnerToSideA: next.knockoutWinnerToSideA,
        stage: next.stage,
        groupId: next.groupId,
        bestOf: next.bestOf,
      );
    }
  }

  final list = specs.values.toList()
    ..sort((a, b) => a.fixtureOrder.compareTo(b.fixtureOrder));
  return list;
}

/// Berger / circle schedule for one pool (entrant order is shuffled first).
///
/// Groups of 4 (after optional BYE pad for odd counts that land on 4) use a
/// seeded round order so Round 1 is always (1st vs 3rd), (2nd vs 4th).
List<ScheduledFixture> scheduleRoundRobinPool({
  required List<String> entrants,
  required TournamentFormat format,
  required int legs,
  required String groupLabel,
  required String? groupId,
  required int orderOffset,
  Random? random,
}) {
  if (entrants.length < 2) return const [];

  final prefix = switch (format) {
    TournamentFormat.league => 'League',
    _ => 'Round robin',
  };
  final poolPrefix =
      groupId == null || groupId == 'All' ? prefix : '$prefix · Group $groupLabel';

  final baseOrder = shuffledEntrants(entrants, random);
  final withBye = List<String>.from(baseOrder);
  if (withBye.length.isOdd) withBye.add('BYE');

  // 4-slot pools (3+BYE or 4 players): fixed (1v3)/(2v4) round structure.
  if (withBye.length == 4) {
    return _scheduleFirstVsThirdFourPlayerPool(
      players: withBye,
      legs: legs,
      groupLabel: groupLabel,
      groupId: groupId,
      poolPrefix: poolPrefix,
      orderOffset: orderOffset,
    );
  }

  final all = <ScheduledFixture>[];
  var order = orderOffset;
  final rng = random ?? Random();

  for (var leg = 1; leg <= legs; leg++) {
    final players = List<String>.from(withBye);
    final n = players.length;
    final rounds = n - 1;
    final legLabel = legs > 1 ? ' · Leg $leg' : '';

    for (var round = 0; round < rounds; round++) {
      final roundPairs = <(String, String)>[];

      if (round == 0 && n >= 4) {
        // Opening round: (1st vs 3rd), (2nd vs 4th) in every block of four.
        final used = <int>{};
        for (var base = 0; base + 3 < n; base += 4) {
          roundPairs.add((players[base], players[base + 2]));
          roundPairs.add((players[base + 1], players[base + 3]));
          used.addAll({base, base + 1, base + 2, base + 3});
        }
        final leftover = <int>[
          for (var i = 0; i < n; i++)
            if (!used.contains(i)) i,
        ];
        for (var i = 0; i + 1 < leftover.length; i += 2) {
          roundPairs.add((players[leftover[i]], players[leftover[i + 1]]));
        }
      } else {
        for (var i = 0; i < n ~/ 2; i++) {
          roundPairs.add((players[i], players[n - 1 - i]));
        }
      }

      final playable = <(String, String)>[];
      for (final pair in roundPairs) {
        var a = pair.$1;
        var b = pair.$2;
        if (a == 'BYE' || b == 'BYE') continue;
        if (leg == 2) {
          final tmp = a;
          a = b;
          b = tmp;
        }
        playable.add((a, b));
      }

      // Keep (1v3)/(2v4) order on round 1; shuffle later rounds only.
      if (round > 0) {
        for (var i = playable.length - 1; i > 0; i--) {
          final j = rng.nextInt(i + 1);
          final tmp = playable[i];
          playable[i] = playable[j];
          playable[j] = tmp;
        }
      }

      for (var i = 0; i < playable.length; i++) {
        final pair = playable[i];
        all.add(ScheduledFixture(
          key: 'g$groupLabel-l$leg-r${round + 1}-m$i',
          teamA: pair.$1,
          teamB: pair.$2,
          round: '$poolPrefix · Round ${round + 1}$legLabel',
          fixtureOrder: order++,
          stage: MatchStage.group,
          groupId: groupId == 'All' ? null : groupId,
        ));
      }

      final anchor = players.first;
      final rotating = players.sublist(1);
      final last = rotating.removeLast();
      rotating.insert(0, last);
      players
        ..clear()
        ..add(anchor)
        ..addAll(rotating);
    }
  }

  return all;
}

/// Four-player (or 3+BYE) pool: Round 1 = 1v3 & 2v4, then 1v4 & 2v3, then 1v2 & 3v4.
List<ScheduledFixture> _scheduleFirstVsThirdFourPlayerPool({
  required List<String> players,
  required int legs,
  required String groupLabel,
  required String? groupId,
  required String poolPrefix,
  required int orderOffset,
}) {
  assert(players.length == 4);
  // Index pairs: (1st,3rd), (2nd,4th) then (1st,4th), (2nd,3rd) then (1st,2nd), (3rd,4th).
  const roundIndexPairs = <List<(int, int)>>[
    [(0, 2), (1, 3)],
    [(0, 3), (1, 2)],
    [(0, 1), (2, 3)],
  ];

  final all = <ScheduledFixture>[];
  var order = orderOffset;

  for (var leg = 1; leg <= legs; leg++) {
    final legLabel = legs > 1 ? ' · Leg $leg' : '';
    for (var r = 0; r < roundIndexPairs.length; r++) {
      var matchIndex = 0;
      for (final idx in roundIndexPairs[r]) {
        var a = players[idx.$1];
        var b = players[idx.$2];
        if (leg == 2) {
          final tmp = a;
          a = b;
          b = tmp;
        }
        if (a == 'BYE' || b == 'BYE') continue;
        all.add(ScheduledFixture(
          key: 'g$groupLabel-l$leg-r${r + 1}-m$matchIndex',
          teamA: a,
          teamB: b,
          round: '$poolPrefix · Round ${r + 1}$legLabel',
          fixtureOrder: order++,
          stage: MatchStage.group,
          groupId: groupId == 'All' ? null : groupId,
        ));
        matchIndex++;
      }
    }
  }

  return all;
}

/// Group-stage fixtures (pools + optional double round robin).
List<ScheduledFixture> scheduleGroupStage({
  required Tournament tournament,
  required List<String> entrants,
  Random? random,
}) {
  final format = tournament.format == TournamentFormat.multistage
      ? TournamentFormat.roundRobin
      : tournament.format;
  final legs = tournament.roundRobinLegs.clamp(1, 2);
  final groups = splitIntoGroups(
    entrants,
    tournament.groupSize,
    random: random,
  );

  final all = <ScheduledFixture>[];
  var order = 0;
  for (final group in groups) {
    all.addAll(
      scheduleRoundRobinPool(
        entrants: group.value,
        format: format,
        legs: legs,
        groupLabel: group.key,
        groupId: group.key == 'All' ? null : group.key,
        orderOffset: order,
        random: random,
      ),
    );
    if (all.isNotEmpty) order = all.last.fixtureOrder + 1;
  }
  return all;
}

List<ScheduledFixture> scheduleForTournament({
  required Tournament tournament,
  required List<String> entrants,
  List<SeededEntrant>? seededEntrants,
  Random? random,
}) {
  return switch (tournament.format) {
    TournamentFormat.knockout => scheduleKnockout(
        entrants,
        random: random,
        seededEntrants:
            tournament.drawMode == DrawMode.seeded ? seededEntrants : null,
      ),
    TournamentFormat.league ||
    TournamentFormat.roundRobin ||
    TournamentFormat.multistage =>
      scheduleGroupStage(
        tournament: tournament,
        entrants: entrants,
        random: random,
      ),
  };
}

/// Knockout bracket seeded from group-stage advancers.
/// Keeps interleaved group order (A1, B1, C1… as seeds 1, 2, 3…). A 4-player
/// field is drawn as semifinals: 1v3 and 2v4. Larger fields use BWF placement.
List<ScheduledFixture> scheduleKnockoutFromGroups({
  required List<String> advancers,
  int orderOffset = 0,
  Random? random,
}) {
  return scheduleKnockout(
    advancers,
    stage: MatchStage.knockout,
    orderOffset: orderOffset,
    random: random,
    randomize: false,
  );
}

// Legacy alias
List<ScheduledFixture> scheduleForFormat({
  required TournamentFormat format,
  required List<String> entrants,
}) =>
    scheduleForTournament(
      tournament: Tournament(
        id: '',
        name: '',
        sport: Sport.badminton,
        location: '',
        start: DateTime.now(),
        end: DateTime.now(),
        format: format,
        maxParticipants: 32,
        entryFee: 0,
        description: '',
        organizerId: '',
        organizerName: '',
        status: TournamentStatus.upcoming,
      ),
      entrants: entrants,
    );
