import '../models/auto_schedule_config.dart';
import '../models/tournament_models.dart';
import 'court_schedule_engine.dart';

/// One placed match in a draft timetable.
class AutoPlacement {
  final String matchId;
  final String court;
  final DateTime start;
  final DateTime end;
  final int slotMinutes;
  final String? umpireId;
  final String? umpireName;

  const AutoPlacement({
    required this.matchId,
    required this.court,
    required this.start,
    required this.end,
    required this.slotMinutes,
    this.umpireId,
    this.umpireName,
  });
}

class UnscheduledMatch {
  final String matchId;
  final String reason;
  final String suggestion;

  const UnscheduledMatch({
    required this.matchId,
    required this.reason,
    required this.suggestion,
  });
}

class AutoSchedulePlan {
  final List<AutoPlacement> placements;
  final List<UnscheduledMatch> unscheduled;

  /// Finals left until semifinals are finished. They do not block approval.
  final List<UnscheduledMatch> deferred;

  const AutoSchedulePlan({
    required this.placements,
    required this.unscheduled,
    this.deferred = const [],
  });

  AutoPlacement? placementFor(String matchId) {
    for (final p in placements) {
      if (p.matchId == matchId) return p;
    }
    return null;
  }
}

class AutoScheduleAudit {
  final int scheduled;
  final int unscheduled;
  final int deferred;
  final int courtsUsed;
  final DateTime? finish;
  final int playerConflicts;
  final int restViolations;
  final List<String> blocking;

  const AutoScheduleAudit({
    required this.scheduled,
    required this.unscheduled,
    required this.deferred,
    required this.courtsUsed,
    required this.finish,
    required this.playerConflicts,
    required this.restViolations,
    required this.blocking,
  });

  bool get canApprove => blocking.isEmpty && unscheduled == 0;
}

class MoveResult {
  final AutoSchedulePlan? plan;
  final String? error;

  const MoveResult({this.plan, this.error});
}

/// Builds a draft timetable. Does not write matches.
abstract final class AutoScheduleEngine {
  static int defaultDuration(LeaderboardCategory category) =>
      category.isDoubles ? 45 : 40;

  static AutoScheduleConfig initialFor({
    required Tournament tournament,
    required List<String> courts,
  }) {
    final saved = tournament.autoSchedule;
    final categories = tournament.categories;
    final order = <String>[
      for (final name in saved?.categoryOrder ?? const <String>[])
        if (categories.any((c) => c.name == name)) name,
    ];
    for (final c in categories) {
      if (!order.contains(c.name)) order.add(c.name);
    }
    final durations = <String, int>{};
    for (final c in categories) {
      final savedMinutes = saved?.durationByCategory[c.name];
      durations[c.name] = savedMinutes ?? defaultDuration(c);
    }
    final knownCourts = courts.toSet();
    final selected = <String>[
      for (final c in saved?.courts ?? courts)
        if (knownCourts.contains(c)) c,
    ];
    final start = AutoScheduleConfig.dateOnly(tournament.start);
    final eventEnd = AutoScheduleConfig.dateOnly(tournament.end);
    final end = eventEnd.isBefore(start) ? start : eventEnd;
    var startDate = saved?.startDate ?? start;
    var endDate = saved?.endDate ?? end;
    if (startDate.isBefore(start) || startDate.isAfter(end)) startDate = start;
    if (endDate.isBefore(start) || endDate.isAfter(end)) endDate = end;
    if (endDate.isBefore(startDate)) endDate = startDate;
    var startMinutes = saved?.startMinutes ?? _clockOr(tournament.start, 9 * 60);
    var endMinutes = saved?.endMinutes ?? _clockOr(tournament.end, 22 * 60);
    if (endMinutes <= startMinutes) {
      startMinutes = 9 * 60;
      endMinutes = 22 * 60;
    }
    return AutoScheduleConfig(
      startDate: startDate,
      endDate: endDate,
      startMinutes: startMinutes,
      endMinutes: endMinutes,
      courts: selected.isEmpty ? List<String>.from(courts) : selected,
      durationByCategory: durations,
      restMinutes: saved?.restMinutes ?? 15,
      balanceCourts: saved?.balanceCourts ?? true,
      prioritiseEarlierRounds: saved?.prioritiseEarlierRounds ?? true,
      assignUmpires: saved?.assignUmpires ?? true,
      breaksEnabled: saved?.breaksEnabled ?? false,
      breaks: saved?.breaks ?? const [],
      categoryOrder: order,
    );
  }

