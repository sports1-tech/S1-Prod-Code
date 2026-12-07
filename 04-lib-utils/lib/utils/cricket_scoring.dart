import '../models/cricket_models.dart';

/// Pure cricket scoring rules used by the umpire board and AppState.
class CricketScoring {
  CricketScoring._();

  static int maxBalls({required int oversLimit, required int ballsPerOver}) {
    if (oversLimit <= 0) return 1 << 30; // Test / unlimited
    return oversLimit * ballsPerOver;
  }

  /// Apply one ball event to [innings]. Returns true if the innings should close.
  static bool applyBall({
    required CricketInnings innings,
    required CricketBallEvent event,
    required int oversLimit,
    required int ballsPerOver,
    required int maxWickets,
  }) {
    innings.ballLog.add(event);
    innings.runs += event.runs;
    if (event.kind == CricketBallKind.wide ||
        event.kind == CricketBallKind.noBall ||
        event.kind == CricketBallKind.bye ||
        event.kind == CricketBallKind.legBye) {
      innings.extras += event.runs;
    }
    if (event.isWicket || event.kind == CricketBallKind.wicket) {
      innings.wickets = (innings.wickets + 1).clamp(0, maxWickets);
    }
    if (event.countsAsBall) {
      innings.ballsFaced += 1;
    }

    if (maxWickets > 0 && innings.wickets >= maxWickets) {
      innings.allOut = true;
      return true;
    }
    final legalBalls = ballsPerOver < 1 ? 6 : ballsPerOver;
    final cap = maxBalls(oversLimit: oversLimit, ballsPerOver: legalBalls);
    if (oversLimit > 0 && cap > 0 && innings.ballsFaced >= cap) {
      innings.oversComplete = true;
      return true;
    }
    if (innings.target != null &&
        innings.target! > 0 &&
        innings.runs >= innings.target!) {
      return true;
    }
    return false;
  }

  static CricketBallEvent? undoLast(CricketInnings innings) {
    if (innings.ballLog.isEmpty) return null;
    final last = innings.ballLog.removeLast();
    innings.runs = (innings.runs - last.runs).clamp(0, 1 << 30);
    if (last.kind == CricketBallKind.wide ||
        last.kind == CricketBallKind.noBall ||
        last.kind == CricketBallKind.bye ||
        last.kind == CricketBallKind.legBye) {
      innings.extras = (innings.extras - last.runs).clamp(0, 1 << 30);
    }
    if (last.isWicket || last.kind == CricketBallKind.wicket) {
      innings.wickets = (innings.wickets - 1).clamp(0, 20);
    }
    if (last.countsAsBall) {
      innings.ballsFaced = (innings.ballsFaced - 1).clamp(0, 1 << 30);
    }
    innings.allOut = false;
    innings.oversComplete = false;
    innings.declared = false;
    return last;
  }

  /// After first innings closes in a chase, open the second innings.
  static CricketInnings startChaseInnings({
    required CricketInnings first,
    required int oversLimit,
  }) {
    return CricketInnings(
      battingSideA: !first.battingSideA,
      target: first.runs + 1,
    );
  }

  static bool chaseWon(CricketInnings innings) =>
      innings.target != null &&
      innings.target! > 0 &&
      innings.runs >= innings.target!;

  static String resultAfterComplete({
    required CricketMatchState state,
    required String teamA,
    required String teamB,
  }) {
    if (state.innings.length < 2) {
      final first = state.innings.isNotEmpty ? state.innings.first : null;
      if (first == null) return 'No result';
      final winner = first.battingSideA ? teamA : teamB;
      return '$winner won';
    }
    final first = state.innings.first;
    final second = state.innings[1];
    if (chaseWon(second)) {
      final winner = second.battingSideA ? teamA : teamB;
      final wktsLeft = state.maxWickets - second.wickets;
      state.winnerSideA = second.battingSideA;
      return '$winner won by $wktsLeft wicket${wktsLeft == 1 ? '' : 's'}';
    }
    final margin = first.runs - second.runs;
    if (margin > 0) {
      final winner = first.battingSideA ? teamA : teamB;
      state.winnerSideA = first.battingSideA;
      return '$winner won by $margin run${margin == 1 ? '' : 's'}';
    }
    if (margin < 0) {
      final winner = second.battingSideA ? teamA : teamB;
      state.winnerSideA = second.battingSideA;
      return '$winner won by ${-margin} run${margin == -1 ? '' : 's'}';
    }
    state.winnerSideA = null;
    return 'Match tied';
  }

  static bool shouldSwapEnds(CricketBallEvent event) {
    if (event.kind == CricketBallKind.wide ||
        event.kind == CricketBallKind.noBall) {
      return event.runs % 2 == 1;
    }
    return event.runs % 2 == 1;
  }
}
