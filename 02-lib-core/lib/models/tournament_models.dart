import 'package:flutter/material.dart';

import '../utils/player_label.dart';
import 'auto_schedule_config.dart';
import 'cricket_models.dart';
import 'registration_kyc.dart';

export 'cricket_models.dart';

/// Sports supported by sports1.
/// Badminton and Cricket are live; everything else is Coming soon in the UI.
enum Sport {
  badminton('Badminton', Icons.sports_tennis, available: true),
  padel('Padel', Icons.sports_tennis, available: false),
  pickleball('Pickleball', Icons.sports_tennis, available: false),
  tableTennis('Table Tennis', Icons.sports_tennis, available: false),
  cricket('Cricket', Icons.sports_cricket, available: true),
  football('Football', Icons.sports_soccer, available: false);

  final String label;
  final IconData icon;
  final bool available;
  const Sport(this.label, this.icon, {required this.available});

  static List<Sport> get liveSports =>
      values.where((s) => s.available).toList();

  static List<Sport> get comingSoon =>
      values.where((s) => !s.available).toList();
}

enum TournamentStatus { draft, upcoming, live, completed }

extension TournamentStatusX on TournamentStatus {
  String get label => switch (this) {
        TournamentStatus.draft => 'Draft',
        TournamentStatus.upcoming => 'Upcoming',
        TournamentStatus.live => 'LIVE',
        TournamentStatus.completed => 'Completed',
      };

  /// Visible on public tournament lists and player browse.
  bool get isPublic =>
      this == TournamentStatus.upcoming ||
      this == TournamentStatus.live ||
      this == TournamentStatus.completed;
}

enum TournamentFormat { knockout, league, roundRobin, multistage }

/// How the knockout (or first-round) draw places entrants.
enum DrawMode {
  /// Shuffle entrants, then fixed bracket seed positions.
  random,

  /// Organizer seed numbers with fixed positions (1 top, 2 bottom, 3/4 mid).
  seeded,
}

extension DrawModeX on DrawMode {
  String get label => switch (this) {
        DrawMode.random => 'Random draw',
        DrawMode.seeded => 'Seeded draw',
      };

  String get description => switch (this) {
        DrawMode.random =>
          'Players are shuffled into seed positions, then placed on a fixed knockout draw '
              '(Seed 1 at the top, Seed 2 at the bottom — they meet only in the final). '
              'A 4-player semifinal stage is always 1 vs 3 and 2 vs 4.',
        DrawMode.seeded =>
          'Assign Seed 1, 2, 3… manually. On a draw of 16, Seed 1 is position 1, Seed 2 is 16, '
              'Seed 3 is 9, and Seed 4 is 8 (same pattern for 32 / 64 / 128 / 256 / 512). '
              'A 4-player semifinal stage is always 1 vs 3 and 2 vs 4.',
      };

  static DrawMode parse(String? raw) => DrawMode.values.firstWhere(
        (m) => m.name == raw,
        orElse: () => DrawMode.random,
      );
}

extension TournamentFormatX on TournamentFormat {
  String get label => switch (this) {
        TournamentFormat.knockout => 'Direct Knockout',
        TournamentFormat.league => 'League',
        TournamentFormat.roundRobin => 'Round Robin',
        TournamentFormat.multistage => 'Groups + Knockout',
      };

  String get description => switch (this) {
        TournamentFormat.knockout =>
          'Players are eliminated after one loss. Winners advance until one champion remains. Byes are handled automatically.',
        TournamentFormat.league =>
          'Players earn points from multiple matches. The league table decides rankings — 3 points per win.',
        TournamentFormat.roundRobin =>
          'Every participant plays every other participant. Fixtures are generated automatically for the full schedule.',
        TournamentFormat.multistage =>
          'Group-stage round robin, then top players from each group advance to a knockout bracket.',
      };

  String get shortPitch => switch (this) {
        TournamentFormat.knockout => 'Lose once and you are out',
        TournamentFormat.league => 'Points from every match',
        TournamentFormat.roundRobin => 'Everyone plays everyone',
        TournamentFormat.multistage => 'Groups, then knockout',
      };

  IconData get icon => switch (this) {
        TournamentFormat.knockout => Icons.account_tree_outlined,
        TournamentFormat.league => Icons.leaderboard_outlined,
        TournamentFormat.roundRobin => Icons.grid_view_rounded,
        TournamentFormat.multistage => Icons.hub_outlined,
      };

  /// Formats shown on the Host Tournament format picker.
  static List<TournamentFormat> get hostable => const [
        TournamentFormat.knockout,
        TournamentFormat.league,
        TournamentFormat.roundRobin,
        TournamentFormat.multistage,
      ];

  bool get usesRoundRobin =>
      this == TournamentFormat.league ||
      this == TournamentFormat.roundRobin ||
      this == TournamentFormat.multistage;
}

enum MatchStage { group, knockout }

extension MatchStageX on MatchStage {
  static MatchStage parse(String? raw) => MatchStage.values.firstWhere(
        (s) => s.name == raw,
        orElse: () => MatchStage.group,
      );
}

class AppUser {
  final String id;
  final String name;
  final String email;
  final String? photoUrl;
  final String? phone;

  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    this.photoUrl,
    this.phone,
  });

  AppUser copyWith({String? photoUrl, String? phone}) => AppUser(
        id: id,
        name: name,
        email: email,
        photoUrl: photoUrl ?? this.photoUrl,
        phone: phone ?? this.phone,
      );

  String get initials {
    final words = name.split(' ').where((w) => w.isNotEmpty).take(2);
    return words.map((w) => w[0]).join().toUpperCase();
  }
}

class Registration {
  final String tournamentId;
  final String userId;
  String playerName;

  /// Stable 4-digit code for [playerName] within the tournament (`0001`–`9999`).
  String playerCode;

  final DateTime registeredAt;
  final RegistrationKyc? kyc;

  /// `free` / `paid` = confirmed slot. `pending` = paid offline, awaiting host.
  PaymentStatus paymentStatus;
  String? paymentId;
  String? paymentUtr;
  int amountPaid;

  /// Unique pay-in amount in paise (e.g. 50047 = ₹500.47) for offline UPI matching.
  int expectedAmountPaise;

  /// Amount confirmed by host, in paise.
  int amountPaidPaise;