  static int _clockOr(DateTime value, int fallback) {
    if (value.hour == 0 && value.minute == 0) return fallback;
    return value.hour * 60 + value.minute;
  }

  /// Rough closing time from hours, courts, durations, and breaks.
  static DateTime? estimateFinish({
    required AutoScheduleConfig config,
    required int totalMinutes,
  }) {
    if (totalMinutes <= 0 || config.courts.isEmpty) return null;
    if (config.validate() != null) return null;
    var remaining = totalMinutes;
    var day = AutoScheduleConfig.dateOnly(config.startDate);
    final last = AutoScheduleConfig.dateOnly(config.endDate);
    DateTime? finish;
    final lanes = config.courts.length;
    while (!day.isAfter(last) && remaining > 0) {
      var minute = config.startMinutes;
      while (minute < config.endMinutes && remaining > 0) {
        final br = _breakCovering(config, minute);
        if (br != null) {
          minute = br.endMinutes;
          continue;
        }
        var chunkEnd = config.endMinutes;
        for (final b in config.activeBreaks) {
          if (b.startMinutes > minute && b.startMinutes < chunkEnd) {
            chunkEnd = b.startMinutes;
          }
        }
        final open = chunkEnd - minute;
        if (open <= 0) break;
        final capacity = open * lanes;
        final used = remaining < capacity ? remaining : capacity;
        final consumed = (used / lanes).ceil();
        minute += consumed;
        remaining -= used;
        final hour = minute ~/ 60;
        final min = minute % 60;
        finish = DateTime(day.year, day.month, day.day, hour, min);
      }
      day = day.add(const Duration(days: 1));
    }
    return remaining > 0 ? null : finish;
  }

  static int roundRank(String round) {
    final r = round.trim().toLowerCase();
    if (r == 'final' ||
        (r.contains('final') && !r.contains('semi') && !r.contains('quarter'))) {
      return 90;
    }
    if (r.contains('semi')) return 80;
    if (r.contains('quarter')) return 70;
    final of = RegExp(r'round of (\d+)').firstMatch(r);
    if (of != null) {
      final n = int.tryParse(of.group(1)!) ?? 0;
      return 60 - n.clamp(0, 59);
    }
    final n = RegExp(r'round\s*(\d+)').firstMatch(r);
    if (n != null) return int.tryParse(n.group(1)!) ?? 50;
    return 50;
  }

  static AutoSchedulePlan schedule({
    required AutoScheduleConfig config,
    required List<LiveMatch> matches,
    required List<TournamentUmpire> umpires,
    String Function(String displayName)? identityOf,
    Set<String> deferredMatchIds = const {},
  }) {
    final validation = config.validate();
    if (validation != null) {
      return AutoSchedulePlan(
        placements: const [],
        unscheduled: [
          for (final m in matches)
            if (_isPool(m, deferredMatchIds))
              UnscheduledMatch(
                matchId: m.id,
                reason: validation,
                suggestion: 'Fix the setup, then generate again.',
              ),
        ],
      );
    }

    final pool = matches.where((m) => _isPool(m, deferredMatchIds)).toList()
      ..sort((a, b) => _compare(a, b, config));
    final blockers = matches.where((m) => !_isPool(m, deferredMatchIds)).toList();
    final book = _Book(config, identityOf);
    for (final m in blockers) {
      if (m.court.trim().isEmpty) continue;
      if (m.status == LiveMatchStatus.upcoming && !m.scheduleFixed) continue;
      book.hold(
        court: m.court.trim(),
        start: m.startTime.toLocal(),
        end: CourtScheduleEngine.effectiveEnd(m),
        players: CourtScheduleEngine.playerKeys(m),
        umpireId: m.umpireId,
      );
    }

    final placements = <AutoPlacement>[];
    final missed = <UnscheduledMatch>[];
    for (final match in pool) {
      final minutes = config.durationFor(match.category.name);
      final players = CourtScheduleEngine.playerKeys(match);
      final slot = _bestSlot(config, book, minutes, players);
      if (slot == null) {
        missed.add(UnscheduledMatch(
          matchId: match.id,
          reason: _why(config, book, minutes, players),
          suggestion: _suggestion(config),
        ));
        continue;
      }
      final umpire = config.assignUmpires
          ? _pickUmpire(umpires, book, slot.court, slot.start, slot.end)
          : null;
      book.hold(
        court: slot.court,
        start: slot.start,
        end: slot.end,
        players: players,
        umpireId: umpire?.id,
      );
      placements.add(AutoPlacement(
        matchId: match.id,
        court: slot.court,
        start: slot.start,
        end: slot.end,
        slotMinutes: minutes,
        umpireId: umpire?.id,
        umpireName: umpire?.name,
      ));
    }

    final deferred = <UnscheduledMatch>[
      for (final m in matches)
        if (deferredMatchIds.contains(m.id))
          UnscheduledMatch(
            matchId: m.id,
            reason: 'Final stays open until the semifinals are finished.',
            suggestion:
                'Schedule the final from the timetable after the semis.',
          ),
    ];

    return AutoSchedulePlan(
      placements: placements,
      unscheduled: missed,
      deferred: deferred,
    );
  }

