import '../models/tournament_models.dart';

/// Right vs left service court (BWF: server's score even → right, odd → left).
enum ServeCourt { right, left }

extension ServeCourtX on ServeCourt {
  String get label => this == ServeCourt.right ? 'Right court' : 'Left court';
}

/// BWF rally-point serving state for one game.
///
/// * Serving side wins the rally → keep serve; doubles partners on that side
///   exchange service courts.
/// * Receiving side wins → service over; that side serves next (court from
///   their score: even → right, odd → left).
class BwfServeState {
  /// `true` when side A is serving.
  final bool serverSideA;

  /// Doubles: player currently on the right service court for side A.
  final String? sideARightPlayer;

  /// Doubles: player currently on the right service court for side B.
  final String? sideBRightPlayer;

  const BwfServeState({
    required this.serverSideA,
    this.sideARightPlayer,
    this.sideBRightPlayer,
  });

  ServeCourt courtForScore(int score) =>
      score.isEven ? ServeCourt.right : ServeCourt.left;

  ServeCourt servingCourt(LiveMatch match) {
    final score = serverSideA ? match.scoreA : match.scoreB;
    return courtForScore(score);
  }

  /// Team / pair label for the serving side.
  String servingSideLabel(LiveMatch match) =>
      serverSideA ? match.teamA : match.teamB;

  /// Player who should serve now (doubles), or the singles side name.
  String serverLabel(LiveMatch match) {
    if (!match.isDoublesMatch) {
      return servingSideLabel(match);
    }
    return currentServerName(match) ?? servingSideLabel(match);
  }

  String? currentServerName(LiveMatch match) {
    if (!match.isDoublesMatch) return null;
    final score = serverSideA ? match.scoreA : match.scoreB;
    final right = serverSideA ? sideARightPlayer : sideBRightPlayer;
    final players = serverSideA ? match.sideAPlayers : match.sideBPlayers;
    if (players.isEmpty) return null;
    if (players.length < 2 || right == null || !players.contains(right)) {
      return players.first;
    }
    final left =
        players.firstWhere((p) => p != right, orElse: () => players.last);
    return score.isEven ? right : left;
  }

  String? currentReceiverName(LiveMatch match) {
    if (!match.isDoublesMatch) return null;
    final score = serverSideA ? match.scoreA : match.scoreB;
    final recvRight = serverSideA ? sideBRightPlayer : sideARightPlayer;
    final players = serverSideA ? match.sideBPlayers : match.sideAPlayers;
    if (players.isEmpty) return null;
    if (players.length < 2 ||
        recvRight == null ||
        !players.contains(recvRight)) {
      return players.first;
    }
    final left =
        players.firstWhere((p) => p != recvRight, orElse: () => players.last);
    return score.isEven ? recvRight : left;
  }

  String? rightPlayerOnSide(LiveMatch match, {required bool sideA}) {
    final players = sideA ? match.sideAPlayers : match.sideBPlayers;
    if (players.isEmpty) return null;
    final right = sideA ? sideARightPlayer : sideBRightPlayer;
    if (right != null && players.contains(right)) return right;
    return players.first;
  }

  String? leftPlayerOnSide(LiveMatch match, {required bool sideA}) {
    final players = sideA ? match.sideAPlayers : match.sideBPlayers;
    if (players.isEmpty) return null;
    if (players.length < 2) return players.first;
    final right = rightPlayerOnSide(match, sideA: sideA);
    return players.firstWhere((p) => p != right, orElse: () => players.last);
  }

  bool _sameName(String? a, String b) {
    final x = a?.trim().toLowerCase() ?? '';
    final y = b.trim().toLowerCase();
    return x.isNotEmpty && x == y;
  }

  bool isServer(LiveMatch match, String name) {
    if (!match.isDoublesMatch) {
      final side = serverSideA ? match.teamA : match.teamB;
      return _sameName(side, name) ||
          LiveMatch.sideContainsPlayer(side, name);
    }
    return _sameName(currentServerName(match), name);
  }

  bool isReceiver(LiveMatch match, String name) {
    if (!match.isDoublesMatch) {
      final side = serverSideA ? match.teamB : match.teamA;
      return _sameName(side, name) ||
          LiveMatch.sideContainsPlayer(side, name);
    }
    return _sameName(currentReceiverName(match), name);
  }