  /// Short note embedded in the UPI link (`tn` param) — visible in the host's UPI app.
  String? paymentReference;

  /// Optional payment screenshot as a data URL (local / web storage).
  String? paymentScreenshotDataUrl;

  /// Event category — MS, WS, MD, WD.
  LeaderboardCategory category;

  /// Doubles partner name (MD / WD / Mixed / juniors).
  String? partnerName;

  /// Stable 4-digit code for [partnerName] (doubles only).
  String? partnerCode;

  /// Doubles partner mobile (required when [category] is doubles).
  String? partnerPhone;

  /// Doubles partner email (required when [category] is doubles).
  String? partnerEmail;

  /// Knockout / draw seed (1 = top seed). `null` = unseeded.
  int? seed;

  /// Organiser check-in. `null` = not marked yet.
  AttendanceStatus? attendance;

  /// When the organiser last set [attendance] for this entry.
  DateTime? attendanceAt;

  /// True when the category was full — player is queued, not in the draw.
  bool onWaitlist;

  Registration({
    required this.tournamentId,
    required this.userId,
    required this.playerName,
    this.playerCode = '',
    required this.registeredAt,
    this.kyc,
    this.paymentStatus = PaymentStatus.free,
    this.paymentId,
    this.paymentUtr,
    this.amountPaid = 0,
    this.expectedAmountPaise = 0,
    this.amountPaidPaise = 0,
    this.paymentReference,
    this.paymentScreenshotDataUrl,
    this.category = LeaderboardCategory.mensSingles,
    this.partnerName,
    this.partnerCode,
    this.partnerPhone,
    this.partnerEmail,
    this.seed,
    this.attendance,
    this.attendanceAt,
    this.onWaitlist = false,
  });

  /// Side label used on match sheets and brackets: `First M Last`.
  String get displayName {
    final self = PlayerLabel.format(playerName);
    if (category.isDoubles &&
        partnerName != null &&
        partnerName!.trim().isNotEmpty) {
      final partner = PlayerLabel.format(partnerName!);
      return '$self / $partner';
    }
    return self;
  }

  /// Primary player as shown on certificates and lists.
  String get playerLabel => PlayerLabel.format(playerName);

  int displayExpectedPaise(int tournamentEntryFee) =>
      expectedAmountPaise > 0 ? expectedAmountPaise : tournamentEntryFee * 100;

  int get displayPaidPaise =>
      amountPaidPaise > 0 ? amountPaidPaise : amountPaid * 100;

  bool get isConfirmed =>
      !onWaitlist &&
      (paymentStatus == PaymentStatus.free ||
          paymentStatus == PaymentStatus.paid);

  /// Counts toward the category entry cap (confirmed or awaiting payment).
  bool get holdsCategorySlot =>
      !onWaitlist && paymentStatus != PaymentStatus.failed;
}

/// Organizer-managed umpire on a tournament roster.
class TournamentUmpire {
  final String id;
  String name;

  /// Court this umpire is stationed on (`Court 1`, …). Empty = not assigned.
  String assignedCourt;

  TournamentUmpire({
    required this.id,
    required this.name,
    this.assignedCourt = '',
  });

  bool get hasAssignedCourt => assignedCourt.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (hasAssignedCourt) 'assignedCourt': assignedCourt.trim(),
      };

  factory TournamentUmpire.fromJson(Map<String, dynamic> json) =>
      TournamentUmpire(
        id: json['id']?.toString() ?? '',
        name: (json['name']?.toString() ?? '').trim(),
        assignedCourt: (json['assignedCourt']?.toString() ?? '').trim(),
      );
}

/// When a category is scheduled to play — published to participants.
class CategoryScheduleEntry {
  LeaderboardCategory category;
  DateTime startsAt;
  String note;

  CategoryScheduleEntry({
    required this.category,
    required this.startsAt,
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
        'category': category.name,
        'startsAt': startsAt.toIso8601String(),
        if (note.trim().isNotEmpty) 'note': note.trim(),
      };

  factory CategoryScheduleEntry.fromJson(Map<String, dynamic> json) {
    final parsed = DateTime.tryParse(json['startsAt']?.toString() ?? '');
    return CategoryScheduleEntry(
      category: LeaderboardCategoryX.parse(json['category']?.toString()),
      startsAt: parsed ?? DateTime.now(),
      note: (json['note']?.toString() ?? '').trim(),
    );
  }
}

class Tournament {
  final String id;
  String name;
  final Sport sport;
  String location;

  /// Optional Google Maps share link. When null/empty, the app builds a
  /// Maps search URL from [location].
  String? mapsUrl;
  DateTime start;
  DateTime end;
  TournamentFormat format;
  int maxParticipants;
  int minParticipants;
  int entryFee;

  /// Entry fee in rupees for each category (`mensSingles` → 500).
  /// A category missing from this map uses [entryFee]. 0 means that category is free.
  Map<String, int> categoryFees;

  String description;

  /// Organizer-authored rules and regulations shown to participants.
  String rules;

  final String organizerId;
  String organizerName;
  TournamentStatus status;

  /// When registration opens (defaults to creation time if null in older data).
  DateTime? registrationOpens;

  /// When registration closes (defaults to [start] if null in older data).
  DateTime? registrationCloses;

  /// Last moment players may withdraw. Null = use the legacy 2-day window
  /// after each registration (when [allowPlayerWithdrawal] is true).
  DateTime? withdrawalDeadline;

  /// When false, players cannot withdraw (organiser turned it off).
  bool allowPlayerWithdrawal;

  /// When a category is full, players may still join a paid/free waitlist.
  bool waitlistEnabled;

  /// Players' WhatsApp group invite link. Sent when registration closes.
  String whatsappGroupUrl;

  /// UPI ID shown to players for offline entry-fee payment (e.g. name@upi).
  String hostUpiId;

  /// Optional UPI payment QR / barcode image (data URL) shown to players.
  String? hostPaymentQrDataUrl;

  /// Wide cover the organiser uploads for the tournament page. Data URL or link.
  String? bannerImageUrl;

  /// Venue photos in the order the organiser added them. More than two play
  /// as a slideshow on the tournament page.
  List<String> venueImageUrls;

  /// Bank account for Razorpay Route — optional until gateway is enabled.
  final OrganizerPayout payout;