  static MoveResult moveMatch({
    required AutoSchedulePlan plan,
    required AutoScheduleConfig config,
    required List<LiveMatch> matches,
    required List<TournamentUmpire> umpires,
    required String matchId,
    required String court,
    required DateTime start,
    String Function(String displayName)? identityOf,
    String? umpireId,
    bool clearUmpire = false,
  }) {
    final match = _byId(matches, matchId);
    if (match == null) return const MoveResult(error: 'Match not found');
    final current = plan.placementFor(matchId);
    if (current == null) {
      return const MoveResult(error: 'That match is not on the draft.');
    }
    final minutes = current.slotMinutes;
    final end = start.add(Duration(minutes: minutes));
    final players = CourtScheduleEngine.playerKeys(match);
    final book = _bookWithout(plan, matches, config, identityOf, matchId);
    if (!_courtFree(book, court, start, end)) {
      return MoveResult(
        error: '$court is already booked at that time.',
      );
    }
    if (!_insideHours(config, start, end)) {
      return const MoveResult(
        error: 'That time is outside the tournament hours.',
      );
    }
    if (_hitsBreak(config, start, end)) {
      return const MoveResult(
        error: 'That time overlaps a session break.',
      );
    }
    final restPlayer = _restBlocker(book, players, start, end, config);
    if (restPlayer != null) {
      return MoveResult(
        error:
            '${_pretty(restPlayer)} needs ${config.restMinutes} min rest around this match.',
      );
    }
    TournamentUmpire? umpire;
    if (clearUmpire) {
      umpire = null;
    } else if (umpireId != null && umpireId.isNotEmpty) {
      umpire = _umpireById(umpires, umpireId);
      if (umpire == null) return const MoveResult(error: 'Umpire not found');
      if (!_umpireFree(book, umpire.id, start, end)) {
        return MoveResult(
          error: '${umpire.name} is already on another match then.',
        );
      }
    } else if (current.umpireId != null &&
        _umpireFree(book, current.umpireId!, start, end)) {
      umpire = TournamentUmpire(
        id: current.umpireId!,
        name: current.umpireName ?? '',
      );
    } else if (config.assignUmpires) {
      umpire = _pickUmpire(umpires, book, court, start, end);
    }
    final next = AutoPlacement(
      matchId: matchId,
      court: court,
      start: start,
      end: end,
      slotMinutes: minutes,
      umpireId: umpire?.id,
      umpireName: umpire?.name,
    );
    final placements = [
      for (final p in plan.placements)
        if (p.matchId != matchId) p,
      next,
    ];
    return MoveResult(
      plan: AutoSchedulePlan(
        placements: placements,
        unscheduled: plan.unscheduled,
        deferred: plan.deferred,
      ),
    );
  }

