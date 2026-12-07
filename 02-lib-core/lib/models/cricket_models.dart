/// Cricket-specific domain for Sports1 tournaments.
library;

/// RTDB stores arrays as `{0: …, 1: …}` maps. A strict `is List` check
/// dropped every innings on the echo, so the board snapped back to 0/0
/// while Finish (a top-level status) still stuck.
List<dynamic> _jsonList(Object? value) {
  if (value == null) return const [];
  if (value is List) return value;
  if (value is Map) {
    final entries = value.entries.toList()
      ..sort((a, b) {
        final ai = int.tryParse(a.key.toString());
        final bi = int.tryParse(b.key.toString());
        if (ai != null && bi != null) return ai.compareTo(bi);
        return a.key.toString().compareTo(b.key.toString());
      });
    return [for (final e in entries) e.value];
  }
  return const [];
}

/// Limited-overs / Test match length presets.
enum CricketMatchFormat {
  odi('ODI', defaultOvers: 50, inningsPerSide: 1),
  test('Test', defaultOvers: null, inningsPerSide: 2),
  t20('T20', defaultOvers: 20, inningsPerSide: 1),
  t10('T10', defaultOvers: 10, inningsPerSide: 1),
  t5('T5', defaultOvers: 5, inningsPerSide: 1);

  final String label;
  final int? defaultOvers;
  final int inningsPerSide;

  const CricketMatchFormat(
    this.label, {
    required this.defaultOvers,
    required this.inningsPerSide,
  });

  bool get isLimitedOvers => defaultOvers != null;

  static CricketMatchFormat parse(String? raw) =>
      CricketMatchFormat.values.firstWhere(
        (f) => f.name == raw,
        orElse: () => CricketMatchFormat.t20,
      );
}

/// Team event categories for cricket tournaments.
enum CricketCategory {
  men('Men'),
  women('Women'),
  open('Open'),
  u19Men('U19 Men'),
  u19Women('U19 Women');

  final String label;
  const CricketCategory(this.label);

  static CricketCategory parse(String? raw) =>
      CricketCategory.values.firstWhere(
        (c) => c.name == raw,
        orElse: () => CricketCategory.open,
      );

  static const List<CricketCategory> defaults = [
    CricketCategory.men,
    CricketCategory.open,
  ];
}

enum CricketPlayerRole {
  batter('Batter'),
  bowler('Bowler'),
  allRounder('All-rounder'),
  wicketKeeper('Wicket-keeper');

  final String label;
  const CricketPlayerRole(this.label);

  static CricketPlayerRole parse(String? raw) =>
      CricketPlayerRole.values.firstWhere(
        (r) => r.name == raw,
        orElse: () => CricketPlayerRole.batter,
      );
}

/// Tournament-level cricket settings (null on badminton events).
class CricketTournamentConfig {
  CricketMatchFormat matchFormat;
  int? oversPerInnings;
  int ballsPerOver;
  int playersPerSide;
  int maxSquadSize;
  List<CricketCategory> categories;

  CricketTournamentConfig({
    this.matchFormat = CricketMatchFormat.t20,
    int? oversPerInnings,
    this.ballsPerOver = 6,
    this.playersPerSide = 11,
    this.maxSquadSize = 15,
    List<CricketCategory>? categories,
  })  : oversPerInnings = oversPerInnings ?? matchFormat.defaultOvers,
        categories = List<CricketCategory>.from(
          categories ?? CricketCategory.defaults,
        );

  int get resolvedOvers =>
      oversPerInnings ?? matchFormat.defaultOvers ?? 0;

  String get oversLabel {
    if (!matchFormat.isLimitedOvers &&
        (oversPerInnings == null || oversPerInnings == 0)) {
      return 'Unlimited (Test)';
    }
    return '$resolvedOvers overs';
  }

  Map<String, dynamic> toJson() => {
        'matchFormat': matchFormat.name,
        if (oversPerInnings != null) 'oversPerInnings': oversPerInnings,
        'ballsPerOver': ballsPerOver,
        'playersPerSide': playersPerSide,
        'maxSquadSize': maxSquadSize,
        'categories': [for (final c in categories) c.name],
      };