  /// Categories offered at this event (MS / WS / MD / WD).
  List<LeaderboardCategory> categories;

  /// Round robin legs: 1 = single, 2 = double (home & away).
  int roundRobinLegs;

  /// Players per group (0 = one combined pool).
  int groupSize;

  /// True when leftover players cannot form a full group.
  bool get requiresFullGroups => format.usesRoundRobin && groupSize > 0;

  /// Top N from each group advance to knockout (multistage only).
  int advancePerGroup;

  /// Default match length: best of 1 / 3 / 5 / 7 sets.
  int bestOf;

  /// Rally points needed to win a set (default 21).
  int pointsToWin;

  /// Tournament deuce default — stays until the organizer changes it.
  bool deuceEnabled;

  /// Win-by-2 until this score (e.g. 15 points, deuce till 21).
  int deuceCap;

  int get resolvedDeuceCap {
    if (!deuceEnabled) return pointsToWin.clamp(1, 99);
    var cap = deuceCap.clamp(1, 99);
    final points = pointsToWin.clamp(1, 99);
    if (cap < points) cap = points;
    return cap;
  }

  String get scoringRulesLabel {
    final sets = bestOf.clamp(1, 7);
    final games = (sets + 1) ~/ 2;
    final series = sets >= 3 ? 'Best of $sets · first to $games' : 'Single set';
    final points = pointsToWin.clamp(1, 99);
    if (!deuceEnabled) return '$series · first to $points';
    return '$series · $points win by 2 (cap $resolvedDeuceCap)';
  }

  /// Courts available at the venue. Generated matches are spread across them.
  int courtCount;

  List<String> get courtLabels {
    final n = courtCount.clamp(1, 12);
    return [for (var i = 1; i <= n; i++) 'Court $i'];
  }

  /// Private hub for casual / friendly matches — hidden from public listings.
  final bool isFriendly;

  /// Organizer roster of umpires who can be assigned to matches.
  List<TournamentUmpire> umpires;

  /// Play day / time per category, shown to participants.
  List<CategoryScheduleEntry> categorySchedule;

  /// Categories starred on Draws & Fixtures.
  /// When this list is not empty, "Participants by Category" shows only these.
  List<LeaderboardCategory> fixtureStarredCategories;

  /// Last Auto Schedule setup saved by the organiser. Null until they save.
  AutoScheduleConfig? autoSchedule;

  /// Random shuffle vs classic numbered seeding for draws / knockout.
  DrawMode drawMode;

  /// Cricket match format / overs / squad sizes. Null for badminton.
  CricketTournamentConfig? cricket;

  bool get isCricket => sport == Sport.cricket;

  List<String> get pitchLabels {
    final n = courtCount.clamp(1, 12);
    if (isCricket) {
      return [for (var i = 1; i <= n; i++) 'Pitch $i'];
    }
    return courtLabels;
  }

  int feeForCricket(CricketCategory category) {
    final specific = categoryFees[category.name];
    if (specific == null) return entryFee;
    return specific < 0 ? 0 : specific;
  }

  Tournament({
    required this.id,
    required this.name,
    required this.sport,
    required this.location,
    this.mapsUrl,
    required this.start,
    required this.end,
    required this.format,
    required this.maxParticipants,
    this.minParticipants = 2,
    required this.entryFee,
    this.categoryFees = const {},
    required this.description,
    this.rules = '',
    required this.organizerId,
    required this.organizerName,
    required this.status,
    this.registrationOpens,
    this.registrationCloses,
    this.withdrawalDeadline,
    this.allowPlayerWithdrawal = true,
    this.waitlistEnabled = true,
    this.whatsappGroupUrl = '',
    this.hostUpiId = '',
    this.hostPaymentQrDataUrl,
    this.bannerImageUrl,
    List<String>? venueImageUrls,
    this.payout = const OrganizerPayout(
      accountHolderName: '',
      ifsc: '',
      accountLast4: '',
    ),
    List<LeaderboardCategory>? categories,
    this.roundRobinLegs = 1,
    this.groupSize = 0,
    this.advancePerGroup = 2,
    this.bestOf = 3,
    this.pointsToWin = 21,
    this.deuceEnabled = true,
    this.deuceCap = 30,
    this.courtCount = 1,
    this.isFriendly = false,
    List<TournamentUmpire>? umpires,
    List<CategoryScheduleEntry>? categorySchedule,
    List<LeaderboardCategory>? fixtureStarredCategories,
    this.autoSchedule,
    this.drawMode = DrawMode.random,
    this.cricket,
  })  : categories = categories ??
            (sport == Sport.cricket
                ? <LeaderboardCategory>[]
                : List<LeaderboardCategory>.from(
                    LeaderboardCategory.classicOpen)),
        umpires = umpires ?? [],
        categorySchedule = categorySchedule ?? [],
        fixtureStarredCategories = List<LeaderboardCategory>.from(
          fixtureStarredCategories ?? const <LeaderboardCategory>[],
        ),
        venueImageUrls = List<String>.from(venueImageUrls ?? const []);

  DateTime get effectiveRegistrationOpens =>
      registrationOpens ?? start.subtract(const Duration(days: 14));

  DateTime get effectiveRegistrationCloses => registrationCloses ?? start;

  /// Current events whose venue or date changed. Registration stays closed
  /// until this list is cleared.
  static const registrationHoldIds = {'Thn2cz6oed4k9'};

  /// Public player registration is only open while the event is published,
  /// still before its deadline, and not on [registrationHoldIds].
  bool get acceptsRegistration {
    if (status != TournamentStatus.upcoming) return false;
    if (registrationHoldIds.contains(id)) return false;
    return DateTime.now().isBefore(effectiveRegistrationCloses);
  }

  /// Fee in rupees for one category. Falls back to [entryFee] for older events.
  int feeFor(LeaderboardCategory category) {
    final specific = categoryFees[category.name];
    if (specific == null) return entryFee;
    return specific < 0 ? 0 : specific;
  }

  bool get hasPaidEntry => categories.any((c) => feeFor(c) > 0);