  BwfServeState copyWith({
    bool? serverSideA,
    String? sideARightPlayer,
    String? sideBRightPlayer,
  }) {
    return BwfServeState(
      serverSideA: serverSideA ?? this.serverSideA,
      sideARightPlayer: sideARightPlayer ?? this.sideARightPlayer,
      sideBRightPlayer: sideBRightPlayer ?? this.sideBRightPlayer,
    );
  }

  Map<String, dynamic> toJson() => {
        'serverSideA': serverSideA,
        if (sideARightPlayer != null) 'sideARightPlayer': sideARightPlayer,
        if (sideBRightPlayer != null) 'sideBRightPlayer': sideBRightPlayer,
      };

  factory BwfServeState.fromJson(Map<String, dynamic> m) => BwfServeState(
        serverSideA: m['serverSideA'] as bool? ?? true,
        sideARightPlayer: m['sideARightPlayer'] as String?,
        sideBRightPlayer: m['sideBRightPlayer'] as String?,
      );
}

/// Initial serve for game 1.
BwfServeState initialServeState({
  required LiveMatch match,
  bool serverSideA = true,
  String? servingPlayer,
  String? receivingPlayer,
}) {
  if (!match.isDoublesMatch) {
    return BwfServeState(serverSideA: serverSideA);
  }

  final a = match.sideAPlayers;
  final b = match.sideBPlayers;

  String aRight;
  String bRight;
  if (serverSideA) {
    aRight = _prefer(a, servingPlayer);
    bRight = _prefer(b, receivingPlayer);
  } else {
    bRight = _prefer(b, servingPlayer);
    aRight = _prefer(a, receivingPlayer);
  }

  return BwfServeState(
    serverSideA: serverSideA,
    sideARightPlayer: aRight,
    sideBRightPlayer: bRight,
  );
}

String _prefer(List<String> players, String? preferred) {
  if (players.isEmpty) return '';
  if (preferred != null && players.contains(preferred)) return preferred;
  return players.first;
}

String? _otherPlayer(List<String> players, String? currentRight) {
  if (players.length < 2) return currentRight;
  if (currentRight == null || !players.contains(currentRight)) {
    return players.last;
  }
  return players.firstWhere((p) => p != currentRight, orElse: () => players.last);
}

/// Apply one scored rally (call after scores are updated).
BwfServeState applyRallyToServe({
  required BwfServeState before,
  required LiveMatch match,
  required bool pointToA,
}) {
  final serverWon =
      (before.serverSideA && pointToA) || (!before.serverSideA && !pointToA);

  if (serverWon) {
    if (!match.isDoublesMatch) return before;
    // Same server continues from the other court → partners swap R/L.
    if (before.serverSideA) {
      return before.copyWith(
        sideARightPlayer:
            _otherPlayer(match.sideAPlayers, before.sideARightPlayer),
      );
    }
    return before.copyWith(
      sideBRightPlayer:
          _otherPlayer(match.sideBPlayers, before.sideBRightPlayer),
    );
  }

  // Service over.
  return before.copyWith(serverSideA: !before.serverSideA);
}

/// Winner of the previous game serves first in the next (BWF Law).
BwfServeState serveStateForNextGame({
  required LiveMatch match,
  required bool previousGameWonByA,
}) {
  if (!match.isDoublesMatch) {
    return BwfServeState(serverSideA: previousGameWonByA);
  }
  return BwfServeState(
    serverSideA: previousGameWonByA,
    sideARightPlayer: match.sideARightPlayer ?? match.sideAPlayers.first,
    sideBRightPlayer: match.sideBRightPlayer ?? match.sideBPlayers.first,
  );
}

/// Rebuild serve state for the current game from the point log (undo / reload).
BwfServeState recomputeServeState(LiveMatch match) {
  final game = match.currentSetNumber;
  final points = [
    for (final e in match.pointLog)
      if (e.gameNumber == game) e.sideA,
  ];

  late BwfServeState state;
  if (game <= 1 || match.periods.isEmpty) {
    state = initialServeState(
      match: match,
      serverSideA: match.serverSideAInitial,
      servingPlayer: match.initialServerName,
      receivingPlayer: match.initialReceiverName,
    );
  } else {
    final prev = match.periods[game - 2];
    state = serveStateForNextGame(
      match: match,
      previousGameWonByA: prev.$1 > prev.$2,
    );
  }

  for (final toA in points) {
    state = applyRallyToServe(before: state, match: match, pointToA: toA);
  }
  return state;
}
