/// Organiser setup for Auto Schedule. Stored on the tournament.
class AutoScheduleConfig {
  final DateTime startDate;
  final DateTime endDate;

  /// Minutes from midnight. End must be later on the same clock.
  final int startMinutes;
  final int endMinutes;
  final List<String> courts;

  /// Category enum name → estimated minutes.
  final Map<String, int> durationByCategory;
  final int restMinutes;
  final bool balanceCourts;
  final bool prioritiseEarlierRounds;
  final bool assignUmpires;
  final bool breaksEnabled;
  final List<AutoBreak> breaks;

  /// Category enum names, first = highest priority.
  final List<String> categoryOrder;

  const AutoScheduleConfig({
    required this.startDate,
    required this.endDate,
    required this.startMinutes,
    required this.endMinutes,
    required this.courts,
    required this.durationByCategory,
    this.restMinutes = 15,
    this.balanceCourts = true,
    this.prioritiseEarlierRounds = true,
    this.assignUmpires = true,
    this.breaksEnabled = false,
    this.breaks = const [],
    this.categoryOrder = const [],
  });

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  List<AutoBreak> get activeBreaks => breaksEnabled ? breaks : const [];

  int durationFor(String categoryName) {
    final n = durationByCategory[categoryName];
    if (n != null && n >= 5 && n <= 180) return n;
    return 40;
  }

  String? validate() {
    if (dateOnly(endDate).isBefore(dateOnly(startDate))) {
      return 'End date cannot be before the start date.';
    }
    if (endMinutes <= startMinutes) {
      return 'End time must be later than the start time.';
    }
    if (courts.isEmpty) return 'Select at least one court.';
    if (restMinutes < 0 || restMinutes > 180) {
      return 'Rest must be between 0 and 180 minutes.';
    }
    for (final b in activeBreaks) {
      if (b.name.trim().isEmpty) return 'Give every break a name.';
      if (b.endMinutes <= b.startMinutes) {
        return '${b.name} must end after it starts.';
      }
      if (b.startMinutes < startMinutes || b.endMinutes > endMinutes) {
        return '${b.name} must sit inside the tournament hours.';
      }
    }
    return null;
  }

  AutoScheduleConfig copyWith({
    DateTime? startDate,
    DateTime? endDate,
    int? startMinutes,
    int? endMinutes,
    List<String>? courts,
    Map<String, int>? durationByCategory,
    int? restMinutes,
    bool? balanceCourts,
    bool? prioritiseEarlierRounds,
    bool? assignUmpires,
    bool? breaksEnabled,
    List<AutoBreak>? breaks,
    List<String>? categoryOrder,
  }) {
    return AutoScheduleConfig(
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
      courts: courts ?? this.courts,
      durationByCategory: durationByCategory ?? this.durationByCategory,
      restMinutes: restMinutes ?? this.restMinutes,
      balanceCourts: balanceCourts ?? this.balanceCourts,
      prioritiseEarlierRounds:
          prioritiseEarlierRounds ?? this.prioritiseEarlierRounds,
      assignUmpires: assignUmpires ?? this.assignUmpires,
      breaksEnabled: breaksEnabled ?? this.breaksEnabled,
      breaks: breaks ?? this.breaks,
      categoryOrder: categoryOrder ?? this.categoryOrder,
    );
  }

  Map<String, dynamic> toJson() => {
        'startDate': dateOnly(startDate).toIso8601String(),
        'endDate': dateOnly(endDate).toIso8601String(),
        'startMinutes': startMinutes,
        'endMinutes': endMinutes,
        'courts': courts,
        'durationByCategory': durationByCategory,
        'restMinutes': restMinutes,
        'balanceCourts': balanceCourts,
        'prioritiseEarlierRounds': prioritiseEarlierRounds,
        'assignUmpires': assignUmpires,
        'breaksEnabled': breaksEnabled,
        'breaks': [for (final b in breaks) b.toJson()],
        'categoryOrder': categoryOrder,
      };

  static AutoScheduleConfig? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    final start = DateTime.tryParse('${m['startDate']}');
    final end = DateTime.tryParse('${m['endDate']}');
    if (start == null || end == null) return null;
    final durations = <String, int>{};
    final rawDurations = m['durationByCategory'];
    if (rawDurations is Map) {
      rawDurations.forEach((key, value) {
        final n = value is num ? value.toInt() : int.tryParse('$value');
        if (n != null) durations['$key'] = n;
      });
    }
    final courts = <String>[
      for (final c in (m['courts'] as List?) ?? const [])
        if ('$c'.trim().isNotEmpty) '$c'.trim(),
    ];
    final order = <String>[
      for (final c in (m['categoryOrder'] as List?) ?? const [])
        if ('$c'.trim().isNotEmpty) '$c'.trim(),
    ];
    final breaks = <AutoBreak>[
      for (final b in (m['breaks'] as List?) ?? const [])
        if (AutoBreak.tryParse(b) != null) AutoBreak.tryParse(b)!,
    ];
    return AutoScheduleConfig(
      startDate: dateOnly(start),
      endDate: dateOnly(end),
      startMinutes: (m['startMinutes'] as num?)?.toInt() ?? 9 * 60,
      endMinutes: (m['endMinutes'] as num?)?.toInt() ?? 22 * 60,
      courts: courts,
      durationByCategory: durations,
      restMinutes: (m['restMinutes'] as num?)?.toInt() ?? 15,
      balanceCourts: m['balanceCourts'] != false,
      prioritiseEarlierRounds: m['prioritiseEarlierRounds'] != false,
      assignUmpires: m['assignUmpires'] != false,
      breaksEnabled: m['breaksEnabled'] == true,
      breaks: breaks,
      categoryOrder: order,
    );
  }
}

class AutoBreak {
  final String id;
  final String name;
  final int startMinutes;
  final int endMinutes;

  const AutoBreak({
    required this.id,
    required this.name,
    required this.startMinutes,
    required this.endMinutes,
  });

  int get durationMinutes => endMinutes - startMinutes;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'startMinutes': startMinutes,
        'endMinutes': endMinutes,
      };

  static AutoBreak? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    final start = (m['startMinutes'] as num?)?.toInt();
    final end = (m['endMinutes'] as num?)?.toInt();
    if (start == null || end == null) return null;
    final id = '${m['id'] ?? ''}'.trim();
    if (id.isEmpty) return null;
    return AutoBreak(
      id: id,
      name: '${m['name'] ?? 'Break'}'.trim(),
      startMinutes: start,
      endMinutes: end,
    );
  }
}