  /// One line for cards: "₹500 entry", "₹200–₹800", or "Free entry".
  String get entryFeeLabel {
    final amounts = [for (final c in categories) feeFor(c)];
    if (amounts.isEmpty) {
      return entryFee <= 0 ? 'Free entry' : '₹$entryFee entry';
    }
    final paid = amounts.where((n) => n > 0).toList()..sort();
    if (paid.isEmpty) return 'Free entry';
    if (paid.length == amounts.length && paid.first == paid.last) {
      return '₹${paid.first} entry';
    }
    if (paid.first == paid.last) return 'From ₹${paid.first}';
    return '₹${paid.first}–₹${paid.last}';
  }

  CategoryScheduleEntry? scheduleFor(LeaderboardCategory category) {
    for (final s in categorySchedule) {
      if (s.category == category) return s;
    }
    return null;
  }

  /// Slots for current categories, earliest first.
  List<CategoryScheduleEntry> get publishedSchedule {
    final rows = [
      for (final c in categories)
        if (scheduleFor(c) != null) scheduleFor(c)!,
    ];
    rows.sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return rows;
  }
}

enum LiveMatchStatus { upcoming, live, finished }

enum CategoryFamily { open, junior, veteran }

enum CategoryAgeBand {
  open(CategoryFamily.open, 'OPEN CATEGORIES', 'Open', 0),
  u9(CategoryFamily.junior, 'Under 9 (U9)', 'U9', 9),
  u11(CategoryFamily.junior, 'Under 11 (U11)', 'U11', 11),
  u13(CategoryFamily.junior, 'Under 13 (U13)', 'U13', 13),
  u15(CategoryFamily.junior, 'Under 15 (U15)', 'U15', 15),
  u17(CategoryFamily.junior, 'Under 17 (U17)', 'U17', 17),
  u19(CategoryFamily.junior, 'Under 19 (U19)', 'U19', 19),
  u21(CategoryFamily.junior, 'Under 21 (U21)', 'U21', 21),
  plus35(CategoryFamily.veteran, '35+', '35+', 35),
  plus40(CategoryFamily.veteran, '40+', '40+', 40),
  plus45(CategoryFamily.veteran, '45+', '45+', 45),
  plus50(CategoryFamily.veteran, '50+', '50+', 50),
  plus55(CategoryFamily.veteran, '55+', '55+', 55),
  plus60(CategoryFamily.veteran, '60+', '60+', 60),
  plus65(CategoryFamily.veteran, '65+', '65+', 65),
  plus70(CategoryFamily.veteran, '70+', '70+', 70);

  final CategoryFamily family;
  final String sectionTitle;
  final String shortName;
  final int age;

  const CategoryAgeBand(
    this.family,
    this.sectionTitle,
    this.shortName,
    this.age,
  );
}

enum CategoryEventKind {
  mensSingles(false, "Men's Singles", 'MS'),
  womensSingles(false, "Women's Singles", 'WS'),
  mensDoubles(true, "Men's Doubles", 'MD'),
  womensDoubles(true, "Women's Doubles", 'WD'),
  mixedDoubles(true, 'Mixed Doubles', 'XD'),
  boysSingles(false, 'Boys Singles', 'BS'),
  girlsSingles(false, 'Girls Singles', 'GS'),
  boysDoubles(true, 'Boys Doubles', 'BD'),
  girlsDoubles(true, 'Girls Doubles', 'GD');

  final bool isDoubles;
  final String label;
  final String shortLabel;

  const CategoryEventKind(this.isDoubles, this.label, this.shortLabel);
}

/// Leaderboard grouping for match results (+1 point per match won).
///
/// The original four open events keep their enum names (`mensSingles`, …)
/// so existing tournaments still load. New junior / veteran / mixed values
/// are additive.
enum LeaderboardCategory {
  mensSingles(CategoryAgeBand.open, CategoryEventKind.mensSingles),
  mensDoubles(CategoryAgeBand.open, CategoryEventKind.mensDoubles),
  womensSingles(CategoryAgeBand.open, CategoryEventKind.womensSingles),
  womensDoubles(CategoryAgeBand.open, CategoryEventKind.womensDoubles),
  mixedDoubles(CategoryAgeBand.open, CategoryEventKind.mixedDoubles),

  u9BoysSingles(CategoryAgeBand.u9, CategoryEventKind.boysSingles),
  u9GirlsSingles(CategoryAgeBand.u9, CategoryEventKind.girlsSingles),
  u9BoysDoubles(CategoryAgeBand.u9, CategoryEventKind.boysDoubles),
  u9GirlsDoubles(CategoryAgeBand.u9, CategoryEventKind.girlsDoubles),
  u9MixedDoubles(CategoryAgeBand.u9, CategoryEventKind.mixedDoubles),

  u11BoysSingles(CategoryAgeBand.u11, CategoryEventKind.boysSingles),
  u11GirlsSingles(CategoryAgeBand.u11, CategoryEventKind.girlsSingles),
  u11BoysDoubles(CategoryAgeBand.u11, CategoryEventKind.boysDoubles),
  u11GirlsDoubles(CategoryAgeBand.u11, CategoryEventKind.girlsDoubles),
  u11MixedDoubles(CategoryAgeBand.u11, CategoryEventKind.mixedDoubles),

  u13BoysSingles(CategoryAgeBand.u13, CategoryEventKind.boysSingles),
  u13GirlsSingles(CategoryAgeBand.u13, CategoryEventKind.girlsSingles),
  u13BoysDoubles(CategoryAgeBand.u13, CategoryEventKind.boysDoubles),
  u13GirlsDoubles(CategoryAgeBand.u13, CategoryEventKind.girlsDoubles),
  u13MixedDoubles(CategoryAgeBand.u13, CategoryEventKind.mixedDoubles),

  u15BoysSingles(CategoryAgeBand.u15, CategoryEventKind.boysSingles),
  u15GirlsSingles(CategoryAgeBand.u15, CategoryEventKind.girlsSingles),
  u15BoysDoubles(CategoryAgeBand.u15, CategoryEventKind.boysDoubles),
  u15GirlsDoubles(CategoryAgeBand.u15, CategoryEventKind.girlsDoubles),
  u15MixedDoubles(CategoryAgeBand.u15, CategoryEventKind.mixedDoubles),