  factory CricketTournamentConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return CricketTournamentConfig();
    final format = CricketMatchFormat.parse(json['matchFormat']?.toString());
    final oversRaw = json['oversPerInnings'];
    final overs = oversRaw is int
        ? oversRaw
        : int.tryParse(oversRaw?.toString() ?? '');
    final cats = <CricketCategory>[];
    final rawCats = json['categories'];
    if (rawCats is List) {
      for (final c in rawCats) {
        cats.add(CricketCategory.parse(c?.toString()));
      }
    }
    return CricketTournamentConfig(
      matchFormat: format,
      oversPerInnings: overs ?? format.defaultOvers,
      ballsPerOver: int.tryParse('${json['ballsPerOver'] ?? 6}') ?? 6,
      playersPerSide: int.tryParse('${json['playersPerSide'] ?? 11}') ?? 11,
      maxSquadSize: int.tryParse('${json['maxSquadSize'] ?? 15}') ?? 15,
      categories: cats.isEmpty ? CricketCategory.defaults : cats,
    );
  }

  CricketTournamentConfig copyWith({
    CricketMatchFormat? matchFormat,
    int? oversPerInnings,
    bool clearOvers = false,
    int? ballsPerOver,
    int? playersPerSide,
    int? maxSquadSize,
    List<CricketCategory>? categories,
  }) =>
      CricketTournamentConfig(
        matchFormat: matchFormat ?? this.matchFormat,
        oversPerInnings:
            clearOvers ? null : (oversPerInnings ?? this.oversPerInnings),
        ballsPerOver: ballsPerOver ?? this.ballsPerOver,
        playersPerSide: playersPerSide ?? this.playersPerSide,
        maxSquadSize: maxSquadSize ?? this.maxSquadSize,
        categories: categories ?? this.categories,
      );
}

class CricketPlayer {
  final String id;
  String name;
  String phone;
  String email;
  CricketPlayerRole role;

  CricketPlayer({
    required this.id,
    required this.name,
    this.phone = '',
    this.email = '',
    this.role = CricketPlayerRole.batter,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (phone.isNotEmpty) 'phone': phone,
        if (email.isNotEmpty) 'email': email,
        'role': role.name,
      };

  factory CricketPlayer.fromJson(Map<String, dynamic> json) => CricketPlayer(
        id: json['id']?.toString() ?? '',
        name: (json['name']?.toString() ?? '').trim(),
        phone: (json['phone']?.toString() ?? '').trim(),
        email: (json['email']?.toString() ?? '').trim(),
        role: CricketPlayerRole.parse(json['role']?.toString()),
      );
}

class CricketTeam {
  final String id;
  final String tournamentId;
  CricketCategory category;
  String name;
  String? captainPlayerId;
  String? viceCaptainPlayerId;
  List<CricketPlayer> players;
  int? seed;
  String registeredByUserId;
  DateTime registeredAt;
  bool onWaitlist;
  String paymentStatus;
  int amountPaid;

  CricketTeam({
    required this.id,
    required this.tournamentId,
    required this.category,
    required this.name,
    this.captainPlayerId,
    this.viceCaptainPlayerId,
    List<CricketPlayer>? players,
    this.seed,
    this.registeredByUserId = '',
    DateTime? registeredAt,
    this.onWaitlist = false,
    this.paymentStatus = 'free',
    this.amountPaid = 0,
  })  : players = players ?? [],
        registeredAt = registeredAt ?? DateTime.now();

  CricketPlayer? get captain {
    final id = captainPlayerId;
    if (id == null) return null;
    for (final p in players) {
      if (p.id == id) return p;
    }
    return null;
  }

  CricketPlayer? get viceCaptain {
    final id = viceCaptainPlayerId;
    if (id == null) return null;
    for (final p in players) {
      if (p.id == id) return p;
    }
    return null;
  }

  String get displayName => name.trim().isEmpty ? 'Unnamed team' : name.trim();

  Map<String, dynamic> toJson() => {
        'id': id,
        'tournamentId': tournamentId,
        'category': category.name,
        'name': name,
        if (captainPlayerId != null) 'captainPlayerId': captainPlayerId,
        if (viceCaptainPlayerId != null)
          'viceCaptainPlayerId': viceCaptainPlayerId,
        'players': [for (final p in players) p.toJson()],
        if (seed != null) 'seed': seed,
        'registeredByUserId': registeredByUserId,
        'registeredAt': registeredAt.toIso8601String(),
        'onWaitlist': onWaitlist,
        'paymentStatus': paymentStatus,
        'amountPaid': amountPaid,
      };