  static AutoScheduleAudit audit({
    required AutoSchedulePlan plan,
    required AutoScheduleConfig config,
    required List<LiveMatch> matches,
    String Function(String displayName)? identityOf,
  }) {
    final book = _Book(config, identityOf);
    final problems = <String>[];
    var playerConflicts = 0;
    var restViolations = 0;
    DateTime? finish;
    final courts = <String>{};
    for (final p in plan.placements) {
      final match = _byId(matches, p.matchId);
      final players = match == null
          ? const <String>[]
          : CourtScheduleEngine.playerKeys(match);
      courts.add(p.court);
      if (p.end.isAfter(finish ?? p.end)) finish = p.end;
      if (!_insideHours(config, p.start, p.end)) {
        problems.add('${_label(match)} sits outside tournament hours.');
      }
      if (_hitsBreak(config, p.start, p.end)) {
        problems.add('${_label(match)} overlaps a session break.');
      }
      if (!_courtFree(book, p.court, p.start, p.end)) {
        problems.add('${p.court} has two matches at the same time.');
      }
      final restPlayer = _restBlocker(book, players, p.start, p.end, config);
      if (restPlayer != null) {
        final overlap = _overlapsPlayer(book, players, p.start, p.end);
        if (overlap) {
          playerConflicts++;
          problems.add('${_pretty(restPlayer)} is in two matches at once.');
        } else {
          restViolations++;
          problems.add(
            '${_pretty(restPlayer)} has less than ${config.restMinutes} min rest.',
          );
        }
      }
      if (p.umpireId != null && !_umpireFree(book, p.umpireId!, p.start, p.end)) {
        problems.add('${p.umpireName ?? 'Umpire'} is on two matches at once.');
      }
      book.hold(
        court: p.court,
        start: p.start,
        end: p.end,
        players: players,
        umpireId: p.umpireId,
      );
    }
    if (plan.unscheduled.isNotEmpty) {
      problems.add(
        '${plan.unscheduled.length} matches could not be placed.',
      );
    }
    return AutoScheduleAudit(
      scheduled: plan.placements.length,
      unscheduled: plan.unscheduled.length,
      deferred: plan.deferred.length,
      courtsUsed: courts.length,
      finish: finish,
      playerConflicts: playerConflicts,
      restViolations: restViolations,
      blocking: problems,
    );
  }

  static bool _isPool(LiveMatch m, Set<String> deferred) {
    if (deferred.contains(m.id)) return false;
    if (m.teamA == 'BYE' || m.teamB == 'BYE') return false;
    if (m.status != LiveMatchStatus.upcoming) return false;
    if (m.scheduleFixed) return false;
    return true;
  }

  static int _compare(LiveMatch a, LiveMatch b, AutoScheduleConfig config) {
    if (config.prioritiseEarlierRounds) {
      final rank = roundRank(a.round).compareTo(roundRank(b.round));
      if (rank != 0) return rank;
    }
    final ai = _categoryIndex(config, a.category.name);
    final bi = _categoryIndex(config, b.category.name);
    if (ai != bi) return ai.compareTo(bi);
    final order = a.fixtureOrder.compareTo(b.fixtureOrder);
    if (order != 0) return order;
    return a.id.compareTo(b.id);
  }

  static int _categoryIndex(AutoScheduleConfig config, String name) {
    final i = config.categoryOrder.indexOf(name);
    return i < 0 ? 999 : i;
  }

  static _Slot? _bestSlot(
    AutoScheduleConfig config,
    _Book book,
    int minutes,
    List<String> players,
  ) {
    if (config.balanceCourts) {
      _Slot? best;
      var bestLoad = 1 << 30;
      for (final court in config.courts) {
        final start = _earliest(config, book, court, minutes, players);
        if (start == null) continue;
        final load = book.load[court] ?? 0;
        final betterTime = best == null || start.isBefore(best.start);
        final sameTimeLessLoad = best != null &&
            start.isAtSameMomentAs(best.start) &&
            load < bestLoad;
        if (betterTime || sameTimeLessLoad) {
          best = _Slot(
            court: court,
            start: start,
            end: start.add(Duration(minutes: minutes)),
          );
          bestLoad = load;
        }
      }
      return best;
    }
    for (final court in config.courts) {
      final start = _earliest(config, book, court, minutes, players);
      if (start == null) continue;
      return _Slot(
        court: court,
        start: start,
        end: start.add(Duration(minutes: minutes)),
      );
    }
    return null;
  }

  static DateTime? _earliest(
    AutoScheduleConfig config,
    _Book book,
    String court,
    int minutes,
    List<String> players,
  ) {
    var day = AutoScheduleConfig.dateOnly(config.startDate);
    final last = AutoScheduleConfig.dateOnly(config.endDate);
    while (!day.isAfter(last)) {
      var minute = config.startMinutes;
      while (minute + minutes <= config.endMinutes) {
        final start = DateTime(
          day.year,
          day.month,
          day.day,
          minute ~/ 60,
          minute % 60,
        );
        final end = start.add(Duration(minutes: minutes));
        if (_fits(config, book, court, start, end, players)) return start;
        minute += 5;
      }
      day = day.add(const Duration(days: 1));
    }
    return null;
  }