  u17BoysSingles(CategoryAgeBand.u17, CategoryEventKind.boysSingles),
  u17GirlsSingles(CategoryAgeBand.u17, CategoryEventKind.girlsSingles),
  u17BoysDoubles(CategoryAgeBand.u17, CategoryEventKind.boysDoubles),
  u17GirlsDoubles(CategoryAgeBand.u17, CategoryEventKind.girlsDoubles),
  u17MixedDoubles(CategoryAgeBand.u17, CategoryEventKind.mixedDoubles),

  u19BoysSingles(CategoryAgeBand.u19, CategoryEventKind.boysSingles),
  u19GirlsSingles(CategoryAgeBand.u19, CategoryEventKind.girlsSingles),
  u19BoysDoubles(CategoryAgeBand.u19, CategoryEventKind.boysDoubles),
  u19GirlsDoubles(CategoryAgeBand.u19, CategoryEventKind.girlsDoubles),
  u19MixedDoubles(CategoryAgeBand.u19, CategoryEventKind.mixedDoubles),

  u21BoysSingles(CategoryAgeBand.u21, CategoryEventKind.boysSingles),
  u21GirlsSingles(CategoryAgeBand.u21, CategoryEventKind.girlsSingles),
  u21BoysDoubles(CategoryAgeBand.u21, CategoryEventKind.boysDoubles),
  u21GirlsDoubles(CategoryAgeBand.u21, CategoryEventKind.girlsDoubles),
  u21MixedDoubles(CategoryAgeBand.u21, CategoryEventKind.mixedDoubles),

  plus35MensSingles(CategoryAgeBand.plus35, CategoryEventKind.mensSingles),
  plus35WomensSingles(CategoryAgeBand.plus35, CategoryEventKind.womensSingles),
  plus35MensDoubles(CategoryAgeBand.plus35, CategoryEventKind.mensDoubles),
  plus35WomensDoubles(CategoryAgeBand.plus35, CategoryEventKind.womensDoubles),
  plus35MixedDoubles(CategoryAgeBand.plus35, CategoryEventKind.mixedDoubles),

  plus40MensSingles(CategoryAgeBand.plus40, CategoryEventKind.mensSingles),
  plus40WomensSingles(CategoryAgeBand.plus40, CategoryEventKind.womensSingles),
  plus40MensDoubles(CategoryAgeBand.plus40, CategoryEventKind.mensDoubles),
  plus40WomensDoubles(CategoryAgeBand.plus40, CategoryEventKind.womensDoubles),
  plus40MixedDoubles(CategoryAgeBand.plus40, CategoryEventKind.mixedDoubles),

  plus45MensSingles(CategoryAgeBand.plus45, CategoryEventKind.mensSingles),
  plus45WomensSingles(CategoryAgeBand.plus45, CategoryEventKind.womensSingles),
  plus45MensDoubles(CategoryAgeBand.plus45, CategoryEventKind.mensDoubles),
  plus45WomensDoubles(CategoryAgeBand.plus45, CategoryEventKind.womensDoubles),
  plus45MixedDoubles(CategoryAgeBand.plus45, CategoryEventKind.mixedDoubles),

  plus50MensSingles(CategoryAgeBand.plus50, CategoryEventKind.mensSingles),
  plus50WomensSingles(CategoryAgeBand.plus50, CategoryEventKind.womensSingles),
  plus50MensDoubles(CategoryAgeBand.plus50, CategoryEventKind.mensDoubles),
  plus50WomensDoubles(CategoryAgeBand.plus50, CategoryEventKind.womensDoubles),
  plus50MixedDoubles(CategoryAgeBand.plus50, CategoryEventKind.mixedDoubles),

  plus55MensSingles(CategoryAgeBand.plus55, CategoryEventKind.mensSingles),
  plus55WomensSingles(CategoryAgeBand.plus55, CategoryEventKind.womensSingles),
  plus55MensDoubles(CategoryAgeBand.plus55, CategoryEventKind.mensDoubles),
  plus55WomensDoubles(CategoryAgeBand.plus55, CategoryEventKind.womensDoubles),
  plus55MixedDoubles(CategoryAgeBand.plus55, CategoryEventKind.mixedDoubles),

  plus60MensSingles(CategoryAgeBand.plus60, CategoryEventKind.mensSingles),
  plus60WomensSingles(CategoryAgeBand.plus60, CategoryEventKind.womensSingles),
  plus60MensDoubles(CategoryAgeBand.plus60, CategoryEventKind.mensDoubles),
  plus60WomensDoubles(CategoryAgeBand.plus60, CategoryEventKind.womensDoubles),
  plus60MixedDoubles(CategoryAgeBand.plus60, CategoryEventKind.mixedDoubles),

  plus65MensSingles(CategoryAgeBand.plus65, CategoryEventKind.mensSingles),
  plus65WomensSingles(CategoryAgeBand.plus65, CategoryEventKind.womensSingles),
  plus65MensDoubles(CategoryAgeBand.plus65, CategoryEventKind.mensDoubles),
  plus65WomensDoubles(CategoryAgeBand.plus65, CategoryEventKind.womensDoubles),
  plus65MixedDoubles(CategoryAgeBand.plus65, CategoryEventKind.mixedDoubles),

  plus70MensSingles(CategoryAgeBand.plus70, CategoryEventKind.mensSingles),
  plus70WomensSingles(CategoryAgeBand.plus70, CategoryEventKind.womensSingles),
  plus70MensDoubles(CategoryAgeBand.plus70, CategoryEventKind.mensDoubles),
  plus70WomensDoubles(CategoryAgeBand.plus70, CategoryEventKind.womensDoubles),
  plus70MixedDoubles(CategoryAgeBand.plus70, CategoryEventKind.mixedDoubles);

  final CategoryAgeBand band;
  final CategoryEventKind kind;

  const LeaderboardCategory(this.band, this.kind);

  /// Original adult events used before junior / veteran expansion.
  static const List<LeaderboardCategory> classicOpen = [
    mensSingles,
    mensDoubles,
    womensSingles,
    womensDoubles,
  ];

  static List<LeaderboardCategory> forBand(CategoryAgeBand band) =>
      values.where((c) => c.band == band).toList();

  static List<LeaderboardCategory> forFamily(CategoryFamily family) =>
      values.where((c) => c.band.family == family).toList();