  factory CricketTeam.fromJson(Map<String, dynamic> json) {
    final playersRaw = json['players'];
    final players = <CricketPlayer>[];
    if (playersRaw is List) {
      for (final p in playersRaw) {
        if (p is Map) {
          players.add(CricketPlayer.fromJson(Map<String, dynamic>.from(p)));
        }
      }
    }
    return CricketTeam(
      id: json['id']?.toString() ?? '',
      tournamentId: json['tournamentId']?.toString() ?? '',
      category: CricketCategory.parse(json['category']?.toString()),
      name: (json['name']?.toString() ?? '').trim(),
      captainPlayerId: json['captainPlayerId']?.toString(),
      viceCaptainPlayerId: json['viceCaptainPlayerId']?.toString(),
      players: players,
      seed: int.tryParse('${json['seed'] ?? ''}'),
      registeredByUserId: json['registeredByUserId']?.toString() ?? '',
      registeredAt: DateTime.tryParse(json['registeredAt']?.toString() ?? '') ??
          DateTime.now(),
      onWaitlist: json['onWaitlist'] == true,
      paymentStatus: json['paymentStatus']?.toString() ?? 'free',
      amountPaid: int.tryParse('${json['amountPaid'] ?? 0}') ?? 0,
    );
  }
}

enum CricketBallKind {
  run,
  wicket,
  wide,
  noBall,
  bye,
  legBye,
}

/// One delivery (or extra) logged by the umpire.
class CricketBallEvent {
  final DateTime at;
  final CricketBallKind kind;
  final int runs;
  final bool isWicket;
  final String? note;

  CricketBallEvent({
    DateTime? at,
    required this.kind,
    this.runs = 0,
    this.isWicket = false,
    this.note,
  }) : at = at ?? DateTime.now().toUtc();

  bool get countsAsBall =>
      kind == CricketBallKind.run ||
      kind == CricketBallKind.wicket ||
      kind == CricketBallKind.bye ||
      kind == CricketBallKind.legBye;

  Map<String, dynamic> toJson() => {
        'at': at.toIso8601String(),
        'kind': kind.name,
        'runs': runs,
        'isWicket': isWicket,
        if (note != null && note!.isNotEmpty) 'note': note,
      };

  factory CricketBallEvent.fromJson(Map<String, dynamic> json) =>
      CricketBallEvent(
        at: DateTime.tryParse(json['at']?.toString() ?? '') ??
            DateTime.now().toUtc(),
        kind: CricketBallKind.values.firstWhere(
          (k) => k.name == json['kind']?.toString(),
          orElse: () => CricketBallKind.run,
        ),
        runs: int.tryParse('${json['runs'] ?? 0}') ?? 0,
        isWicket: json['isWicket'] == true,
        note: json['note']?.toString(),
      );
}

class CricketInnings {
  /// `true` = team A batting this innings.
  bool battingSideA;
  int runs;
  int wickets;
  int ballsFaced;
  int extras;
  int? target;
  bool declared;
  bool allOut;
  bool oversComplete;
  List<CricketBallEvent> ballLog;

  CricketInnings({
    required this.battingSideA,
    this.runs = 0,
    this.wickets = 0,
    this.ballsFaced = 0,
    this.extras = 0,
    this.target,
    this.declared = false,
    this.allOut = false,
    this.oversComplete = false,
    List<CricketBallEvent>? ballLog,
  }) : ballLog = ballLog ?? [];

  String oversDisplay({int ballsPerOver = 6}) {
    final per = ballsPerOver < 1 ? 6 : ballsPerOver;
    final o = ballsFaced ~/ per;
    final b = ballsFaced % per;
    return '$o.$b';
  }

  String scoreLine({int ballsPerOver = 6}) =>
      '$runs/$wickets (${oversDisplay(ballsPerOver: ballsPerOver)})';

  bool get isClosed => declared || allOut || oversComplete;

  Map<String, dynamic> toJson() => {
        'battingSideA': battingSideA,
        'runs': runs,
        'wickets': wickets,
        'ballsFaced': ballsFaced,
        'extras': extras,
        if (target != null) 'target': target,
        'declared': declared,
        'allOut': allOut,
        'oversComplete': oversComplete,
        'ballLog': [for (final e in ballLog) e.toJson()],
      };