  static bool _fits(
    AutoScheduleConfig config,
    _Book book,
    String court,
    DateTime start,
    DateTime end,
    List<String> players,
  ) {
    if (!_insideHours(config, start, end)) return false;
    if (_hitsBreak(config, start, end)) return false;
    if (!_courtFree(book, court, start, end)) return false;
    if (_restBlocker(book, players, start, end, config) != null) return false;
    return true;
  }

  static bool _insideHours(
    AutoScheduleConfig config,
    DateTime start,
    DateTime end,
  ) {
    final day = AutoScheduleConfig.dateOnly(start);
    if (day.isBefore(AutoScheduleConfig.dateOnly(config.startDate))) {
      return false;
    }
    if (day.isAfter(AutoScheduleConfig.dateOnly(config.endDate))) return false;
    if (end.year != start.year ||
        end.month != start.month ||
        end.day != start.day) {
      return false;
    }
    final startMin = start.hour * 60 + start.minute;
    final endMin = end.hour * 60 + end.minute;
    return startMin >= config.startMinutes && endMin <= config.endMinutes;
  }

  static bool _hitsBreak(
    AutoScheduleConfig config,
    DateTime start,
    DateTime end,
  ) {
    final startMin = start.hour * 60 + start.minute;
    final endMin = end.hour * 60 + end.minute;
    for (final b in config.activeBreaks) {
      if (startMin < b.endMinutes && b.startMinutes < endMin) return true;
    }
    return false;
  }

  static AutoBreak? _breakCovering(AutoScheduleConfig config, int minute) {
    for (final b in config.activeBreaks) {
      if (minute >= b.startMinutes && minute < b.endMinutes) return b;
    }
    return null;
  }

  static bool _courtFree(_Book book, String court, DateTime start, DateTime end) {
    for (final w in book.courts[court] ?? const <_Window>[]) {
      if (CourtScheduleEngine.gapBetweenWindows(start, end, w.start, w.end) < 0) {
        return false;
      }
    }
    return true;
  }

  static bool _umpireFree(_Book book, String id, DateTime start, DateTime end) {
    for (final w in book.umpires[id] ?? const <_Window>[]) {
      if (CourtScheduleEngine.gapBetweenWindows(start, end, w.start, w.end) < 0) {
        return false;
      }
    }
    return true;
  }

  static String? _restBlocker(
    _Book book,
    List<String> players,
    DateTime start,
    DateTime end,
    AutoScheduleConfig config,
  ) {
    for (final player in players) {
      final id = book.idOf(player);
      for (final w in book.players[id] ?? const <_Window>[]) {
        final gap = CourtScheduleEngine.gapBetweenWindows(
          start,
          end,
          w.start,
          w.end,
        );
        if (gap < config.restMinutes) return player;
      }
    }
    return null;
  }

  static bool _overlapsPlayer(
    _Book book,
    List<String> players,
    DateTime start,
    DateTime end,
  ) {
    for (final player in players) {
      final id = book.idOf(player);
      for (final w in book.players[id] ?? const <_Window>[]) {
        if (CourtScheduleEngine.gapBetweenWindows(start, end, w.start, w.end) <
            0) {
          return true;
        }
      }
    }
    return false;
  }

  static String _why(
    AutoScheduleConfig config,
    _Book book,
    int minutes,
    List<String> players,
  ) {
    var restHits = 0;
    var courtHits = 0;
    String? player;
    var day = AutoScheduleConfig.dateOnly(config.startDate);
    final last = AutoScheduleConfig.dateOnly(config.endDate);
    var looked = 0;
    while (!day.isAfter(last) && looked < 400) {
      var minute = config.startMinutes;
      while (minute + minutes <= config.endMinutes && looked < 400) {
        looked++;
        final start = DateTime(
          day.year,
          day.month,
          day.day,
          minute ~/ 60,
          minute % 60,
        );
        final end = start.add(Duration(minutes: minutes));
        minute += 15;
        if (_hitsBreak(config, start, end)) continue;
        final blocked = _restBlocker(book, players, start, end, config);
        var anyCourt = false;
        for (final court in config.courts) {
          if (_courtFree(book, court, start, end)) anyCourt = true;
        }
        if (!anyCourt) {
          courtHits++;
          continue;
        }
        if (blocked != null) {
          restHits++;
          player = blocked;
        }
      }
      day = day.add(const Duration(days: 1));
    }
    if (restHits > 0 && player != null) {
      return '${_pretty(player)} needs ${config.restMinutes} min rest and no later slot is free.';
    }
    if (courtHits > 0) {
      return 'The selected courts are full inside the tournament hours.';
    }
    return 'No open slot fits this match inside the tournament hours.';
  }