  String get label => switch (band.family) {
        CategoryFamily.open => 'Open ${kind.label}',
        CategoryFamily.junior => 'Under ${band.age} ${kind.label}',
        CategoryFamily.veteran => '${band.age}+ ${kind.label}',
      };

  String get shortLabel => switch (band.family) {
        CategoryFamily.open => kind.shortLabel,
        CategoryFamily.junior => '${band.shortName} ${kind.shortLabel}',
        CategoryFamily.veteran => '${band.shortName} ${kind.shortLabel}',
      };

  bool get isDoubles => kind.isDoubles;
}

extension LeaderboardCategoryX on LeaderboardCategory {
  static LeaderboardCategory parse(String? raw) =>
      LeaderboardCategory.values.firstWhere(
        (c) => c.name == raw,
        orElse: () => LeaderboardCategory.mensSingles,
      );
}

/// One rally scored on the umpire board — timestamped for the point history.
class MatchPointEvent {
  final DateTime at;
  final bool sideA;
  final int scoreA;
  final int scoreB;
  final int gameNumber;

  /// Player who won the rally (doubles: that partner; singles: side label).
  final String? scorerName;

  const MatchPointEvent({
    required this.at,
    required this.sideA,
    required this.scoreA,
    required this.scoreB,
    required this.gameNumber,
    this.scorerName,
  });

  Map<String, dynamic> toJson() => {
        'at': at.toIso8601String(),
        'sideA': sideA,
        'scoreA': scoreA,
        'scoreB': scoreB,
        'gameNumber': gameNumber,
        if (scorerName != null && scorerName!.trim().isNotEmpty)
          'scorerName': scorerName,
      };

  factory MatchPointEvent.fromJson(Map<String, dynamic> m) => MatchPointEvent(
        at: DateTime.tryParse(m['at']?.toString() ?? '') ??
            DateTime.now().toUtc(),
        sideA: m['sideA'] is bool ? m['sideA'] as bool : true,
        scoreA: (m['scoreA'] as num?)?.toInt() ?? 0,
        scoreB: (m['scoreB'] as num?)?.toInt() ?? 0,
        gameNumber: (m['gameNumber'] as num?)?.toInt() ?? 1,
        scorerName: m['scorerName']?.toString(),
      );
}

/// One umpire call from the scoreboard, e.g. a shuttle change or an injury.
class UmpireActionEvent {
  final DateTime at;

  /// shuttle, tube, referee, sanction, suspend, resume, injury, timeout, walkover.
  final String kind;
  final String text;

  const UmpireActionEvent({
    required this.at,
    required this.kind,
    required this.text,
  });

  static const majorKinds = {
    'injury',
    'sanction',
    'referee',
    'suspend',
    'walkover',
  };

  bool get isMajor => majorKinds.contains(kind);

  Map<String, dynamic> toJson() => {
        'at': at.toUtc().toIso8601String(),
        'kind': kind,
        'text': text,
      };

  factory UmpireActionEvent.fromJson(Map<String, dynamic> m) =>
      UmpireActionEvent(
        at: DateTime.tryParse(m['at']?.toString() ?? '') ??
            DateTime.now().toUtc(),
        kind: m['kind']?.toString() ?? '',
        text: m['text']?.toString() ?? '',
      );
}

/// Badminton match with classic scoring: points in the current game,
/// plus completed games as periods (e.g. 21-18, 19-21).
class LiveMatch {
  final String id;
  final String tournamentId;
  String teamA;
  String teamB;
  final String round;

  /// Planned start for the court timetable (editable by the organiser).
  DateTime startTime;

  /// Planned slot length in minutes for timetable end-time calculation.
  /// Kept separate from any court-wide average used when rescheduling others.
  int scheduleSlotMinutes;

  /// When true, automatic court rescheduling must not move this match.
  bool scheduleFixed;

  /// Court / hall label for multi-court venues (e.g. "Court 1").
  String court;

  /// Google Places venue name selected when the match was scheduled.
  String venue;

  /// Address / locality from the Places suggestion (secondary text).
  String venueDetails;

  /// Maps URL for the selected place (`query` + `query_place_id` when known).
  String? venueMapsUrl;

  /// Google Place ID, when the organizer picked a suggestion.
  String? venuePlaceId;

  LiveMatchStatus status;
  LeaderboardCategory category;
  int scoreA;
  int scoreB;
  List<(int, int)> periods;
  String periodLabel;

  /// Knockout: winner advances into this match id.
  String? knockoutNextMatchId;

  /// Knockout: which side the winner fills on the next match.
  bool knockoutWinnerToSideA;

  /// Created by the format engine (safe to replace on regenerate).
  bool autoGenerated;

  /// Sort bracket / fixture lists.
  int fixtureOrder;

  /// `group` or `knockout` stage (multistage events).
  MatchStage stage;

  /// Pool label: `A`, `B`, … (`null` for flat RR or knockout).
  String? groupId;

  /// Match length: 3 = best of 3 (first to 2 games), 5 = best of 5, etc.
  int bestOf;

  /// Rally points needed to win a set (default 21).
  int pointsToWin;

  /// When true, must win by 2 after [pointsToWin] until the deciding point.
  bool deuceEnabled;

  /// Absolute max score in a set (scores are clamped here).
  int deuceCap;

  /// At this score, a 1-point lead ends the set (BWF: 30).
  int deuceDecidingPoint;

  /// Created from the Friendly Match flow (not a tournament fixture).
  bool isFriendly;

  /// Wall-clock UTC when scoring actually started ([startMatch]).
  DateTime? playedStartedAt;

  /// Wall-clock UTC when the match finished.
  DateTime? playedEndedAt;

  /// Wall-clock UTC when the current set started.
  DateTime? currentSetStartedAt;

  /// Elapsed seconds for each completed set (aligned with [periods]).
  List<int> setDurationsSeconds;

  /// Assigned umpire from the tournament roster (`null` = not assigned).
  String? umpireId;

  /// Denormalized umpire display name for cards / scoreboards.
  String? umpireName;

  /// Doubles: player on side A who serves the current rally.
  String? servingPlayerA;

  /// Doubles: player on side B who receives the current rally.
  String? receivingPlayerB;

  /// Side that served first in game 1 (`true` = team A). Used to rebuild serve.
  bool serverSideAInitial;

  /// Opening server name (doubles or singles label); used with [serverSideAInitial].
  String? initialServerName;