  factory CricketInnings.fromJson(Map<String, dynamic> json) {
    final log = <CricketBallEvent>[];
    for (final e in _jsonList(json['ballLog'])) {
      if (e is Map) {
        log.add(CricketBallEvent.fromJson(Map<String, dynamic>.from(e)));
      }
    }
    return CricketInnings(
      battingSideA: json['battingSideA'] != false,
      runs: int.tryParse('${json['runs'] ?? 0}') ?? 0,
      wickets: int.tryParse('${json['wickets'] ?? 0}') ?? 0,
      ballsFaced: int.tryParse('${json['ballsFaced'] ?? 0}') ?? 0,
      extras: int.tryParse('${json['extras'] ?? 0}') ?? 0,
      target: int.tryParse('${json['target'] ?? ''}'),
      declared: json['declared'] == true,
      allOut: json['allOut'] == true,
      oversComplete: json['oversComplete'] == true,
      ballLog: log,
    );
  }
}

/// Live cricket state attached to a [LiveMatch].
class CricketMatchState {
  List<CricketInnings> innings;
  int currentInningsIndex;
  String? strikerName;
  String? nonStrikerName;
  String? bowlerName;
  String? teamAId;
  String? teamBId;
  CricketCategory? category;
  int oversLimit;
  int ballsPerOver;
  int maxWickets;
  int inningsPerSide;
  String? resultText;
  bool? winnerSideA;

  CricketMatchState({
    List<CricketInnings>? innings,
    this.currentInningsIndex = 0,
    this.strikerName,
    this.nonStrikerName,
    this.bowlerName,
    this.teamAId,
    this.teamBId,
    this.category,
    this.oversLimit = 20,
    this.ballsPerOver = 6,
    this.maxWickets = 10,
    this.inningsPerSide = 1,
    this.resultText,
    this.winnerSideA,
  }) : innings = innings ??
            [CricketInnings(battingSideA: true)];

  CricketInnings get currentInnings {
    if (innings.isEmpty) {
      innings.add(CricketInnings(battingSideA: true));
    }
    if (currentInningsIndex < 0 || currentInningsIndex >= innings.length) {
      currentInningsIndex = innings.length - 1;
    }
    return innings[currentInningsIndex];
  }

  String scoreSummary({required String teamA, required String teamB}) {
    if (innings.isEmpty) return 'Yet to bat';
    final parts = <String>[];
    for (final inn in innings) {
      final name = inn.battingSideA ? teamA : teamB;
      parts.add('$name ${inn.scoreLine(ballsPerOver: ballsPerOver)}');
    }
    return parts.join(' · ');
  }

  Map<String, dynamic> toJson() => {
        'innings': [for (final i in innings) i.toJson()],
        'currentInningsIndex': currentInningsIndex,
        if (strikerName != null) 'strikerName': strikerName,
        if (nonStrikerName != null) 'nonStrikerName': nonStrikerName,
        if (bowlerName != null) 'bowlerName': bowlerName,
        if (teamAId != null) 'teamAId': teamAId,
        if (teamBId != null) 'teamBId': teamBId,
        if (category != null) 'category': category!.name,
        'oversLimit': oversLimit,
        'ballsPerOver': ballsPerOver,
        'maxWickets': maxWickets,
        'inningsPerSide': inningsPerSide,
        if (resultText != null) 'resultText': resultText,
        if (winnerSideA != null) 'winnerSideA': winnerSideA,
      };

  factory CricketMatchState.fromJson(Map<String, dynamic>? json) {
    if (json == null) return CricketMatchState();
    final inns = <CricketInnings>[];
    for (final i in _jsonList(json['innings'])) {
      if (i is Map) {
        inns.add(CricketInnings.fromJson(Map<String, dynamic>.from(i)));
      }
    }
    return CricketMatchState(
      innings: inns.isEmpty ? null : inns,
      currentInningsIndex:
          int.tryParse('${json['currentInningsIndex'] ?? 0}') ?? 0,
      strikerName: json['strikerName']?.toString(),
      nonStrikerName: json['nonStrikerName']?.toString(),
      bowlerName: json['bowlerName']?.toString(),
      teamAId: json['teamAId']?.toString(),
      teamBId: json['teamBId']?.toString(),
      category: json['category'] != null
          ? CricketCategory.parse(json['category']?.toString())
          : null,
      oversLimit: int.tryParse('${json['oversLimit'] ?? 20}') ?? 20,
      ballsPerOver: int.tryParse('${json['ballsPerOver'] ?? 6}') ?? 6,
      maxWickets: int.tryParse('${json['maxWickets'] ?? 10}') ?? 10,
      inningsPerSide: int.tryParse('${json['inningsPerSide'] ?? 1}') ?? 1,
      resultText: json['resultText']?.toString(),
      winnerSideA: json['winnerSideA'] is bool ? json['winnerSideA'] as bool : null,
    );
  }
}
