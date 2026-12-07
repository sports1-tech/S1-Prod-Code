/// Data models for sports1.
///
/// These mirror the entities you can see on a RankedIn-style player profile:
/// player, rankings, matches, opponents (head-to-head), events and club
/// memberships. They are plain immutable classes so they can later be wired
/// to a real backend (JSON) without touching the UI.
library;

enum Discipline { singles, doubles }

extension DisciplineLabel on Discipline {
  String get label => this == Discipline.singles ? 'Singles' : 'Doubles';
}

class WinLoss {
  final int wins;
  final int losses;
  final int events;

  const WinLoss({required this.wins, required this.losses, required this.events});

  String get record => '$wins-$losses';
}

class PlayerStats {
  /// Stats for the current season, per discipline.
  final Map<Discipline, WinLoss> season;

  /// Career stats, per discipline.
  final Map<Discipline, WinLoss> career;

  const PlayerStats({required this.season, required this.career});
}

class SkillPoint {
  final DateTime date;
  final double value;

  const SkillPoint(this.date, this.value);
}

class Player {
  /// Public id shown on the profile, e.g. R000252014.
  final String id;
  final String firstName;
  final String lastName;
  final int age;
  final String countryCode;
  final String countryFlag;
  final String city;
  final String sport;
  final bool isPro;
  final double skillLevel;
  final int followers;
  final PlayerStats stats;
  final List<SkillPoint> skillHistory;

  const Player({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.age,
    required this.countryCode,
    required this.countryFlag,
    required this.city,
    required this.sport,
    required this.isPro,
    required this.skillLevel,
    required this.followers,
    required this.stats,
    required this.skillHistory,
  });

  String get fullName => '$firstName $lastName';

  String get initials =>
      '${firstName.isNotEmpty ? firstName[0] : ''}${lastName.isNotEmpty ? lastName[0] : ''}'
          .toUpperCase();

  String get slug => fullName.toLowerCase().replaceAll(' ', '');
}

class MatchSide {
  final List<String> playerNames;
  final String countryFlag;

  const MatchSide({required this.playerNames, required this.countryFlag});

  String get label => playerNames.join(' / ');
}

class MatchRecord {
  final String eventName;
  final String round;
  final DateTime date;
  final String location;
  final Discipline discipline;
  final MatchSide home;
  final MatchSide away;

  /// Set scores as (home, away) pairs, e.g. [(6,4), (3,6), (7,5)].
  final List<(int, int)> sets;
  final bool upcoming;

  /// True when the profile owner is on the home side.
  final bool ownerIsHome;

  const MatchRecord({
    required this.eventName,
    required this.round,
    required this.date,
    required this.location,
    required this.discipline,
    required this.home,
    required this.away,
    required this.sets,
    required this.ownerIsHome,
    this.upcoming = false,
  });

  int get homeSetsWon => sets.where((s) => s.$1 > s.$2).length;
  int get awaySetsWon => sets.where((s) => s.$2 > s.$1).length;

  bool get ownerWon =>
      ownerIsHome ? homeSetsWon > awaySetsWon : awaySetsWon > homeSetsWon;
}

class RankingEntry {
  final String rankingName;
  final Discipline discipline;
  final int position;
  final int totalPlayers;
  final int points;

  /// Positions gained (+) or lost (-) since last update.
  final int movement;

  const RankingEntry({
    required this.rankingName,
    required this.discipline,
    required this.position,
    required this.totalPlayers,
    required this.points,
    required this.movement,
  });
}

class OpponentRecord {
  /// Id of the opponent if they also have a sports1 profile.
  final String? playerId;
  final String name;
  final String countryFlag;
  final int wins;
  final int losses;
  final DateTime lastPlayed;

  const OpponentRecord({
    this.playerId,
    required this.name,
    required this.countryFlag,
    required this.wins,
    required this.losses,
    required this.lastPlayed,
  });
}

enum EventType { tournament, league }

class EventEntry {
  final String name;
  final EventType type;
  final DateTime start;
  final DateTime end;
  final String location;
  final String result;
  final bool finished;

  const EventEntry({
    required this.name,
    required this.type,
    required this.start,
    required this.end,
    required this.location,
    required this.result,
    required this.finished,
  });
}

class Membership {
  final String clubName;
  final String location;
  final int memberSince;
  final String role;

  const Membership({
    required this.clubName,
    required this.location,
    required this.memberSince,
    required this.role,
  });

  String get initials {
    final words = clubName.split(' ').where((w) => w.isNotEmpty).take(2);
    return words.map((w) => w[0]).join().toUpperCase();
  }
}