  /// Opening receiver name (doubles); used with [serverSideAInitial].
  String? initialReceiverName;

  /// Live BWF serve: which side is serving right now.
  bool serverSideA;

  /// Doubles: which player of side A is on the right service court.
  String? sideARightPlayer;

  /// Doubles: which player of side B is on the right service court.
  String? sideBRightPlayer;

  /// Timestamped rally log for the umpire scoreboard (newest appended last).
  List<MatchPointEvent> pointLog;

  /// Shuttles used this match. BWF Law 13.4 — changed when damaged or flight is off.
  int shuttleNumber;

  /// Tube currently in use, counted within [tubesPerBox].
  int tubeNumber;

  /// How many tubes are in one box (shown as "Tube 3/4").
  int tubesPerBox;

  /// Shuttle the umpire is using, e.g. Yonex AS-50.
  String shuttleModel;

  /// Shuttle speed rating, e.g. 77.
  int shuttleSpeed;

  /// Umpire has suspended play. Scoring stays locked until resumed.
  bool playSuspended;

  /// Warnings and faults called this match.
  int sanctionCount;

  /// Latest sanction, e.g. "Warning · Player A".
  String lastSanction;

  /// Latest referee call, e.g. "Line dispute".
  String refereeAssist;

  /// Latest umpire call shown on the spectator screen. [noticeAt] changes on
  /// every call so the same action can be announced twice.
  String noticeKind;
  String noticeText;
  DateTime? noticeAt;

  /// When an injury timeout ends. Null once play resumes.
  DateTime? timeoutUntil;

  /// "Injury" or "Timeout".
  String timeoutLabel;

  /// Every umpire call this match, oldest first.
  List<UmpireActionEvent> actionLog;

  /// Cricket scoring state. Null for badminton fixtures.
  CricketMatchState? cricket;

  bool get isCricketMatch => cricket != null;

  LiveMatch({
    required this.id,
    required this.tournamentId,
    required this.teamA,
    required this.teamB,
    required this.round,
    required this.startTime,
    required this.status,
    this.category = LeaderboardCategory.mensSingles,
    this.cricket,
    this.scheduleSlotMinutes = 15,
    this.scheduleFixed = false,
    this.court = '',
    this.venue = '',
    this.venueDetails = '',
    this.venueMapsUrl,
    this.venuePlaceId,
    this.scoreA = 0,
    this.scoreB = 0,
    List<(int, int)>? periods,
    this.periodLabel = '',
    this.knockoutNextMatchId,
    this.knockoutWinnerToSideA = true,
    this.autoGenerated = false,
    this.fixtureOrder = 0,
    this.stage = MatchStage.group,
    this.groupId,
    this.bestOf = 3,
    this.pointsToWin = 21,
    this.deuceEnabled = true,
    this.deuceCap = 30,
    this.deuceDecidingPoint = 30,
    this.isFriendly = false,
    this.playedStartedAt,
    this.playedEndedAt,
    this.currentSetStartedAt,
    List<int>? setDurationsSeconds,
    this.umpireId,
    this.umpireName,
    this.servingPlayerA,
    this.receivingPlayerB,
    this.serverSideAInitial = true,
    this.initialServerName,
    this.initialReceiverName,
    this.serverSideA = true,
    this.sideARightPlayer,
    this.sideBRightPlayer,
    List<MatchPointEvent>? pointLog,
    this.shuttleNumber = 1,
    this.tubeNumber = 1,
    this.tubesPerBox = 4,
    this.shuttleModel = 'Yonex AS-50',
    this.shuttleSpeed = 77,
    this.playSuspended = false,
    this.sanctionCount = 0,
    this.lastSanction = '',
    this.refereeAssist = '',
    this.noticeKind = '',
    this.noticeText = '',
    this.noticeAt,
    this.timeoutUntil,
    this.timeoutLabel = '',
    List<UmpireActionEvent>? actionLog,
  })  : periods = periods ?? [],
        setDurationsSeconds = setDurationsSeconds ?? [],
        pointLog = pointLog ?? [],
        actionLog = actionLog ?? [];

  /// True when a side label is not a real player yet (knockout placeholder).
  static bool isPlaceholderSide(String name) {
    final n = name.trim();
    return n.isEmpty || n == 'TBD' || n == 'BYE';
  }

  /// Both sides have real entrants — required before starting play.
  bool get hasDecidedSides =>
      !isPlaceholderSide(teamA) && !isPlaceholderSide(teamB);

  /// Organizer may start scoring only when the fixture is set and upcoming.
  bool get canStartPlay =>
      status == LiveMatchStatus.upcoming && hasDecidedSides;

  bool get timeoutActive {
    final until = timeoutUntil;
    return until != null && until.isAfter(DateTime.now());
  }

  int get timeoutRemainingSeconds {
    final until = timeoutUntil;
    if (until == null) return 0;
    final seconds = until.difference(DateTime.now()).inSeconds;
    return seconds > 0 ? seconds : 0;
  }

  /// Planned end from [startTime] + [scheduleSlotMinutes] (start-inclusive).
  DateTime get plannedEndTime =>
      startTime.add(Duration(minutes: scheduleSlotMinutes.clamp(5, 180)));

  bool get hasVenue => venue.trim().isNotEmpty;

  /// Venue name, falling back to the parent tournament location.
  String venueName({String? tournamentLocation}) {
    if (hasVenue) return venue.trim();
    return tournamentLocation?.trim() ?? '';
  }

  String? resolvedMapsUrl({String? tournamentMapsUrl}) {
    if (venueMapsUrl != null && venueMapsUrl!.trim().isNotEmpty) {
      return venueMapsUrl;
    }
    return tournamentMapsUrl;
  }

  bool get hasUmpire =>
      umpireId != null &&
      umpireId!.isNotEmpty &&
      (umpireName?.trim().isNotEmpty ?? false);

  String get umpireDisplayLabel =>
      hasUmpire ? 'Umpire: ${umpireName!.trim()}' : 'Umpire Not Assigned';

  static final _pairSplit = RegExp(
    r'\s*/\s*|\s*&\s*|\s+\+\s+|\s+and\s+',
    caseSensitive: false,
  );