  static String _suggestion(AutoScheduleConfig config) {
    if (config.courts.length < 2) {
      return 'Add another court, or extend the end time.';
    }
    return 'Extend the hours, shorten a match duration, or add a court.';
  }

  static TournamentUmpire? _pickUmpire(
    List<TournamentUmpire> umpires,
    _Book book,
    String court,
    DateTime start,
    DateTime end,
  ) {
    TournamentUmpire? floating;
    TournamentUmpire? other;
    for (final u in umpires) {
      if (!_umpireFree(book, u.id, start, end)) continue;
      if (u.assignedCourt.trim() == court) return u;
      if (u.assignedCourt.trim().isEmpty) {
        floating ??= u;
      } else {
        other ??= u;
      }
    }
    return floating ?? other;
  }

  static _Book _bookWithout(
    AutoSchedulePlan plan,
    List<LiveMatch> matches,
    AutoScheduleConfig config,
    String Function(String displayName)? identityOf,
    String skipId,
  ) {
    final book = _Book(config, identityOf);
    for (final m in matches) {
      if (m.id == skipId) continue;
      if (m.court.trim().isEmpty) continue;
      if (m.status == LiveMatchStatus.upcoming && !m.scheduleFixed) continue;
      book.hold(
        court: m.court.trim(),
        start: m.startTime.toLocal(),
        end: CourtScheduleEngine.effectiveEnd(m),
        players: CourtScheduleEngine.playerKeys(m),
        umpireId: m.umpireId,
      );
    }
    for (final p in plan.placements) {
      if (p.matchId == skipId) continue;
      final match = _byId(matches, p.matchId);
      book.hold(
        court: p.court,
        start: p.start,
        end: p.end,
        players: match == null
            ? const []
            : CourtScheduleEngine.playerKeys(match),
        umpireId: p.umpireId,
      );
    }
    return book;
  }

  static LiveMatch? _byId(List<LiveMatch> matches, String id) {
    for (final m in matches) {
      if (m.id == id) return m;
    }
    return null;
  }

  static TournamentUmpire? _umpireById(List<TournamentUmpire> list, String id) {
    for (final u in list) {
      if (u.id == id) return u;
    }
    return null;
  }

  static String _pretty(String raw) {
    return raw.split(RegExp(r'\s+')).map((word) {
      if (word.isEmpty) return word;
      return '${word[0].toUpperCase()}${word.substring(1)}';
    }).join(' ');
  }

  static String _label(LiveMatch? m) {
    if (m == null) return 'A match';
    return '${m.category.shortLabel} ${m.teamA} vs ${m.teamB}';
  }
}

class _Slot {
  final String court;
  final DateTime start;
  final DateTime end;
  const _Slot({required this.court, required this.start, required this.end});
}

class _Window {
  final DateTime start;
  final DateTime end;
  const _Window(this.start, this.end);
}

class _Book {
  final AutoScheduleConfig config;
  final String Function(String displayName)? identityOf;
  final courts = <String, List<_Window>>{};
  final players = <String, List<_Window>>{};
  final umpires = <String, List<_Window>>{};
  final load = <String, int>{};

  _Book(this.config, this.identityOf);

  String idOf(String player) {
    final id = identityOf?.call(player);
    if (id != null && id.startsWith('id:')) return id;
    return player;
  }

  void hold({
    required String court,
    required DateTime start,
    required DateTime end,
    required List<String> players,
    String? umpireId,
  }) {
    courts.putIfAbsent(court, () => []).add(_Window(start, end));
    load[court] = (load[court] ?? 0) + end.difference(start).inMinutes;
    for (final player in players) {
      this.players.putIfAbsent(idOf(player), () => []).add(_Window(start, end));
    }
    final umpire = (umpireId ?? '').trim();
    if (umpire.isNotEmpty) {
      umpires.putIfAbsent(umpire, () => []).add(_Window(start, end));
    }
  }
}