  /// Split a side label into names (`"A / B"`, `"A & B"`).
  static List<String> splitSideNames(String teamLabel) {
    final raw = teamLabel.trim();
    if (raw.isEmpty || raw == 'TBD' || raw == 'BYE') return const [];
    return raw
        .split(_pairSplit)
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
  }

  /// Player names on one doubles side (`"A / B"` → `["A", "B"]`).
  static List<String> doublesPlayersOnSide(String teamLabel) {
    final parts = splitSideNames(teamLabel);
    return parts.length >= 2 ? parts.take(2).toList() : const [];
  }

  /// Persist two doubles partners as one side label (fixtures / RTDB).
  static String joinDoublesSide(String player1, String player2) {
    final a = player1.trim();
    final b = player2.trim();
    if (a.isEmpty) return b;
    if (b.isEmpty) return a;
    return '$a / $b';
  }

  /// Names to show in lists: two partners, or the singles/side label.
  /// Strips legacy ` - ####` suffixes so UI always shows `First Last`.
  static List<String> displayNamesOnSide(String teamLabel) {
    final parts = splitSideNames(teamLabel)
        .map(PlayerLabel.bareName)
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
    if (parts.length >= 2) return parts.take(2).toList();
    if (parts.length == 1) return parts;
    final t = PlayerLabel.bareName(teamLabel);
    return t.isEmpty ? const [] : [t];
  }

  static bool sideContainsPlayer(String teamLabel, String playerName) {
    final needle = playerName.trim();
    if (needle.isEmpty) return false;
    if (PlayerLabel.matches(teamLabel, needle)) return true;
    return splitSideNames(teamLabel)
        .any((p) => PlayerLabel.matches(p, needle));
  }

  bool get isDoublesMatch =>
      category.isDoubles &&
      doublesPlayersOnSide(teamA).length >= 2 &&
      doublesPlayersOnSide(teamB).length >= 2;

  List<String> get sideAPlayers => doublesPlayersOnSide(teamA);
  List<String> get sideBPlayers => doublesPlayersOnSide(teamB);

  /// Games needed to win the match (best of 3 → 2, best of 5 → 3).
  int get gamesToWin => (bestOf + 1) ~/ 2;

  bool get isBestOfThree => bestOf == 3;

  /// Max rally point that can appear on the board for the current set.
  int get maxSetPoints => deuceEnabled
      ? (deuceCap > deuceDecidingPoint ? deuceCap : deuceDecidingPoint)
      : pointsToWin;

  String get scoringRulesLabel {
    final series =
        bestOf >= 3 ? 'Best of $bestOf · first to $gamesToWin' : 'Single set';
    if (!deuceEnabled) {
      return '$series · first to $pointsToWin';
    }
    final cap = deuceCap > deuceDecidingPoint ? deuceCap : deuceDecidingPoint;
    return '$series · $pointsToWin win by 2 (cap $cap)';
  }

  /// Total rally points scored across completed games.
  int rallyPointsForSideA() =>
      periods.fold(0, (sum, p) => sum + p.$1) +
      (status == LiveMatchStatus.finished ? 0 : scoreA);

  int rallyPointsForSideB() =>
      periods.fold(0, (sum, p) => sum + p.$2) +
      (status == LiveMatchStatus.finished ? 0 : scoreB);

  int get gamesA => periods.where((p) => p.$1 > p.$2).length;
  int get gamesB => periods.where((p) => p.$2 > p.$1).length;

  /// Set wins shown to spectators, including a finished game not yet closed.
  int get liveSetsA {
    var n = gamesA;
    if (status == LiveMatchStatus.live &&
        currentGameComplete &&
        scoreA > scoreB) {
      n++;
    }
    return n;
  }

  int get liveSetsB {
    var n = gamesB;
    if (status == LiveMatchStatus.live &&
        currentGameComplete &&
        scoreB > scoreA) {
      n++;
    }
    return n;
  }

  /// Each set's points, plus the current game while the match is live.
  List<(int, int)> get setScoresForDisplay {
    final out = List<(int, int)>.from(periods);
    if (status == LiveMatchStatus.live) {
      out.add((scoreA, scoreB));
    } else if (out.isEmpty && (scoreA > 0 || scoreB > 0)) {
      out.add((scoreA, scoreB));
    }
    return out;
  }

  /// `true` = side A won, `false` = side B, `null` = not finished / undecided.
  bool? get sideAWon {
    if (status != LiveMatchStatus.finished) return null;
    final need = gamesToWin;
    if (gamesA >= need) return true;
    if (gamesB >= need) return false;
    if (gamesA > gamesB) return true;
    if (gamesB > gamesA) return false;
    return null;
  }

  bool get matchWonByGames => gamesA >= gamesToWin || gamesB >= gamesToWin;

  /// If the current completed game were closed, would the match be over?
  bool get wouldWinMatchOnClose {
    if (!currentGameComplete) return false;
    final aWinsSet = scoreA > scoreB;
    final nextA = gamesA + (aWinsSet ? 1 : 0);
    final nextB = gamesB + (aWinsSet ? 0 : 1);
    return nextA >= gamesToWin || nextB >= gamesToWin;
  }

  /// Current set number (1-based), capped at [bestOf].
  int get currentSetNumber {
    if (status == LiveMatchStatus.finished) {
      return periods.isEmpty ? 1 : periods.length;
    }
    return (periods.length + 1).clamp(1, bestOf);
  }

  /// True when current game score is a completed set under this match's rules.
  bool get currentGameComplete => setWon(scoreA, scoreB);

  bool setWon(int a, int b) {
    final high = a > b ? a : b;
    final low = a > b ? b : a;
    if (high == low) return false;
    if (!deuceEnabled) {
      return high >= pointsToWin;
    }
    // Deciding point / cap: any lead ends the set.
    if (high >= deuceDecidingPoint) return true;
    // Reach points-to-win with a 2-point lead (classic deuce).
    if (high >= pointsToWin && high - low >= 2) return true;
    return false;
  }

  /// Legacy helper — BWF defaults (21 win-by-2, cap 30).
  static bool badmintonGameWon(int a, int b) {
    if (a == 30 || b == 30) {
      return (a == 30 && a > b) || (b == 30 && b > a);
    }
    if (a >= 21 && a - b >= 2) return true;
    if (b >= 21 && b - a >= 2) return true;
    return false;
  }
}
