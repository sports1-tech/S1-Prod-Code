import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../models/tournament_models.dart';
import '../models/community_models.dart';
import '../models/registration_kyc.dart';
import '../models/withdrawal_notice.dart';
import '../services/analytics_service.dart';
import '../services/auth_service.dart';
import '../services/live_backend.dart';
import '../sync/live_sync.dart';
import '../models/auto_schedule_config.dart';
import '../utils/auto_schedule_engine.dart';
import '../utils/bwf_bracket.dart';
import '../utils/bwf_serve.dart';
import '../utils/court_schedule_engine.dart';
import '../utils/entity_id.dart';
import '../utils/group_size_rules.dart';
import '../utils/leaderboard.dart';
import '../utils/scoring_sound.dart';
import '../utils/tournament_scheduler.dart';
import '../utils/tournament_standings.dart';
import '../utils/player_label.dart';
import '../utils/upi_payment.dart';
import '../utils/venue_text.dart';
import '../utils/tournament_rules_text.dart';
import '../utils/cricket_scoring.dart';

/// Outcome of a bulk CSV / Word participant import.
class OrganizerEntrantImportResult {
  final int added;
  final List<String> skipped;

  const OrganizerEntrantImportResult({
    required this.added,
    required this.skipped,
  });
}

/// Global reactive store.
///
/// Score taps update this store, publish a snapshot to browser localStorage
/// (instant same-browser sync), and push the changed entities to Realtime
/// Database so every other device — spectators included — sees the point.
class AppState extends ChangeNotifier {
  AppState._() {
    // Demo fixtures stay in local/offline mode only. Production reads shared
    // Firebase data so every phone sees the same tournaments and live scores.
    if (!AppConfig.useFirebase) {
      _seed();
    }
    final existing = LiveSync.read();
    if (existing != null) {
      _applySnapshot(existing, fromRemote: true);
    }
    repairDuplicateKnockoutBrackets(publish: true);
    ensurePlayerCodes(publish: true);
    ensureKnockoutStagesReady();
    if (!AppConfig.useFirebase) {
      _ensureDemoProfileHistory();
      _ensureDemoCommunityPosts();
      _ensureDemoLeaderboardData();
    }
    LiveSync.listen((json) {
      if (LiveBackend.instance.isReady) return;
      _applySnapshot(json, fromRemote: true);
    });
    // Poll as a backup — some Flutter web setups miss storage events.
    _poller = Stream.periodic(const Duration(milliseconds: 700)).listen((_) {
      if (LiveBackend.instance.isReady) return;
      final raw = LiveSync.read();
      if (raw == null || raw == _lastAppliedRaw) return;
      _applySnapshot(raw, fromRemote: true);
    });
  }

  static final AppState instance = AppState._();

  // Kept so the poll subscription is not garbage-collected.
  // ignore: unused_field
  StreamSubscription? _poller;

  /// Stops the local backup poll so widget tests are not left with a timer.
  @visibleForTesting
  void debugStopLocalPoll() {
    _poller?.cancel();
    _poller = null;
  }
  StreamSubscription? _authSub;
  final List<StreamSubscription> _backendSubs = [];
  String? _lastAppliedRaw;
  int _revision = 0;
  bool _applyingRemote = false;
  bool _publishQueued = false;

  /// Entity paths last confirmed on the backend (`tournaments/T123`). Local-only
  /// creates are kept until they appear here, so a stale snapshot cannot wipe
  /// a tournament the organizer just published.
  final Set<String> _remoteIds = {};

  /// Tournament ids restored from this browser's localStorage cache before the
  /// first backend answer. Ones the backend lacks were deleted elsewhere and
  /// must not be re-uploaded by an organizer tab.
  final Set<String> _cachedTournamentIds = {};

  /// Match ids whose completion already drove a court reschedule (idempotent).
  final Set<String> _courtRecalcDoneForMatch = {};

  /// Guards against double Generate clicks applying twice.
  bool _timetableGenerateInFlight = false;

  @visibleForTesting
  void debugResetCourtScheduleState() {
    _courtRecalcDoneForMatch.clear();
    _timetableGenerateInFlight = false;
  }

  /// Canonical JSON of what the backend already holds, keyed by path. Used to
  /// push only what actually changed instead of the whole world.
  final Map<String, String> _publishedJson = {};
  bool _backendEmpty = false;
  bool _seedPushed = false;
  bool _tournamentsHydrated = false;
  bool _matchesHydrated = false;

  /// False until the first Realtime Database snapshot arrives. The home hero
  /// used to render `0 0 0` during that window, and a signed-in tab could
  /// upload stale localStorage scores on top of live matches.
  int _stickyLiveCount = 0;
  int _stickyUpcomingCount = 0;
  int _stickyPastCount = 0;

  bool get liveFeedReady =>
      !AppConfig.useFirebase ||
      _tournamentsHydrated ||
      (authReady && !LiveBackend.instance.isReady);
  bool get liveScoresReady =>
      !AppConfig.useFirebase ||
      _matchesHydrated ||
      (authReady && !LiveBackend.instance.isReady);

  /// Last known public counts. A dropped snapshot must not flash `0 0 0`.
  int get displayLiveCount =>
      _stickyOr(byStatus(TournamentStatus.live).length, _stickyLiveCount);
  int get displayUpcomingCount => _stickyOr(
      byStatus(TournamentStatus.upcoming).length, _stickyUpcomingCount);
  int get displayPastCount =>
      _stickyOr(byStatus(TournamentStatus.completed).length, _stickyPastCount);

  int _stickyOr(int current, int sticky) {
    if (current > 0) return current;
    if (tournaments.isNotEmpty) return current;
    return sticky > 0 ? sticky : current;
  }

  void _rememberPublicCounts() {
    if (tournaments.isEmpty) return;
    _stickyLiveCount = byStatus(TournamentStatus.live).length;
    _stickyUpcomingCount = byStatus(TournamentStatus.upcoming).length;
    _stickyPastCount = byStatus(TournamentStatus.completed).length;
  }

  AppUser? currentUser;
  bool authReady = false;

  Future<AppUser?> Function()? _signInImpl;
  Future<void> Function()? _signOutImpl;
  Future<void> Function()? _authRetry;

  /// Completes as soon as sign-in is wired, which happens partway through
  /// startup. Waiting on this rather than on all of startup matters: the rest
  /// of it can take well over a minute, and awaiting the whole thing left the
  /// sign-in button spinning with no explanation.
  final Completer<void> _authWired = Completer<void>();

  /// Why sign-in is unavailable, if it is. Surfaced on the login screen so a
  /// failed startup says what went wrong instead of "Bad state".
  String? authError;

  /// Lets the login button re-run Firebase startup once before giving up —
  /// a slow network on first load used to disable sign-in permanently.
  void setAuthRetry(Future<void> Function() retry) => _authRetry = retry;

  /// Re-runs auth bootstrap from the login screen after a failed connection.
  Future<void> retryAuthBootstrap() async {
    final retry = _authRetry;
    if (retry == null) return;
    authReady = false;
    authError = null;
    notifyListeners();
    await retry();
  }

  void recordAuthError(String? message) {
    authError = message;
    notifyListeners();
  }

  void markAuthReady() {
    authReady = true;
    notifyListeners();
  }

  void setCurrentUser(AppUser? user) {
    currentUser = user;
    authReady = true;
    _syncRemote();
    notifyListeners();
  }

  /// Whether [currentUser] may host tournaments. `null` while the check runs.
  ///
  /// Enforced server-side by the `v1/organizers` rule in database.rules.json;
  /// this only decides which screen to show. Local test mode and the testing
  /// site allow everyone.
  bool? organizerAccess;
  String? _organizerCheckedFor;

  bool get canOrganize => organizerAccess == true;

  void _refreshOrganizerAccess() {
    final user = currentUser;
    if (user == null) {
      organizerAccess = null;
      _organizerCheckedFor = null;
      return;
    }
    if (_organizerCheckedFor == user.id) return;
    _organizerCheckedFor = user.id;
    if (!AppConfig.useFirebase || AppConfig.emailOnlySignIn) {
      organizerAccess = true;
      return;
    }
    organizerAccess = null;
    unawaited(
      LiveBackend.instance.isAuthorizedOrganizer(user.email).then((ok) {
        if (currentUser?.id != user.id) return;
        organizerAccess = ok;
        notifyListeners();
      }),
    );
  }

  /// Starts shared-data sync for every visitor.
  ///
  /// Reads are public so spectators see live scores without an account.
  /// Writes (and first-time seeding) still require a signed-in organizer.
  void _syncRemote() {
    _refreshOrganizerAccess();
    attachRemote();
    _maybeSeedRemote();
    _touchUser(freshLogin: false);
  }

  /// Writes this Google account into Realtime Database (`v1/users/{uid}`)
  /// and restores a phone number or uploaded photo saved earlier.
  void _touchUser({required bool freshLogin}) {
    final user = currentUser;
    if (user == null) return;
    unawaited(_hydrateProfile(user, freshLogin: freshLogin));
  }

  Future<void> _hydrateProfile(AppUser user, {required bool freshLogin}) async {
    await LiveBackend.instance.saveUser(user: user, incrementLogin: freshLogin);
    if (currentUser?.id != user.id) return;
    final saved = await LiveBackend.instance.readOwnProfile(user.id);
    if (currentUser?.id != user.id) return;
    final photo = saved.photoUrl != null && saved.photoUrl!.startsWith('data:')
        ? saved.photoUrl
        : currentUser!.photoUrl;
    final phone = saved.phone ?? currentUser!.phone;
    if (photo == currentUser!.photoUrl && phone == currentUser!.phone) return;
    currentUser = currentUser!.copyWith(photoUrl: photo, phone: phone);
    notifyListeners();
  }

  /// Saves a phone number and/or an uploaded profile photo for the signed-in user.
  Future<void> updateMyProfile({String? phone, String? photoUrl}) async {
    final user = currentUser;
    if (user == null) return;
    currentUser = user.copyWith(phone: phone, photoUrl: photoUrl);
    notifyListeners();
    await LiveBackend.instance.saveOwnProfile(
      userId: user.id,
      phone: phone,
      photoUrl: photoUrl,
    );
  }

  void _logUserAction(
    String type, {
    String? folder,
    String? childId,
    Map<String, Object?> extra = const {},
  }) {
    final user = currentUser;
    if (user == null) return;
    unawaited(
      LiveBackend.instance.logActivity(
        type: type,
        userId: user.id,
        extra: extra,
      ),
    );
    if (folder != null && childId != null) {
      unawaited(
        LiveBackend.instance.indexUserRecord(
          userId: user.id,
          folder: folder,
          childId: childId,
          data: extra,
        ),
      );
    }
  }

  /// Wire real Firebase auth after [Firebase.initializeApp] succeeds.
  Future<void> bootstrapAuth({
    required Stream<AppUser?> authStateChanges,
    required AppUser? Function() currentUser,
    required Future<AppUser?> Function() signIn,
    required Future<void> Function() signOut,
  }) async {
    _signInImpl = signIn;
    _signOutImpl = signOut;
    if (!_authWired.isCompleted) _authWired.complete();
    _authSub?.cancel();
    _authSub = authStateChanges.listen((user) {
      this.currentUser = user;
      _syncRemote();
      notifyListeners();
    });
    this.currentUser = currentUser();
    authReady = true;
    _syncRemote();
    notifyListeners();
  }

  /// Starts Google sign-in (Firebase popup / redirect, or local test user).
  /// Returns the user on success, or null when cancelled / redirecting.
  Future<AppUser?> signInWithGoogle() async {
    if (_signInImpl == null) {
      // Joins the in-flight attempt if there is one; starts a fresh one if the
      // first failed. Deliberately not awaited — we only need the wiring step.
      final retry = _authRetry;
      if (retry != null) {
        unawaited(
          retry().catchError((Object e) {
            debugPrint('sports1 auth: retry failed → $e');
          }),
        );
      }
      try {
        await _authWired.future.timeout(const Duration(seconds: 20));
      } on TimeoutException {
        throw StateError(
          authError ??
              'Still connecting to Firebase. Give it a moment and try again.',
        );
      }
    }

    final impl = _signInImpl;
    if (impl == null) {
      throw StateError(
        authError ??
            'Sign-in is unavailable because Firebase did not start. '
                'Check your connection and reload.',
      );
    }
    final user = await impl();
    if (user != null) {
      currentUser = user;
      _refreshOrganizerAccess();
      notifyListeners();
    }
    return user;
  }

  Future<void> signOut() async {
    final impl = _signOutImpl;
    if (impl != null) {
      await impl();
    }
    currentUser = null;
    _refreshOrganizerAccess();
    notifyListeners();
    if (AppConfig.emailOnlySignIn) {
      try {
        final guest = await AuthService.instance.signInAnonymously();
        if (guest != null) setCurrentUser(guest);
      } catch (e) {
        debugPrint('sports1 auth: guest sign-in after sign-out failed → $e');
      }
    }
  }

  final List<Tournament> tournaments = [];
  final List<Registration> registrations = [];
  final List<LiveMatch> matches = [];
  final List<CommunityPost> posts = [];
  final List<WithdrawalNotice> withdrawals = [];

  List<Tournament> get badmintonTournaments => tournaments
      .where((t) =>
          t.sport == Sport.badminton && t.status.isPublic && !t.isFriendly)
      .toList();

  /// Public browse list — live sports (badminton + cricket).
  List<Tournament> get publicTournaments => tournaments
      .where((t) => t.sport.available && t.status.isPublic && !t.isFriendly)
      .toList();

  List<Tournament> byStatus(TournamentStatus status) =>
      publicTournaments.where((t) => t.status == status).toList();

  final List<CricketTeam> cricketTeams = [];

  List<CricketTeam> cricketTeamsFor(String tournamentId) =>
      cricketTeams.where((t) => t.tournamentId == tournamentId).toList();

  List<CricketTeam> cricketTeamsForCategory(
    String tournamentId,
    CricketCategory category,
  ) =>
      cricketTeamsFor(tournamentId)
          .where((t) => t.category == category && !t.onWaitlist)
          .toList();

  Tournament? tournamentById(String id) {
    final wanted = normalizeEntityId(id);
    if (wanted.isEmpty) return null;
    for (final t in tournaments) {
      if (normalizeEntityId(t.id) == wanted) return t;
    }
    return null;
  }

  TournamentUmpire? umpireById(String tournamentId, String umpireId) {
    final t = tournamentById(tournamentId);
    if (t == null) return null;
    final wanted = normalizeEntityId(umpireId);
    if (wanted.isEmpty) return null;
    for (final u in t.umpires) {
      if (normalizeEntityId(u.id) == wanted) return u;
    }
    return null;
  }

  /// Resolves a tournament from a share URL: wait for the live feed, then
  /// fetch that id directly so a recipient is not stuck on "not found".
  Future<Tournament?> ensureTournament(String rawId) async {
    final id = normalizeEntityId(rawId);
    if (id.isEmpty) return null;
    final existing = tournamentById(id);
    if (existing != null) return existing;

    final deadline = DateTime.now().add(const Duration(seconds: 12));
    while (DateTime.now().isBefore(deadline)) {
      final found = tournamentById(id);
      if (found != null) return found;
      if (liveFeedReady && LiveBackend.instance.isReady) break;
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }

    final again = tournamentById(id);
    if (again != null) return again;

    final remote = await LiveBackend.instance.fetchEntity('tournaments/$id');
    if (remote == null) return tournamentById(id);
    if ((remote['id']?.toString() ?? '').trim().isEmpty) {
      remote['id'] = id;
    }
    try {
      final decoded = _decodeTournament(remote);
      if (decoded.id.isEmpty) return tournamentById(id);
      if (tournamentById(decoded.id) == null) {
        tournaments.add(decoded);
        notifyListeners();
      }
      return tournamentById(decoded.id) ?? decoded;
    } catch (e) {
      debugPrint('sports1 live: share-link tournament $id failed → $e');
      return tournamentById(id);
    }
  }

  List<Tournament> organizedBy(String userId) => tournaments
      .where((t) => t.organizerId == userId && !t.isFriendly)
      .toList();

  List<Registration> registrationsFor(String tournamentId) =>
      registrations.where((r) => r.tournamentId == tournamentId).toList();

  Registration? registrationFor(
    String tournamentId,
    String userId, {
    LeaderboardCategory? category,
  }) {
    for (final r in registrations) {
      if (r.tournamentId != tournamentId || r.userId != userId) continue;
      if (category != null && r.category != category) continue;
      return r;
    }
    return null;
  }

  List<Registration> confirmedRegistrationsForCategory(
    String tournamentId,
    LeaderboardCategory category,
  ) =>
      registrationsFor(tournamentId)
          .where((r) => r.isConfirmed && r.category == category)
          .toList();

  bool isRegisteredInCategory(
    String tournamentId,
    String userId,
    LeaderboardCategory category,
  ) =>
      registrations.any(
        (r) =>
            r.tournamentId == tournamentId &&
            r.userId == userId &&
            r.category == category,
      );

  List<Registration> slotHoldersForCategory(
    String tournamentId,
    LeaderboardCategory category,
  ) =>
      registrationsFor(tournamentId)
          .where((r) => r.holdsCategorySlot && r.category == category)
          .toList();

  List<Registration> waitlistForCategory(
    String tournamentId,
    LeaderboardCategory category,
  ) {
    final list = registrationsFor(tournamentId)
        .where((r) => r.onWaitlist && r.category == category)
        .toList();
    list.sort((a, b) => a.registeredAt.compareTo(b.registeredAt));
    return list;
  }

  List<Registration> waitlistForOrganizer(String organizerId) {
    final mine = organizedBy(organizerId).map((t) => t.id).toSet();
    final out = [
      for (final r in registrations)
        if (r.onWaitlist && mine.contains(r.tournamentId)) r,
    ];
    out.sort((a, b) => b.registeredAt.compareTo(a.registeredAt));
    return out;
  }

  int categorySlotsLeft(String tournamentId, LeaderboardCategory category) {
    final t = tournamentById(tournamentId);
    if (t == null || !t.categories.contains(category)) return 0;
    final used = slotHoldersForCategory(tournamentId, category).length;
    return (t.maxParticipants - used).clamp(0, t.maxParticipants);
  }

  bool hasCategorySlot(String tournamentId, LeaderboardCategory category) =>
      _hasCategorySlot(tournamentId, category);

  bool _hasCategorySlot(String tournamentId, LeaderboardCategory category) {
    final t = tournamentById(tournamentId);
    if (t == null || !t.categories.contains(category)) return false;
    return slotHoldersForCategory(tournamentId, category).length <
        t.maxParticipants;
  }

  List<LiveMatch> matchesForCategory(
    String tournamentId,
    LeaderboardCategory category,
  ) =>
      matchesFor(tournamentId).where((m) => m.category == category).toList();

  int confirmedRegistrationsFor(String tournamentId) =>
      registrationsFor(tournamentId).where((r) => r.isConfirmed).length;

  List<Registration> pendingRegistrationsFor(String tournamentId) =>
      registrationsFor(tournamentId)
          .where((r) => r.paymentStatus == PaymentStatus.pending)
          .toList();

  /// Registrations sharing the same UTR (case-insensitive), optionally scoped.
  List<Registration> registrationsWithUtr(
    String utr, {
    String? excludeTournamentId,
    String? excludeUserId,
  }) {
    final normalized = utr.trim().toLowerCase();
    if (normalized.length < 6) return const [];
    return registrations.where((r) {
      if (excludeTournamentId != null &&
          excludeUserId != null &&
          r.tournamentId == excludeTournamentId &&
          r.userId == excludeUserId) {
        return false;
      }
      final u = r.paymentUtr?.trim().toLowerCase();
      return u != null && u == normalized;
    }).toList();
  }

  bool isDuplicateUtr(
    String utr, {
    String? excludeTournamentId,
    String? excludeUserId,
  }) =>
      registrationsWithUtr(
        utr,
        excludeTournamentId: excludeTournamentId,
        excludeUserId: excludeUserId,
      ).isNotEmpty;

  /// Next 1-based slot for unique UPI amount (1st registrant → .1, 2nd → .3, …).
  int nextPaymentSlotIndex(String tournamentId) =>
      registrationsFor(tournamentId).length + 1;

  /// Preview unique pay-in amount before the registration is saved.
  int previewExpectedAmountPaise({
    required String tournamentId,
    LeaderboardCategory? category,
  }) {
    final t = tournamentById(tournamentId);
    final fee =
        t == null ? 0 : (category == null ? t.entryFee : t.feeFor(category));
    if (t == null || fee <= 0) return 0;
    final used = registrationsFor(tournamentId)
        .where((r) => r.expectedAmountPaise > 0)
        .map((r) => r.expectedAmountPaise);
    return computeExpectedAmountPaise(
      entryFeeRupee: fee,
      playerSlotIndex: nextPaymentSlotIndex(tournamentId),
      usedPaiseAmounts: used,
    );
  }

  String previewPaymentReference({
    required String tournamentId,
    required String userId,
    required String playerName,
  }) =>
      buildPaymentReference(
        tournamentId: tournamentId,
        userId: userId,
        playerName: playerName,
      );

  /// Offline payment totals for organizer dashboard.
  ({int confirmedPaise, int pendingPaise, int confirmedCount, int pendingCount})
      paymentSummaryFor(String tournamentId) {
    final t = tournamentById(tournamentId);
    if (t == null) {
      return (
        confirmedPaise: 0,
        pendingPaise: 0,
        confirmedCount: 0,
        pendingCount: 0,
      );
    }
    var confirmedPaise = 0;
    var pendingPaise = 0;
    var confirmedCount = 0;
    var pendingCount = 0;
    for (final r in registrationsFor(tournamentId)) {
      if (r.paymentStatus == PaymentStatus.paid) {
        confirmedCount++;
        confirmedPaise += r.displayPaidPaise;
      } else if (r.paymentStatus == PaymentStatus.pending) {
        pendingCount++;
        pendingPaise += r.displayExpectedPaise(t.feeFor(r.category));
      }
    }
    return (
      confirmedPaise: confirmedPaise,
      pendingPaise: pendingPaise,
      confirmedCount: confirmedCount,
      pendingCount: pendingCount,
    );
  }

  bool isRegistered(String tournamentId, String userId) => registrations
      .any((r) => r.tournamentId == tournamentId && r.userId == userId);

  bool isConfirmedRegistered(String tournamentId, String userId) {
    final r = registrationFor(tournamentId, userId);
    return r != null && r.isConfirmed;
  }

  bool _hasRegistrationSlot(String tournamentId) =>
      confirmedRegistrationsFor(tournamentId) <
      (tournamentById(tournamentId)?.maxParticipants ?? 0);

  /// Returns null when the signed-in user is not an authorized organizer.
  String? createTournament({
    required String name,
    required Sport sport,
    required String location,
    String? mapsUrl,
    required DateTime start,
    required DateTime end,
    required TournamentFormat format,
    required int maxParticipants,
    int minParticipants = 2,
    required int entryFee,
    Map<String, int>? categoryFees,
    required String description,
    String rules = '',
    String? organizerName,
    String hostUpiId = '',
    String? hostPaymentQrDataUrl,
    String? bannerImageUrl,
    List<String> venueImageUrls = const [],
    List<LeaderboardCategory>? categories,
    int roundRobinLegs = 1,
    int groupSize = 0,
    int advancePerGroup = 2,
    int bestOf = 3,
    int pointsToWin = 21,
    bool deuceEnabled = true,
    int deuceCap = 30,
    int courtCount = 1,
    DateTime? registrationOpens,
    DateTime? registrationCloses,
    DateTime? withdrawalDeadline,
    bool allowPlayerWithdrawal = true,
    bool waitlistEnabled = true,
    TournamentStatus status = TournamentStatus.draft,
    DrawMode drawMode = DrawMode.random,
    OrganizerPayout payout = const OrganizerPayout(
      accountHolderName: '',
      ifsc: '',
      accountLast4: '',
    ),
    CricketTournamentConfig? cricket,
  }) {
    assert(sport.available, 'Only available sports can be hosted');
    final user = currentUser;
    if (user == null || !canOrganize) return null;
    final id = _newId('T');
    final resolvedCategories = sport == Sport.cricket
        ? (categories ?? <LeaderboardCategory>[])
        : (categories ??
            List<LeaderboardCategory>.from(LeaderboardCategory.classicOpen));
    tournaments.insert(
      0,
      Tournament(
        id: id,
        name: name,
        sport: sport,
        location: location,
        mapsUrl: mapsUrl,
        start: start,
        end: end,
        format: format,
        maxParticipants: maxParticipants,
        minParticipants: minParticipants.clamp(2, maxParticipants),
        entryFee: entryFee,
        categoryFees: categoryFees ?? const {},
        description: description,
        rules: organiserRulesText(rules),
        organizerId: user.id,
        organizerName: (organizerName ?? '').trim().isEmpty
            ? user.name
            : organizerName!.trim(),
        status: status,
        registrationOpens: registrationOpens,
        registrationCloses: registrationCloses,
        withdrawalDeadline: withdrawalDeadline,
        allowPlayerWithdrawal: allowPlayerWithdrawal,
        waitlistEnabled: waitlistEnabled,
        hostUpiId: hostUpiId.trim(),
        hostPaymentQrDataUrl: hostPaymentQrDataUrl,
        bannerImageUrl: bannerImageUrl,
        venueImageUrls: venueImageUrls,
        payout: payout,
        categories: resolvedCategories,
        roundRobinLegs: roundRobinLegs.clamp(1, 2),
        groupSize: groupSize,
        advancePerGroup: advancePerGroup.clamp(1, 8),
        bestOf: bestOf.clamp(1, 7),
        pointsToWin: pointsToWin.clamp(1, 99),
        deuceEnabled: deuceEnabled,
        deuceCap: deuceCap.clamp(1, 99),
        courtCount: courtCount.clamp(1, 12),
        drawMode: drawMode,
        cricket: sport == Sport.cricket
            ? (cricket ?? CricketTournamentConfig())
            : null,
      ),
    );
    notifyListeners();
    _publish();
    _logUserAction(
      'tournament_create',
      folder: 'tournaments',
      childId: id,
      extra: {
        'tournamentId': id,
        'name': name,
        'sport': sport.name,
        'status': status.name,
      },
    );
    return id;
  }

  static const _demoPlayerNames = [
    'Aarav Shah',
    'Rohan Mehta',
    'Kabir Rao',
    'Vihaan Patel',
    'Advait Nair',
    'Ishaan Kapoor',
    'Arjun Desai',
    'Dev Malhotra',
    'Yash Kulkarni',
    'Neil Joshi',
    'Samar Iyer',
    'Kunal Bansal',
    'Reyansh Gupta',
    'Aditya Menon',
    'Krish Sharma',
    'Harsh Vora',
  ];

  /// Test event with Men's Singles, sample players, and 2 umpires.
  ///
  /// [format] chooses knockout / league / round robin / groups+knockout.
  String? createDemoTournament({
    TournamentFormat format = TournamentFormat.knockout,
  }) {
    if (currentUser == null || !canOrganize) return null;
    final n = organizedBy(currentUser!.id)
            .where((t) => t.name.toLowerCase().startsWith('demo'))
            .length +
        1;
    final now = DateTime.now();
    const category = LeaderboardCategory.mensSingles;

    final playerCount = switch (format) {
      TournamentFormat.knockout || TournamentFormat.multistage => 16,
      TournamentFormat.league || TournamentFormat.roundRobin => 8,
    };
    final names = _demoPlayerNames.take(playerCount).toList();
    final groupSize = format == TournamentFormat.multistage ? 4 : 0;
    final advancePerGroup = format == TournamentFormat.multistage ? 2 : 2;

    final id = createTournament(
      name: 'Demo · ${format.label} $n',
      sport: Sport.badminton,
      location: 'Demo venue',
      start: now,
      end: now.add(const Duration(days: 1)),
      format: format,
      maxParticipants: playerCount,
      minParticipants: 2,
      entryFee: 0,
      description:
          'Test event — ${format.label}, Men\'s Singles, $playerCount players. '
          'Open Manage to generate fixtures and try scoring.',
      categories: const [category],
      groupSize: groupSize,
      advancePerGroup: advancePerGroup,
      courtCount: 2,
      status: TournamentStatus.upcoming,
      registrationOpens: now.subtract(const Duration(hours: 1)),
      registrationCloses: now.add(const Duration(days: 1)),
      drawMode: DrawMode.random,
      bestOf: 3,
      pointsToWin: 21,
      deuceEnabled: true,
      deuceCap: 30,
    );
    if (id == null) return null;
    for (final name in names) {
      _addOrganizerEntrantInternal(
        tournamentId: id,
        playerName: name,
        category: category,
      );
    }
    addTournamentUmpire(id, 'Demo umpire A');
    addTournamentUmpire(id, 'Demo umpire B');
    notifyListeners();
    _publish();
    return id;
  }

  /// Publishes a draft so players can find and register.
  void publishTournament(String id) {
    final t = tournamentById(id);
    if (t == null || t.status != TournamentStatus.draft) return;
    t.status = TournamentStatus.upcoming;
    notifyListeners();
    _publish();
  }

  /// Permanently removes a tournament the signed-in organizer hosts, plus its
  /// matches, registrations, cricket teams and withdrawal notices.
  /// Returns null on success, or an error message.
  Future<String?> deleteTournament(String tournamentId) async {
    final user = currentUser;
    final t = tournamentById(tournamentId);
    if (user == null) return 'Sign in to delete a tournament.';
    if (t == null) return 'Tournament not found.';
    if (t.organizerId != user.id) {
      return 'Only the organizer who created this tournament can delete it.';
    }
    if (!canOrganize) {
      return 'Organizer access is required to delete tournaments.';
    }

    final remote = <String, Object?>{};

    // Related rows first while the tournament node still exists (rules check
    // organizerId on v1/tournaments/{id}).
    for (final w in withdrawals.where((w) => w.tournamentId == tournamentId)) {
      remote['withdrawalNotices/${w.id}'] = null;
    }
    for (final m in matches.where((m) => m.tournamentId == tournamentId)) {
      final path = 'matches/${m.id}';
      _publishedJson.remove(path);
      _remoteIds.remove(path);
      remote[path] = null;
      remote['matchAlerts/${m.id}'] = null;
    }
    for (final r
        in registrations.where((r) => r.tournamentId == tournamentId)) {
      final key = _registrationKey(r);
      final path = 'registrations/$key';
      _publishedJson.remove(path);
      _remoteIds.remove(path);
      remote[path] = null;
      if (!r.userId.startsWith('organizer-entry-')) {
        remote['users/${r.userId}/registrations/$key'] = null;
      }
    }
    for (final ct
        in cricketTeams.where((c) => c.tournamentId == tournamentId)) {
      final path = 'cricketTeams/${ct.id}';
      _publishedJson.remove(path);
      _remoteIds.remove(path);
      remote[path] = null;
    }
    remote['announcements/$tournamentId'] = null;
    remote['attendanceAbsences/$tournamentId'] = null;
    remote['hostThreads/$tournamentId'] = null;
    remote['organizerInbox/${user.id}/$tournamentId'] = null;

    final tPath = 'tournaments/$tournamentId';
    _publishedJson.remove(tPath);
    _remoteIds.remove(tPath);
    remote[tPath] = null;

    withdrawals.removeWhere((w) => w.tournamentId == tournamentId);
    matches.removeWhere((m) => m.tournamentId == tournamentId);
    registrations.removeWhere((r) => r.tournamentId == tournamentId);
    cricketTeams.removeWhere((c) => c.tournamentId == tournamentId);
    tournaments.removeWhere((e) => e.id == tournamentId);
    _cachedTournamentIds.remove(tournamentId);
    _cacheLocalSnapshot();
    notifyListeners();

    if (LiveBackend.instance.isReady) {
      try {
        await LiveBackend.instance.update(remote);
      } catch (e) {
        debugPrint('sports1 live: delete tournament failed → $e');
        return 'Could not delete from the server. Try again.';
      }
    }

    unawaited(
      LiveBackend.instance.logActivity(
        type: 'tournament_delete',
        userId: user.id,
        extra: {
          'tournamentId': tournamentId,
          'name': t.name,
        },
      ),
    );
    unawaited(
      AnalyticsService.instance.logEvent('tournament_delete', {
        'tournament_id': tournamentId,
      }),
    );
    return null;
  }

  /// Saves edits to a tournament that is already live on the public site.
  String? updatePublishedTournament({
    required String tournamentId,
    required String name,
    required String location,
    String? mapsUrl,
    required DateTime start,
    required DateTime end,
    required TournamentFormat format,
    required int maxParticipants,
    required int entryFee,
    required Map<String, int> categoryFees,
    required String description,
    required String rules,
    required String organizerName,
    required List<LeaderboardCategory> categories,
    String? bannerImageUrl,
    List<String> venueImageUrls = const [],
    DateTime? registrationCloses,
    DateTime? withdrawalDeadline,
    bool clearWithdrawalDeadline = false,
    bool? allowPlayerWithdrawal,
    bool? waitlistEnabled,
    int? courtCount,
  }) {
    final user = currentUser;
    final t = tournamentById(tournamentId);
    if (user == null || t == null) return 'Tournament not found';
    if (t.organizerId != user.id) {
      return 'Only the organizer can edit this tournament';
    }
    if (t.status == TournamentStatus.completed) {
      return 'Completed tournaments cannot be edited';
    }

    final trimmedName = name.trim();
    if (trimmedName.isEmpty) return 'Tournament name is required';
    if (categories.isEmpty) return 'Add at least one category';

    final venue = normalizeVenueName(location);
    if (venue.isEmpty) return 'Venue is required';
    if (isOutsideIndiaVenueText(location)) {
      return 'Use a venue in India';
    }

    var eventStart = DateTime(start.year, start.month, start.day);
    var eventEnd = DateTime(end.year, end.month, end.day);
    if (eventEnd.isBefore(eventStart)) {
      return 'End date cannot be before start date';
    }

    // Do not drop a category that still has confirmed entries.
    for (final existing in t.categories) {
      if (categories.contains(existing)) continue;
      final kept = confirmedRegistrationsForCategory(tournamentId, existing);
      if (kept.isNotEmpty) {
        return 'Keep ${existing.label} — ${kept.length} player'
            '${kept.length == 1 ? '' : 's'} already registered';
      }
    }

    final hasMatches = matches.any((m) => m.tournamentId == tournamentId);
    if (hasMatches && format != t.format) {
      return 'Format is locked after fixtures are generated';
    }

    final max = maxParticipants.clamp(2, 4096);
    final confirmed = confirmedRegistrationsFor(tournamentId);
    if (max < confirmed) {
      return 'Max entries cannot be below $confirmed confirmed player'
          '${confirmed == 1 ? '' : 's'}';
    }

    t.name = trimmedName;
    t.location = venue;
    t.mapsUrl =
        (mapsUrl == null || mapsUrl.trim().isEmpty) ? null : mapsUrl.trim();
    t.start = eventStart;
    t.end = eventEnd;
    if (!hasMatches) t.format = format;
    t.maxParticipants = max;
    t.minParticipants = t.minParticipants.clamp(2, max);
    t.entryFee = entryFee.clamp(0, 100000);
    t.categoryFees = Map<String, int>.from(categoryFees);
    t.description = description.trim();
    t.rules = organiserRulesText(rules);
    t.organizerName = organizerName.trim().isEmpty
        ? user.name
        : organizerName.trim();
    t.categories = List<LeaderboardCategory>.from(categories);
    t.bannerImageUrl =
        (bannerImageUrl == null || bannerImageUrl.trim().isEmpty)
            ? null
            : bannerImageUrl.trim();
    t.venueImageUrls = List<String>.from(venueImageUrls);
    if (registrationCloses != null) {
      t.registrationCloses = registrationCloses;
    }
    if (clearWithdrawalDeadline) {
      t.withdrawalDeadline = null;
      t.allowPlayerWithdrawal = false;
    } else if (withdrawalDeadline != null) {
      t.withdrawalDeadline = withdrawalDeadline.isAfter(eventStart)
          ? eventStart
          : withdrawalDeadline;
      t.allowPlayerWithdrawal = true;
    } else if (allowPlayerWithdrawal != null) {
      t.allowPlayerWithdrawal = allowPlayerWithdrawal;
    }
    if (waitlistEnabled != null) {
      t.waitlistEnabled = waitlistEnabled;
    }
    if (courtCount != null) {
      t.courtCount = courtCount.clamp(1, 12);
      final labels = t.courtLabels.toSet();
      for (final m in matches) {
        if (m.tournamentId != tournamentId) continue;
        final court = m.court.trim();
        if (court.isEmpty || labels.contains(court)) continue;
        if (m.status == LiveMatchStatus.upcoming) m.court = '';
      }
      for (final u in t.umpires) {
        final assigned = u.assignedCourt.trim();
        if (assigned.isNotEmpty && !labels.contains(assigned)) {
          u.assignedCourt = '';
        }
      }
    }

    // Drop schedule rows for removed categories.
    t.categorySchedule.removeWhere((s) => !t.categories.contains(s.category));

    // Keep registration window inside the new event range.
    final opens = t.registrationOpens;
    final closes = t.registrationCloses;
    if (opens != null && opens.isAfter(eventStart)) {
      t.registrationOpens = eventStart;
    }
    if (closes != null && closes.isAfter(eventEnd)) {
      t.registrationCloses = eventEnd;
    }

    notifyListeners();
    _publish();
    return null;
  }

  /// Updates tournament scoring defaults. Upcoming matches inherit the new
  /// rules; live / finished matches keep the system they started with.
  void updateTournamentScoring({
    required String tournamentId,
    required int bestOf,
    required int pointsToWin,
    required bool deuceEnabled,
    required int deuceCap,
  }) {
    final t = tournamentById(tournamentId);
    if (t == null) return;
    t.bestOf = bestOf.clamp(1, 7);
    t.pointsToWin = pointsToWin.clamp(1, 99);
    t.deuceEnabled = deuceEnabled;
    t.deuceCap = deuceCap.clamp(1, 99);
    final cap = t.resolvedDeuceCap;
    t.deuceCap = cap;
    for (final m in matches) {
      if (m.tournamentId != tournamentId) continue;
      if (m.status != LiveMatchStatus.upcoming) continue;
      if (m.periods.isNotEmpty) continue;
      m.bestOf = t.bestOf;
      m.pointsToWin = t.pointsToWin;
      m.deuceEnabled = t.deuceEnabled;
      m.deuceCap = cap;
      m.deuceDecidingPoint = cap;
    }
    notifyListeners();
    _publish();
  }

  /// Update the public rules and regulations text.
  String? updateTournamentRules(String tournamentId, String rules) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    t.rules = organiserRulesText(rules);
    notifyListeners();
    _publish();
    return null;
  }

  /// Update event venue and start/end dates after create.
  String? updateTournamentDetails({
    required String tournamentId,
    required String location,
    String? mapsUrl,
    required DateTime start,
    required DateTime end,
  }) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    final venue = normalizeVenueName(location);
    if (venue.isEmpty) return 'Venue is required';
    if (isOutsideIndiaVenueText(location)) {
      return 'Use a venue in India';
    }

    var eventStart = DateTime(start.year, start.month, start.day);
    var eventEnd = DateTime(end.year, end.month, end.day);
    if (eventEnd.isBefore(eventStart)) {
      return 'End date cannot be before start date';
    }

    t.location = venue;
    t.mapsUrl =
        (mapsUrl == null || mapsUrl.trim().isEmpty) ? null : mapsUrl.trim();
    t.start = eventStart;
    t.end = eventEnd;

    // Keep registration window inside the new event range when set.
    final opens = t.registrationOpens;
    final closes = t.registrationCloses;
    if (opens != null && opens.isAfter(eventStart)) {
      t.registrationOpens = eventStart;
    }
    if (closes != null && closes.isAfter(eventStart)) {
      t.registrationCloses = eventStart;
    }
    if (closes != null && closes.isAfter(eventEnd)) {
      t.registrationCloses = eventEnd;
    }

    // Clamp category play slots into the new event window.
    for (var i = 0; i < t.categorySchedule.length; i++) {
      final slot = t.categorySchedule[i];
      final day = DateTime(
        slot.startsAt.year,
        slot.startsAt.month,
        slot.startsAt.day,
      );
      if (day.isBefore(eventStart) || day.isAfter(eventEnd)) {
        t.categorySchedule[i] = CategoryScheduleEntry(
          category: slot.category,
          startsAt: DateTime(
            eventStart.year,
            eventStart.month,
            eventStart.day,
            slot.startsAt.hour,
            slot.startsAt.minute,
          ),
          note: slot.note,
        );
      }
    }

    notifyListeners();
    _publish();
    return null;
  }

  /// Set or clear the play day / time shown to participants for one category.
  String? setCategorySchedule({
    required String tournamentId,
    required LeaderboardCategory category,
    DateTime? startsAt,
    String? note,
  }) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    final previous = t.scheduleFor(category);
    t.categorySchedule.removeWhere((s) => s.category == category);
    if (startsAt != null) {
      t.categorySchedule.add(
        CategoryScheduleEntry(
          category: category,
          startsAt: startsAt,
          note: (note ?? previous?.note ?? '').trim(),
        ),
      );
    }
    notifyListeners();
    _publish();
    return null;
  }

  /// Random vs seeded draw. Blocked while auto fixtures exist for any category.
  String? setTournamentDrawMode(String tournamentId, DrawMode mode) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    if (matches.any((m) => m.tournamentId == tournamentId && m.autoGenerated)) {
      return 'Reset / regenerate fixtures before changing draw mode';
    }
    if (t.drawMode == mode) return null;
    t.drawMode = mode;
    notifyListeners();
    _publish();
    return null;
  }

  /// Stars shown on Draws & Fixtures. An empty set shows every category chip.
  /// Returns false when the tournament is not loaded.
  bool setFixtureStarredCategories(
    String tournamentId,
    Set<LeaderboardCategory> starred,
  ) {
    final t = tournamentById(tournamentId);
    if (t == null) return false;
    final next = [
      for (final c in t.categories)
        if (starred.contains(c)) c,
    ];
    if (next.length == t.fixtureStarredCategories.length) {
      var same = true;
      for (var i = 0; i < next.length; i++) {
        if (next[i] != t.fixtureStarredCategories[i]) {
          same = false;
          break;
        }
      }
      if (same) return true;
    }
    t.fixtureStarredCategories
      ..clear()
      ..addAll(next);
    notifyListeners();
    _publish();
    return true;
  }

  /// True when seeding edits are locked for a category (fixtures already drawn).
  bool isSeedingLocked(String tournamentId, LeaderboardCategory category) {
    final t = tournamentById(tournamentId);
    if (t == null) return false;
    final cat = matchesForCategory(tournamentId, category);
    if (t.format == TournamentFormat.knockout) {
      return cat.any((m) => m.autoGenerated);
    }
    if (t.format == TournamentFormat.multistage) {
      // Group draw locks seeds for that category; KO uses group standings.
      return cat.any((m) => m.autoGenerated && m.stage == MatchStage.group);
    }
    return cat.any((m) => m.autoGenerated);
  }

  /// Assign or clear a seed (1-based). Same seed cannot be used twice.
  String? setRegistrationSeed({
    required String tournamentId,
    required String userId,
    required LeaderboardCategory category,
    int? seed,
  }) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    if (isSeedingLocked(tournamentId, category)) {
      return 'Seeding is locked — regenerate the bracket / fixtures to edit seeds';
    }
    Registration? target;
    for (final r in registrations) {
      if (r.tournamentId == tournamentId &&
          r.userId == userId &&
          r.category == category) {
        target = r;
        break;
      }
    }
    if (target == null) return 'Entrant not found';
    if (!target.isConfirmed) {
      return 'Only confirmed entrants can be seeded';
    }
    if (seed != null) {
      if (seed < 1) return 'Seed must be 1 or higher';
      final entrantCount =
          confirmedRegistrationsForCategory(tournamentId, category).length;
      if (seed > entrantCount) {
        return 'Seed $seed is higher than the number of entrants ($entrantCount)';
      }
      for (final r
          in confirmedRegistrationsForCategory(tournamentId, category)) {
        if (r.userId == userId && r.category == category) continue;
        if (r.seed == seed) {
          return 'Seed $seed is already assigned to ${r.displayName}';
        }
      }
    }
    target.seed = seed;
    notifyListeners();
    _publish();
    return null;
  }

  /// Clear all seeds for a category (when unlocked).
  String? clearCategorySeeds(
    String tournamentId,
    LeaderboardCategory category,
  ) {
    if (isSeedingLocked(tournamentId, category)) {
      return 'Seeding is locked — regenerate fixtures to clear seeds';
    }
    var changed = false;
    for (final r in registrations) {
      if (r.tournamentId == tournamentId &&
          r.category == category &&
          r.seed != null) {
        r.seed = null;
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
      _publish();
    }
    return null;
  }

  void setTournamentStatus(String id, TournamentStatus status) {
    final t = tournamentById(id);
    if (t == null) return;
    t.status = status;
    if (status == TournamentStatus.completed) {
      for (final m in matchesFor(id)) {
        if (m.status == LiveMatchStatus.live) {
          m.status = LiveMatchStatus.finished;
          m.periodLabel = 'Match over';
        }
      }
    }
    notifyListeners();
    _publish();
  }

  void updateTournamentHostUpi(String id, String hostUpiId) {
    updateTournamentPaymentDetails(id, hostUpiId: hostUpiId);
  }

  /// Updates UPI ID and/or payment QR barcode for a paid tournament.
  void updateTournamentPaymentDetails(
    String id, {
    String? hostUpiId,
    String? hostPaymentQrDataUrl,
    bool clearPaymentQr = false,
  }) {
    final t = tournamentById(id);
    if (t == null) return;
    if (hostUpiId != null) t.hostUpiId = hostUpiId.trim();
    if (clearPaymentQr) {
      t.hostPaymentQrDataUrl = null;
    } else if (hostPaymentQrDataUrl != null) {
      t.hostPaymentQrDataUrl = hostPaymentQrDataUrl;
    }
    notifyListeners();
    _publish();
  }

  bool register(String tournamentId) {
    final user = currentUser;
    final t = tournamentById(tournamentId);
    if (user == null || t == null) return false;
    if (!t.acceptsRegistration) return false;
    if (isRegistered(tournamentId, user.id)) return false;
    if (!_hasRegistrationSlot(tournamentId)) return false;
    final used = _usedPlayerCodes(tournamentId);
    final reg = Registration(
      tournamentId: tournamentId,
      userId: user.id,
      playerName: user.name,
      registeredAt: DateTime.now(),
      paymentStatus:
          t.hasPaidEntry ? PaymentStatus.pending : PaymentStatus.free,
    );
    _assignCodesToRegistration(reg, used);
    registrations.add(reg);
    notifyListeners();
    _publish();
    _logUserAction(
      'registration',
      folder: 'registrations',
      childId: _registrationKey(registrations.last),
      extra: {
        'tournamentId': tournamentId,
        'playerName': user.name,
        'playerCode': reg.playerCode,
      },
    );
    return true;
  }

  /// Full registration with KYC. Paid offline flow uses [PaymentStatus.pending]
  /// until the host confirms the UTR.
  bool registerWithKyc({
    required String tournamentId,
    required RegistrationKyc kyc,
    required PaymentStatus paymentStatus,
    required LeaderboardCategory category,
    String? partnerName,
    String? partnerPhone,
    String? partnerEmail,
    String? paymentId,
    String? paymentUtr,
    int amountPaid = 0,
    int amountPaidPaise = 0,
    String? paymentScreenshotDataUrl,
  }) {
    final user = currentUser;
    final t = tournamentById(tournamentId);
    if (user == null || t == null) return false;
    if (!t.acceptsRegistration) return false;
    if (t.status == TournamentStatus.draft ||
        t.status == TournamentStatus.completed) {
      return false;
    }
    if (!t.categories.contains(category)) return false;
    if (!PlayerLabel.hasFirstAndLast(kyc.name)) return false;
    if (category.isDoubles) {
      final pName = partnerName?.trim() ?? '';
      final pPhone = (partnerPhone ?? '').replaceAll(RegExp(r'\D'), '');
      final pEmail = partnerEmail?.trim() ?? '';
      if (!PlayerLabel.hasFirstAndLast(pName) ||
          pPhone.length != 10 ||
          pEmail.isEmpty ||
          !pEmail.contains('@') ||
          !pEmail.contains('.')) {
        return false;
      }
    }
    if (isRegisteredInCategory(tournamentId, user.id, category)) return false;
    final hasSlot = _hasCategorySlot(tournamentId, category);
    if (!hasSlot && !t.waitlistEnabled) return false;
    final onWaitlist = !hasSlot;

    final categoryFee = t.feeFor(category);
    if (categoryFee > 0) {
      if (paymentStatus != PaymentStatus.pending &&
          paymentStatus != PaymentStatus.paid) {
        return false;
      }
    } else if (paymentStatus != PaymentStatus.free) {
      return false;
    }

    if (paymentUtr != null &&
        paymentUtr.trim().isNotEmpty &&
        isDuplicateUtr(paymentUtr)) {
      return false;
    }

    var expectedPaise = 0;
    String? paymentRef;
    if (categoryFee > 0 && paymentStatus == PaymentStatus.pending) {
      final used = registrationsFor(tournamentId)
          .where((r) => r.expectedAmountPaise > 0)
          .map((r) => r.expectedAmountPaise);
      expectedPaise = computeExpectedAmountPaise(
        entryFeeRupee: categoryFee,
        playerSlotIndex: nextPaymentSlotIndex(tournamentId),
        usedPaiseAmounts: used,
      );
      paymentRef = buildPaymentReference(
        tournamentId: tournamentId,
        userId: user.id,
        playerName: kyc.name,
      );
    }

    final used = _usedPlayerCodes(tournamentId);
    final reg = Registration(
      tournamentId: tournamentId,
      userId: user.id,
      playerName: kyc.name,
      registeredAt: DateTime.now(),
      kyc: kyc,
      paymentStatus: categoryFee > 0 ? paymentStatus : PaymentStatus.free,
      paymentId: paymentId,
      paymentUtr: paymentUtr,
      amountPaid: amountPaid,
      amountPaidPaise: amountPaidPaise,
      expectedAmountPaise: expectedPaise,
      paymentReference: paymentRef,
      paymentScreenshotDataUrl: paymentScreenshotDataUrl,
      category: category,
      partnerName: category.isDoubles ? partnerName?.trim() : null,
      partnerPhone: category.isDoubles
          ? (partnerPhone ?? '').replaceAll(RegExp(r'\D'), '')
          : null,
      partnerEmail: category.isDoubles ? partnerEmail?.trim() : null,
      onWaitlist: onWaitlist,
    );
    _assignCodesToRegistration(reg, used);
    registrations.add(reg);
    notifyListeners();
    _publish();
    _logUserAction(
      'registration',
      folder: 'registrations',
      childId: _registrationKey(registrations.last),
      extra: {
        'tournamentId': tournamentId,
        'playerName': kyc.name,
        'category': category.name,
        'paymentStatus': paymentStatus.name,
        if (onWaitlist) 'waitlist': true,
      },
    );
    unawaited(AnalyticsService.instance.logEvent('registration_category', {
      'tournament_id': tournamentId,
      'category': category.name,
      'payment_status': paymentStatus.name,
      if (onWaitlist) 'waitlist': '1',
    }));
    return true;
  }

  void confirmRegistrationPayment(
    String tournamentId,
    String userId, {
    LeaderboardCategory? category,
  }) {
    final t = tournamentById(tournamentId);
    final r = registrationFor(tournamentId, userId, category: category);
    if (t == null || r == null || r.paymentStatus != PaymentStatus.pending) {
      return;
    }
    r.paymentStatus = PaymentStatus.paid;
    r.amountPaidPaise = r.displayExpectedPaise(t.feeFor(r.category));
    r.amountPaid = r.amountPaidPaise ~/ 100;
    notifyListeners();
    _publish();
  }

  /// After Razorpay verifies, mark the categories from this checkout as paid.
  ///
  /// The registration sheet may already be gone (Safari often drops it when
  /// the payment app returns), so this does not depend on that widget.
  bool attachVerifiedPayment({
    required String tournamentId,
    required String paymentId,
    required Iterable<LeaderboardCategory> categories,
  }) {
    final user = currentUser;
    final id = paymentId.trim();
    if (user == null || id.isEmpty) return false;
    var changed = false;
    for (final category in categories) {
      final registration =
          registrationFor(tournamentId, user.id, category: category);
      if (registration == null) continue;
      if (registration.paymentStatus == PaymentStatus.free) continue;
      if (registration.paymentStatus == PaymentStatus.paid &&
          registration.paymentId == id) {
        continue;
      }
      registration.paymentStatus = PaymentStatus.paid;
      registration.paymentId = id;
      changed = true;
    }
    if (!changed) return false;
    notifyListeners();
    _publish();
    return true;
  }

  void rejectRegistration(
    String tournamentId,
    String userId, {
    LeaderboardCategory? category,
  }) {
    final doomed = [
      for (final r in registrations)
        if (r.tournamentId == tournamentId &&
            r.userId == userId &&
            (category == null || r.category == category) &&
            r.paymentStatus == PaymentStatus.pending)
          r,
    ];
    if (doomed.isEmpty) return;

    final remote = <String, Object?>{};
    for (final r in doomed) {
      final key = _registrationKey(r);
      final path = 'registrations/$key';
      _publishedJson.remove(path);
      _remoteIds.remove(path);
      remote[path] = null;
      if (!r.userId.startsWith('organizer-entry-')) {
        remote['users/${r.userId}/registrations/$key'] = null;
      }
    }
    registrations.removeWhere(
      (r) =>
          r.tournamentId == tournamentId &&
          r.userId == userId &&
          (category == null || r.category == category) &&
          r.paymentStatus == PaymentStatus.pending,
    );
    notifyListeners();
    _publish();
    if (LiveBackend.instance.isReady) {
      unawaited(LiveBackend.instance.update(remote));
    }
  }

  /// Organizer adds a confirmed entrant by name (walk-ins, offline entries).
  /// Returns null on success, or an error message.
  String? addOrganizerEntrant({
    required String tournamentId,
    required String playerName,
    required LeaderboardCategory category,
    String? partnerName,
  }) {
    final t = tournamentById(tournamentId);
    if (t != null && t.requiresFullGroups) {
      final current =
          confirmedRegistrationsForCategory(tournamentId, category).length;
      final gErr = GroupSizeRules.batchAddError(
        groupSize: t.groupSize,
        currentCount: current,
        addingCount: 1,
      );
      if (gErr != null) return gErr;
    }
    final err = _addOrganizerEntrantInternal(
      tournamentId: tournamentId,
      playerName: playerName,
      category: category,
      partnerName: partnerName,
    );
    if (err == null) {
      notifyListeners();
      _publish();
    }
    return err;
  }

  /// Bulk-add confirmed participants from a CSV / Word list.
  OrganizerEntrantImportResult addOrganizerEntrants({
    required String tournamentId,
    required LeaderboardCategory category,
    required List<({String playerName, String? partnerName})> rows,
  }) {
    final t = tournamentById(tournamentId);
    if (t != null && t.requiresFullGroups) {
      final current =
          confirmedRegistrationsForCategory(tournamentId, category).length;
      final wouldAdd = _countAddableOrganizerEntrants(
        tournamentId: tournamentId,
        category: category,
        rows: rows,
      );
      final gErr = GroupSizeRules.batchAddError(
        groupSize: t.groupSize,
        currentCount: current,
        addingCount: wouldAdd,
      );
      if (gErr != null) {
        return OrganizerEntrantImportResult(added: 0, skipped: [gErr]);
      }
    }
    var added = 0;
    final skipped = <String>[];
    for (final row in rows) {
      final err = _addOrganizerEntrantInternal(
        tournamentId: tournamentId,
        playerName: row.playerName,
        category: category,
        partnerName: row.partnerName,
      );
      if (err == null) {
        added++;
      } else {
        final partner = row.partnerName?.trim();
        final label = (partner != null && partner.isNotEmpty)
            ? '${row.playerName.trim()} / $partner'
            : row.playerName.trim();
        skipped.add('$label — $err');
      }
    }
    if (added > 0) {
      notifyListeners();
      _publish();
    }
    return OrganizerEntrantImportResult(added: added, skipped: skipped);
  }

  int _countAddableOrganizerEntrants({
    required String tournamentId,
    required LeaderboardCategory category,
    required List<({String playerName, String? partnerName})> rows,
  }) {
    var slotsLeft = 0;
    final t = tournamentById(tournamentId);
    if (t != null) {
      final used =
          confirmedRegistrationsForCategory(tournamentId, category).length;
      slotsLeft = (t.maxParticipants - used).clamp(0, t.maxParticipants);
    }
    var wouldAdd = 0;
    for (final row in rows) {
      final name = row.playerName.trim();
      if (name.isEmpty) continue;
      if (category.isDoubles &&
          (row.partnerName == null || row.partnerName!.trim().isEmpty)) {
        continue;
      }
      // Same names are distinct entrants (unique userId / player code).
      if (wouldAdd >= slotsLeft) break;
      wouldAdd++;
    }
    return wouldAdd;
  }

  /// Organizer removes a confirmed (or pending) participant from a category.
  String? removeOrganizerEntrant({
    required String tournamentId,
    required String userId,
    required LeaderboardCategory category,
  }) {
    final user = currentUser;
    final t = tournamentById(tournamentId);
    if (user == null || t == null) return 'Not signed in';
    if (t.organizerId != user.id) {
      return 'Only the organizer can remove participants';
    }

    final doomed = [
      for (final r in registrations)
        if (r.tournamentId == tournamentId &&
            r.userId == userId &&
            r.category == category)
          r,
    ];
    if (doomed.isEmpty) return 'Participant not found';

    // Must delete on RTDB — `_publish` only upserts current rows, so a
    // local-only remove would come back on the next refresh/listen.
    final remote = <String, Object?>{};
    for (final r in doomed) {
      final key = _registrationKey(r);
      final path = 'registrations/$key';
      _publishedJson.remove(path);
      _remoteIds.remove(path);
      remote[path] = null;
      if (!r.userId.startsWith('organizer-entry-')) {
        remote['users/${r.userId}/registrations/$key'] = null;
      }
    }
    registrations.removeWhere(
      (r) =>
          r.tournamentId == tournamentId &&
          r.userId == userId &&
          r.category == category,
    );

    notifyListeners();
    _publish();
    if (LiveBackend.instance.isReady) {
      unawaited(LiveBackend.instance.update(remote));
    }
    return null;
  }

  /// Legacy fallback when the organiser has not set [Tournament.withdrawalDeadline].
  static const withdrawWindow = Duration(days: 2);

  DateTime? withdrawDeadline(Registration r) {
    final t = tournamentById(r.tournamentId);
    if (t?.withdrawalDeadline != null) return t!.withdrawalDeadline;
    return r.registeredAt.add(withdrawWindow);
  }

  /// Player may withdraw before the organiser deadline (or the legacy 2-day
  /// window), while the tournament has not started and no fixture names them.
  bool canWithdraw(Registration r) {
    final user = currentUser;
    final t = tournamentById(r.tournamentId);
    if (user == null || t == null || r.userId != user.id) return false;
    if (t.status != TournamentStatus.upcoming) return false;
    // Waitlist leavers can always exit while the event is still upcoming.
    if (r.onWaitlist) return true;
    if (!t.allowPlayerWithdrawal) return false;
    final now = DateTime.now();
    if (!now.isBefore(t.start)) return false;
    final deadline = withdrawDeadline(r);
    if (deadline == null || !now.isBefore(deadline)) return false;
    final side = r.displayName;
    final inFixtures = matches.any(
      (m) =>
          m.tournamentId == r.tournamentId &&
          m.category == r.category &&
          (LiveMatch.sideContainsPlayer(m.teamA, r.playerName) ||
              LiveMatch.sideContainsPlayer(m.teamB, r.playerName) ||
              m.teamA == side ||
              m.teamB == side),
    );
    return !inFixtures;
  }

  List<WithdrawalNotice> withdrawalsForOrganizer(String organizerId) {
    final mine = organizedBy(organizerId).map((t) => t.id).toSet();
    final out = [
      for (final w in withdrawals)
        if (mine.contains(w.tournamentId)) w,
    ];
    out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  /// Signed-in player withdraws their own registration. Returns an error
  /// message, or null on success.
  Future<String?> withdrawRegistration(Registration r) async {
    final user = currentUser;
    if (user == null) return 'Sign in to withdraw.';
    if (!canWithdraw(r)) {
      return 'Withdrawal is closed for this tournament, or the draw already '
          'includes you.';
    }
    final key = _registrationKey(r);
    final playerName = r.playerName.trim().isEmpty ? user.name : r.playerName;
    final category = r.category;
    final tournamentId = r.tournamentId;
    final wasWaitlist = r.onWaitlist;

    registrations.removeWhere((e) => _registrationKey(e) == key);
    final path = 'registrations/$key';
    _publishedJson.remove(path);
    _remoteIds.remove(path);
    // Free the category slot for new entries / promote the next waitlisted player.
    Registration? promoted;
    if (!wasWaitlist) {
      final waiting = waitlistForCategory(tournamentId, category);
      if (waiting.isNotEmpty && _hasCategorySlot(tournamentId, category)) {
        promoted = waiting.first;
        promoted.onWaitlist = false;
      }
    }
    notifyListeners();
    _publish();
    if (LiveBackend.instance.isReady) {
      final remote = <String, Object?>{
        path: null,
        'users/${user.id}/registrations/$key': null,
      };
      if (promoted != null) {
        final pKey = _registrationKey(promoted);
        final data = _encodeRegistration(promoted);
        _publishedJson['registrations/$pKey'] = jsonEncode(data);
        remote['registrations/$pKey'] = data;
      }
      unawaited(LiveBackend.instance.update(remote));
    }
    unawaited(
      LiveBackend.instance.logActivity(
        type: 'withdrawal',
        userId: user.id,
        extra: {
          'tournamentId': tournamentId,
          'category': category.name,
        },
      ),
    );
    final paidPaise = r.amountPaidPaise > 0
        ? r.amountPaidPaise
        : (r.amountPaid > 0 ? r.amountPaid * 100 : 0);
    final noticeError = await LiveBackend.instance.reportWithdrawal(
      tournamentId: tournamentId,
      playerId: user.id,
      playerName: playerName,
      category: category.name,
      phone: (r.kyc?.phone ?? '').trim(),
      email: (r.kyc?.email ?? user.email).trim(),
      amountPaidPaise: paidPaise,
      paymentStatus: r.paymentStatus.name,
    );
    if (noticeError != null) {
      return 'Withdrawn, but the organiser email could not be sent. $noticeError';
    }
    return null;
  }

  /// Organiser Accept (refund approved) or Reject (refund declined).
  Future<String?> resolveWithdrawal({
    required String noticeId,
    required WithdrawalStatus decision,
  }) async {
    final user = currentUser;
    if (user == null) return 'Sign in as the organiser.';
    WithdrawalNotice? notice;
    for (final w in withdrawals) {
      if (w.id == noticeId) {
        notice = w;
        break;
      }
    }
    if (notice == null) return 'Withdrawal not found';
    final t = tournamentById(notice.tournamentId);
    if (t == null || t.organizerId != user.id) {
      return 'Only the organiser can decide this withdrawal';
    }
    if (!notice.isPending) {
      return 'This withdrawal was already decided';
    }
    if (decision != WithdrawalStatus.accepted &&
        decision != WithdrawalStatus.rejected) {
      return 'Choose Accept or Reject';
    }
    final status =
        decision == WithdrawalStatus.accepted ? 'accepted' : 'rejected';
    // Optimistic local update so the UI flips immediately.
    final idx = withdrawals.indexWhere((w) => w.id == noticeId);
    if (idx >= 0) {
      final old = withdrawals[idx];
      withdrawals[idx] = WithdrawalNotice(
        id: old.id,
        tournamentId: old.tournamentId,
        playerId: old.playerId,
        playerName: old.playerName,
        category: old.category,
        createdAt: old.createdAt,
        status: decision,
        phone: old.phone,
        email: old.email,
        amountPaidPaise: old.amountPaidPaise,
        paymentStatus: old.paymentStatus,
        resolvedAt: DateTime.now(),
      );
      notifyListeners();
    }
    final err = await LiveBackend.instance.resolveWithdrawal(
      noticeId: noticeId,
      status: status,
      resolvedBy: user.id,
    );
    if (err != null) {
      // Revert optimistic flip on failure by waiting for RTDB listener.
      return err;
    }
    return null;
  }

  /// Organizer renames a confirmed participant in a category.
  String? updateOrganizerEntrant({
    required String tournamentId,
    required String userId,
    required LeaderboardCategory category,
    required String playerName,
    String? partnerName,
  }) {
    final user = currentUser;
    final t = tournamentById(tournamentId);
    if (user == null || t == null) return 'Not signed in';
    if (t.organizerId != user.id) {
      return 'Only the organizer can edit participants';
    }

    final reg = registrationFor(tournamentId, userId, category: category);
    if (reg == null) return 'Participant not found';

    final name = playerName.trim();
    if (name.isEmpty) return 'Player name is required';
    if (!PlayerLabel.hasFirstAndLast(name)) {
      return 'Enter first and last name';
    }
    if (category.isDoubles) {
      final partner = partnerName?.trim() ?? '';
      if (partner.isEmpty) return 'Partner name is required for doubles';
      if (!PlayerLabel.hasFirstAndLast(partner)) {
        return 'Enter partner first and last name';
      }
    }

    reg.playerName = name;
    reg.partnerName = partnerName?.trim();
    if (category.isDoubles &&
        (reg.partnerName ?? '').trim().isNotEmpty &&
        (reg.partnerCode ?? '').trim().isEmpty) {
      final used = _usedPlayerCodes(tournamentId)..remove(reg.playerCode);
      reg.partnerCode = _allocatePlayerCode(
        tournamentId,
        '${reg.userId}|${category.name}|partner|${reg.partnerName}',
        used,
      );
    }
    _syncDrawLabelsForTournament(tournamentId);
    notifyListeners();
    _publish();
    return null;
  }

  /// Marks attendance for every confirmed category this player entered.
  ///
  /// Absent also queues an email via [LiveBackend.reportAbsence].
  Future<String?> setPlayerAttendance({
    required String tournamentId,
    required String userId,
    required AttendanceStatus status,
  }) async {
    final user = currentUser;
    final t = tournamentById(tournamentId);
    if (user == null || t == null) return 'Not signed in';
    if (t.organizerId != user.id) {
      return 'Only the organizer can mark attendance';
    }

    final mine = registrationsFor(tournamentId)
        .where((r) => r.userId == userId && r.isConfirmed)
        .toList();
    if (mine.isEmpty) return 'Player not found';

    final already = mine.every((r) => r.attendance == status);
    for (final r in mine) {
      r.attendance = status;
    }
    notifyListeners();
    _publish();

    if (status == AttendanceStatus.absent && !already) {
      final error = await LiveBackend.instance.reportAbsence(
        tournamentId: tournamentId,
        authorId: user.id,
        playerId: userId,
        playerName: mine.first.playerName,
      );
      if (error != null) {
        return 'Marked absent, but the email could not be sent. $error';
      }
    }
    return null;
  }

  /// Check-in for one category entry. Does not change the player's other events.
  Future<String?> setEntryAttendance({
    required String tournamentId,
    required String userId,
    required LeaderboardCategory category,
    required AttendanceStatus status,
  }) async {
    final user = currentUser;
    final t = tournamentById(tournamentId);
    if (user == null || t == null) return 'Not signed in';
    if (t.organizerId != user.id) {
      return 'Only the organizer can mark attendance';
    }
    final reg = registrationFor(tournamentId, userId, category: category);
    if (reg == null || reg.onWaitlist) return 'Participant not found';
    final already = reg.attendance == status;
    reg.attendance = status;
    reg.attendanceAt = DateTime.now();
    notifyListeners();
    _publish();
    if (status == AttendanceStatus.absent && !already) {
      final error = await LiveBackend.instance.reportAbsence(
        tournamentId: tournamentId,
        authorId: user.id,
        playerId: userId,
        playerName: reg.playerName,
      );
      if (error != null) {
        return 'Marked absent, but the email could not be sent. $error';
      }
    }
    return null;
  }

  /// Emails the existing check-in reminder for one player.
  Future<String?> sendEntryReminder({
    required String tournamentId,
    required String userId,
    required String playerName,
  }) async {
    final user = currentUser;
    final t = tournamentById(tournamentId);
    if (user == null || t == null) return 'Not signed in';
    if (t.organizerId != user.id) {
      return 'Only the organizer can message players';
    }
    return LiveBackend.instance.reportAbsence(
      tournamentId: tournamentId,
      authorId: user.id,
      playerId: userId,
      playerName: playerName,
    );
  }

  String _courtForPlayable(Tournament t, int playableIndex) {
    final labels = t.courtLabels;
    if (labels.isEmpty) return 'Court 1';
    return labels[playableIndex % labels.length];
  }

  /// Organizer sets how many courts this event uses.
  ///
  /// Upcoming matches on courts outside the new range are unassigned so the
  /// live-scoring board only lists the configured courts.
  String? setTournamentCourtCount(String tournamentId, int count) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    final user = currentUser;
    if (user == null || t.organizerId != user.id) {
      return 'Only the organizer can change court count';
    }
    t.courtCount = count.clamp(1, 12);
    final labels = t.courtLabels.toSet();
    for (final m in matches) {
      if (m.tournamentId != tournamentId) continue;
      final court = m.court.trim();
      if (court.isEmpty || labels.contains(court)) continue;
      if (m.status == LiveMatchStatus.upcoming) {
        m.court = '';
      }
    }
    for (final u in t.umpires) {
      final assigned = u.assignedCourt.trim();
      if (assigned.isNotEmpty && !labels.contains(assigned)) {
        u.assignedCourt = '';
      }
    }
    notifyListeners();
    _publish();
    return null;
  }

  /// Assign / clear a court on a match.
  String? assignMatchCourt(String matchId, String? court) {
    final m = matchById(matchId);
    if (m == null) return 'Match not found';
    m.court = (court ?? '').trim();
    notifyListeners();
    _publish();
    return null;
  }

  /// Registration id when [displayName] belongs to a signed-up player.
  /// The same account in Men's Singles and Men's Doubles shares this id.
  String timetablePlayerIdentity(String tournamentId, String displayName) {
    final bare = PlayerLabel.bareName(displayName).trim().toLowerCase();
    if (bare.isEmpty) return 'name:';
    final ids = <String>{};
    for (final r in registrationsFor(tournamentId)) {
      final regName = PlayerLabel.bareName(r.playerName).trim().toLowerCase();
      if (regName == bare && r.userId.trim().isNotEmpty) {
        ids.add(r.userId.trim());
      }
    }
    if (ids.length == 1) return 'id:${ids.first}';
    return 'name:$bare';
  }

  String Function(String displayName) _timetableIdentity(String tournamentId) {
    return (name) => timetablePlayerIdentity(tournamentId, name);
  }

  /// Set planned start time and/or court for the court timetable.
  /// Rejects overlapping times on the same court (any category),
  /// simultaneous player bookings, and fewer than 15 minutes of rest
  /// for the same player. Adjacent end==start is allowed for different players.
  String? assignMatchSchedule(
    String matchId, {
    DateTime? startTime,
    String? court,
    bool clearCourt = false,
    int slotMinutes = 15,
    bool? scheduleFixed,
    String? teamA,
    String? teamB,
  }) {
    final m = matchById(matchId);
    if (m == null) return 'Match not found';
    if (m.status == LiveMatchStatus.finished) {
      return 'Finished matches stay on their original time';
    }

    final nextStart = (startTime ?? m.startTime).toLocal();
    final nextCourt = clearCourt ? '' : (court ?? m.court).trim();
    final nextSlot = slotMinutes.clamp(5, 180);
    final nextEnd = nextStart.add(Duration(minutes: nextSlot));
    final nextTeamA = teamA ?? m.teamA;
    final nextTeamB = teamB ?? m.teamB;

    final probe = LiveMatch(
      id: m.id,
      tournamentId: m.tournamentId,
      teamA: nextTeamA,
      teamB: nextTeamB,
      round: m.round,
      startTime: nextStart,
      status: m.status,
      category: m.category,
      scheduleSlotMinutes: nextSlot,
      court: nextCourt,
      fixtureOrder: m.fixtureOrder,
    );

    if (nextCourt.isNotEmpty) {
      final identity = _timetableIdentity(m.tournamentId);
      final conflict = CourtScheduleEngine.findCourtConflict(
        tournamentMatches: matchesFor(m.tournamentId),
        court: nextCourt,
        start: nextStart,
        end: nextEnd,
        ignoreMatchIds: {m.id},
        fallbackSlot: nextSlot,
      );
      if (conflict != null) {
        return '$nextCourt conflicts with ${conflict.category.shortLabel} '
            '${conflict.teamA} vs ${conflict.teamB} '
            '(${CourtScheduleEngine.formatRange(conflict.startTime.toLocal(), CourtScheduleEngine.plannedEnd(conflict, fallbackSlot: nextSlot))}).';
      }
      final playerHit = CourtScheduleEngine.findPlayerConflict(
        tournamentMatches: matchesFor(m.tournamentId),
        candidate: probe,
        start: nextStart,
        end: nextEnd,
        ignoreMatchIds: {m.id},
        fallbackSlot: nextSlot,
        identityOf: identity,
      );
      if (playerHit != null) {
        return '${playerHit.player} is already scheduled in '
            '${playerHit.match.teamA} vs ${playerHit.match.teamB} '
            '(${CourtScheduleEngine.formatRange(playerHit.match.startTime.toLocal(), CourtScheduleEngine.plannedEnd(playerHit.match, fallbackSlot: nextSlot))}).';
      }
      final restHit = CourtScheduleEngine.findRestConflict(
        tournamentMatches: matchesFor(m.tournamentId),
        candidate: probe,
        start: nextStart,
        end: nextEnd,
        ignoreMatchIds: {m.id},
        fallbackSlot: nextSlot,
        identityOf: identity,
      );
      if (restHit != null) {
        return CourtScheduleEngine.restConflictMessage(
          player: restHit.player,
          gapMinutes: restHit.gapMinutes,
          other: restHit.match,
          fallbackSlot: nextSlot,
        );
      }
      final umpireHit = CourtScheduleEngine.findUmpireConflict(
        tournamentMatches: matchesFor(m.tournamentId),
        umpireId: m.umpireId,
        start: nextStart,
        end: nextEnd,
        ignoreMatchId: m.id,
        fallbackSlot: nextSlot,
      );
      if (umpireHit != null) {
        return '${umpireHit.umpire} is already umpiring '
            '${umpireHit.match.category.shortLabel} '
            '${umpireHit.match.teamA} vs ${umpireHit.match.teamB}.';
      }
    }

    if (startTime != null) m.startTime = nextStart;
    m.scheduleSlotMinutes = nextSlot;
    if (scheduleFixed != null) m.scheduleFixed = scheduleFixed;
    if (teamA != null) m.teamA = teamA.trim().isEmpty ? 'TBD' : teamA.trim();
    if (teamB != null) m.teamB = teamB.trim().isEmpty ? 'TBD' : teamB.trim();
    if (clearCourt) {
      m.court = '';
    } else if (court != null) {
      m.court = court.trim();
    }
    notifyListeners();
    _publish();
    return null;
  }

  /// When delaying a match on the same court would overlap later slots,
  /// describe how many following matches can be pushed by the same delay.
  ({
    int delayMinutes,
    String court,
    List<LiveMatch> subsequent,
    String conflictSummary,
  })? delayCascadePreview(
    String matchId, {
    required DateTime startTime,
    String? court,
    int slotMinutes = 15,
    String? teamA,
    String? teamB,
  }) {
    final m = matchById(matchId);
    if (m == null) return null;
    if (m.status == LiveMatchStatus.finished) return null;

    final oldStart = m.startTime.toLocal();
    final nextStart = startTime.toLocal();
    final delayMinutes = nextStart.difference(oldStart).inMinutes;
    if (delayMinutes <= 0) return null;

    final nextCourt = (court ?? m.court).trim();
    if (nextCourt.isEmpty || nextCourt != m.court.trim()) return null;

    final nextSlot = slotMinutes.clamp(5, 180);
    final nextEnd = nextStart.add(Duration(minutes: nextSlot));
    final tournamentMatches = matchesFor(m.tournamentId);

    final conflict = CourtScheduleEngine.findCourtConflict(
      tournamentMatches: tournamentMatches,
      court: nextCourt,
      start: nextStart,
      end: nextEnd,
      ignoreMatchIds: {m.id},
      fallbackSlot: nextSlot,
    );
    if (conflict == null) return null;
    // Only offer cascade when the clash is with a later (or same-slot) match.
    if (conflict.startTime.toLocal().isBefore(oldStart)) return null;

    final subsequent = CourtScheduleEngine.subsequentOnCourt(
      tournamentMatches: tournamentMatches,
      court: nextCourt,
      fromStartInclusive: oldStart,
      excludeMatchId: m.id,
    );
    if (subsequent.isEmpty) return null;

    final conflictSummary =
        '$nextCourt conflicts with ${conflict.category.shortLabel} '
        '${conflict.teamA} vs ${conflict.teamB} '
        '(${CourtScheduleEngine.formatRange(conflict.startTime.toLocal(), CourtScheduleEngine.plannedEnd(conflict, fallbackSlot: nextSlot))}).';

    return (
      delayMinutes: delayMinutes,
      court: nextCourt,
      subsequent: subsequent,
      conflictSummary: conflictSummary,
    );
  }

  /// Delay [matchId] and push every later match on the same court by the same
  /// amount. Relative gaps between subsequent matches are preserved.
  String? assignMatchScheduleWithDelayCascade(
    String matchId, {
    required DateTime startTime,
    String? court,
    int slotMinutes = 15,
    bool? scheduleFixed,
    String? teamA,
    String? teamB,
  }) {
    final m = matchById(matchId);
    if (m == null) return 'Match not found';
    if (m.status == LiveMatchStatus.finished) {
      return 'Finished matches stay on their original time';
    }

    final preview = delayCascadePreview(
      matchId,
      startTime: startTime,
      court: court,
      slotMinutes: slotMinutes,
      teamA: teamA,
      teamB: teamB,
    );
    if (preview == null) {
      return assignMatchSchedule(
        matchId,
        startTime: startTime,
        court: court,
        slotMinutes: slotMinutes,
        scheduleFixed: scheduleFixed,
        teamA: teamA,
        teamB: teamB,
      );
    }

    final nextStart = startTime.toLocal();
    final delay = Duration(minutes: preview.delayMinutes);
    final nextCourt = preview.court;
    final nextSlot = slotMinutes.clamp(5, 180);

    // Snapshot for rollback.
    final snapshots = <String, ({DateTime start, int slot, String court, bool fixed, String teamA, String teamB})>{
      m.id: (
        start: m.startTime,
        slot: m.scheduleSlotMinutes,
        court: m.court,
        fixed: m.scheduleFixed,
        teamA: m.teamA,
        teamB: m.teamB,
      ),
      for (final s in preview.subsequent)
        s.id: (
          start: s.startTime,
          slot: s.scheduleSlotMinutes,
          court: s.court,
          fixed: s.scheduleFixed,
          teamA: s.teamA,
          teamB: s.teamB,
        ),
    };

    void rollback() {
      for (final entry in snapshots.entries) {
        final match = matchById(entry.key);
        if (match == null) continue;
        match.startTime = entry.value.start;
        match.scheduleSlotMinutes = entry.value.slot;
        match.court = entry.value.court;
        match.scheduleFixed = entry.value.fixed;
        match.teamA = entry.value.teamA;
        match.teamB = entry.value.teamB;
      }
    }

    // Apply cascade.
    m.startTime = nextStart;
    m.scheduleSlotMinutes = nextSlot;
    m.court = nextCourt;
    if (scheduleFixed != null) m.scheduleFixed = scheduleFixed;
    if (teamA != null) m.teamA = teamA.trim().isEmpty ? 'TBD' : teamA.trim();
    if (teamB != null) m.teamB = teamB.trim().isEmpty ? 'TBD' : teamB.trim();

    for (final s in preview.subsequent) {
      s.startTime = s.startTime.toLocal().add(delay);
    }

    // Validate the whole court block against anything outside the cascade.
    final movedIds = snapshots.keys.toSet();
    final tournamentMatches = matchesFor(m.tournamentId);
    for (final id in movedIds) {
      final cur = matchById(id);
      if (cur == null) continue;
      final curStart = cur.startTime.toLocal();
      final curEnd = CourtScheduleEngine.plannedEnd(cur, fallbackSlot: nextSlot);
      final courtHit = CourtScheduleEngine.findCourtConflict(
        tournamentMatches: tournamentMatches,
        court: cur.court,
        start: curStart,
        end: curEnd,
        ignoreMatchIds: movedIds,
        fallbackSlot: nextSlot,
      );
      if (courtHit != null) {
        rollback();
        return '${cur.court} still conflicts with ${courtHit.category.shortLabel} '
            '${courtHit.teamA} vs ${courtHit.teamB} after shifting.';
      }
      final identity = _timetableIdentity(m.tournamentId);
      final playerHit = CourtScheduleEngine.findPlayerConflict(
        tournamentMatches: tournamentMatches,
        candidate: cur,
        start: curStart,
        end: curEnd,
        ignoreMatchIds: movedIds,
        fallbackSlot: nextSlot,
        identityOf: identity,
      );
      if (playerHit != null) {
        rollback();
        return '${playerHit.player} is already scheduled in '
            '${playerHit.match.teamA} vs ${playerHit.match.teamB} '
            'after shifting.';
      }
      final restHit = CourtScheduleEngine.findRestConflict(
        tournamentMatches: tournamentMatches,
        candidate: cur,
        start: curStart,
        end: curEnd,
        ignoreMatchIds: movedIds,
        fallbackSlot: nextSlot,
        identityOf: identity,
      );
      if (restHit != null) {
        rollback();
        return '${CourtScheduleEngine.restConflictMessage(
          player: restHit.player,
          gapMinutes: restHit.gapMinutes,
          other: restHit.match,
          fallbackSlot: nextSlot,
        )} Previous times kept.';
      }
    }

    // Also ensure no overlaps inside the cascaded set (should keep relative gaps).
    final ordered = [
      m,
      ...preview.subsequent,
    ]..sort((a, b) => a.startTime.compareTo(b.startTime));
    for (var i = 0; i < ordered.length; i++) {
      for (var j = i + 1; j < ordered.length; j++) {
        if (CourtScheduleEngine.windowsOverlap(
          ordered[i],
          ordered[j],
          fallbackSlot: nextSlot,
        )) {
          rollback();
          return 'Could not shift later matches without creating an overlap.';
        }
      }
    }

    notifyListeners();
    _publish();
    return null;
  }

  /// Clears court + planned time for one category on [day]. Finished and fixed
  /// matches are left alone.
  String? clearCategoryCourtDay({
    required String tournamentId,
    required LeaderboardCategory category,
    required DateTime day,
  }) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    final user = currentUser;
    if (user == null || t.organizerId != user.id) {
      return 'Only the organizer can edit the timetable';
    }
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    var cleared = 0;
    for (final m in matchesFor(tournamentId)) {
      if (m.category != category) continue;
      if (m.status == LiveMatchStatus.finished) continue;
      if (m.scheduleFixed) continue;
      if (m.teamA == 'BYE' || m.teamB == 'BYE') continue;
      final local = m.startTime.toLocal();
      final onDay = !local.isBefore(dayStart) && local.isBefore(dayEnd);
      final hasCourt = m.court.trim().isNotEmpty;
      if (!onDay && !hasCourt) continue;
      if (onDay || hasCourt) {
        m.court = '';
        m.startTime = dayStart.add(const Duration(hours: 12));
        cleared++;
      }
    }
    if (cleared == 0) return 'Nothing to clear for ${category.shortLabel}';
    notifyListeners();
    _publish();
    return null;
  }

  /// Generate consecutive slots for [category].
  ///
  /// One [court] lines every match up on that court. [spreadCourts] places a
  /// wave across every court at the same start, then the next wave one
  /// interval later. Finals are never auto-scheduled. The whole batch is atomic.
  String? generateCourtTimetable({
    required String tournamentId,
    required DateTime sessionStart,
    required int slotMinutes,
    required LeaderboardCategory category,
    required String court,
    List<String>? spreadCourts,
  }) {
    if (_timetableGenerateInFlight) {
      return 'A schedule is already being saved. Wait a moment and try again.';
    }
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    final user = currentUser;
    if (user == null || t.organizerId != user.id) {
      return 'Only the organizer can build the timetable';
    }
    final slot = slotMinutes.clamp(5, 180);
    final courtLabel = court.trim();
    final targets = [
      for (final c in spreadCourts ?? const <String>[])
        if (c.trim().isNotEmpty) c.trim(),
    ];
    final spreading = targets.length > 1;
    final activeCourts = spreading ? targets : <String>[courtLabel];
    if (activeCourts.isEmpty || activeCourts.any((c) => c.isEmpty)) {
      return 'Select a court';
    }
    for (final label in activeCourts) {
      if (!t.courtLabels.contains(label)) {
        return '$label is not configured for this tournament';
      }
    }

    final dayStart = DateTime(
      sessionStart.year,
      sessionStart.month,
      sessionStart.day,
    );
    final dayEnd = dayStart.add(const Duration(days: 1));
    final eventStart = DateTime(t.start.year, t.start.month, t.start.day);
    final eventEndExclusive =
        DateTime(t.end.year, t.end.month, t.end.day).add(const Duration(days: 1));
    bool onDay(DateTime when) {
      final local = when.toLocal();
      return !local.isBefore(dayStart) && local.isBefore(dayEnd);
    }

    /// Fixture generation stamps `startTime = now` + a court label. Those
    /// placeholders are outside the event window and must stay eligible for
    /// the first real timetable generate. Only starts that already fall on an
    /// event day are treated as "scheduled on another day".
    bool scheduledOnEventDay(DateTime when) {
      final local = when.toLocal();
      return !local.isBefore(eventStart) && local.isBefore(eventEndExclusive);
    }

    final all = matchesFor(tournamentId);
    final pool = all.where((m) {
      if (m.status == LiveMatchStatus.finished) return false;
      if (m.scheduleFixed) return false;
      if (m.teamA == 'BYE' || m.teamB == 'BYE') return false;
      if (m.category != category) return false;
      if (CourtScheduleEngine.isFinalRound(m)) return false;
      final hasCourt = m.court.trim().isNotEmpty;
      if (!spreading && hasCourt && m.court.trim() != courtLabel) return false;
      // Already placed on a different event day → leave it there.
      if (hasCourt &&
          scheduledOnEventDay(m.startTime) &&
          !onDay(m.startTime)) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) {
        final byOrder = a.fixtureOrder.compareTo(b.fixtureOrder);
        if (byOrder != 0) return byOrder;
        return a.id.compareTo(b.id);
      });
    if (pool.isEmpty) {
      final catUpcoming = all
          .where(
            (m) =>
                m.category == category &&
                m.status != LiveMatchStatus.finished &&
                m.teamA != 'BYE' &&
                m.teamB != 'BYE' &&
                !CourtScheduleEngine.isFinalRound(m),
          )
          .length;
      if (catUpcoming == 0) {
        return 'No upcoming ${category.shortLabel} matches to schedule. '
            'Generate the draw for this category first '
            '(finals stay TBD until scheduled manually).';
      }
      return 'No ${category.shortLabel} matches left for '
          '${spreading ? 'these courts' : courtLabel} on '
          '${dayStart.day}/${dayStart.month}. They may already be on another '
          'court or another event day.';
    }

    final proposals = <({LiveMatch match, String court, DateTime start, DateTime end})>[];
    if (!spreading) {
      for (final p in CourtScheduleEngine.proposeSlots(
        pool: pool,
        sessionStart: sessionStart,
        slotMinutes: slot,
      )) {
        proposals.add((
          match: p.match,
          court: courtLabel,
          start: p.start,
          end: p.end,
        ));
      }
    } else {
      final origin = sessionStart.toLocal();
      for (var i = 0; i < pool.length; i++) {
        final start = origin.add(
          Duration(minutes: slot * (i ~/ targets.length)),
        );
        proposals.add((
          match: pool[i],
          court: targets[i % targets.length],
          start: start,
          end: start.add(Duration(minutes: slot)),
        ));
      }
    }
    final poolIds = {for (final m in pool) m.id};
    final identity = _timetableIdentity(tournamentId);

    for (final p in proposals) {
      final conflict = CourtScheduleEngine.findCourtConflict(
        tournamentMatches: all,
        court: p.court,
        start: p.start,
        end: p.end,
        ignoreMatchIds: poolIds,
        fallbackSlot: slot,
      );
      if (conflict != null) {
        return '${p.court} conflicts with ${conflict.category.shortLabel} '
            '${conflict.teamA} vs ${conflict.teamB} '
            '(${CourtScheduleEngine.formatRange(conflict.startTime.toLocal(), CourtScheduleEngine.plannedEnd(conflict, fallbackSlot: slot))}). '
            'No matches were saved.';
      }
      final playerHit = CourtScheduleEngine.findPlayerConflict(
        tournamentMatches: all,
        candidate: p.match,
        start: p.start,
        end: p.end,
        ignoreMatchIds: poolIds,
        fallbackSlot: slot,
        identityOf: identity,
      );
      if (playerHit != null) {
        return '${playerHit.player} is already scheduled in '
            '${playerHit.match.teamA} vs ${playerHit.match.teamB} '
            '(${CourtScheduleEngine.formatRange(playerHit.match.startTime.toLocal(), CourtScheduleEngine.plannedEnd(playerHit.match, fallbackSlot: slot))}). '
            'No matches were saved.';
      }
      final restHit = CourtScheduleEngine.findRestConflict(
        tournamentMatches: all,
        candidate: p.match,
        start: p.start,
        end: p.end,
        ignoreMatchIds: poolIds,
        fallbackSlot: slot,
        identityOf: identity,
      );
      if (restHit != null) {
        return '${CourtScheduleEngine.restConflictMessage(
          player: restHit.player,
          gapMinutes: restHit.gapMinutes,
          other: restHit.match,
          fallbackSlot: slot,
        )} No matches were saved.';
      }
      final umpireHit = CourtScheduleEngine.findUmpireConflict(
        tournamentMatches: all,
        umpireId: p.match.umpireId,
        start: p.start,
        end: p.end,
        ignoreMatchId: p.match.id,
        fallbackSlot: slot,
      );
      if (umpireHit != null && !poolIds.contains(umpireHit.match.id)) {
        return '${umpireHit.umpire} is already umpiring '
            '${umpireHit.match.category.shortLabel} '
            '${umpireHit.match.teamA} vs ${umpireHit.match.teamB}. '
            'No matches were saved.';
      }
    }

    for (var i = 0; i < proposals.length; i++) {
      for (var j = i + 1; j < proposals.length; j++) {
        final sameCourt = proposals[i].court == proposals[j].court;
        final timeOverlap = CourtScheduleEngine.overlaps(
          proposals[i].start,
          proposals[i].end,
          proposals[j].start,
          proposals[j].end,
        );
        if (sameCourt && timeOverlap) {
          return 'Internal schedule conflict. No matches were saved.';
        }
        final shared = CourtScheduleEngine.sharedParticipant(
          proposals[i].match,
          proposals[j].match,
          identity,
        );
        if (shared != null) {
          final gap = CourtScheduleEngine.gapBetweenWindows(
            proposals[i].start,
            proposals[i].end,
            proposals[j].start,
            proposals[j].end,
          );
          if (gap < 15) {
            return '$shared would have only $gap min rest between matches. '
                'Minimum is 15 min. No matches were saved.';
          }
        }
        final umpireA = (proposals[i].match.umpireId ?? '').trim();
        if (umpireA.isNotEmpty &&
            umpireA == (proposals[j].match.umpireId ?? '').trim() &&
            timeOverlap) {
          return '${proposals[i].match.umpireName ?? 'Umpire'} is on two matches at once. '
              'No matches were saved.';
        }
      }
    }

    _timetableGenerateInFlight = true;
    try {
      for (final p in proposals) {
        p.match.court = p.court;
        p.match.startTime = p.start;
        p.match.scheduleSlotMinutes = slot;
      }
      notifyListeners();
      _publish();
      return null;
    } finally {
      _timetableGenerateInFlight = false;
    }
  }

  String? saveAutoScheduleConfig(
    String tournamentId,
    AutoScheduleConfig config,
  ) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    final user = currentUser;
    if (user == null || t.organizerId != user.id) {
      return 'Only the organizer can save the timetable setup';
    }
    final problem = config.validate();
    if (problem != null) return problem;
    t.autoSchedule = config;
    notifyListeners();
    _publish();
    return null;
  }

  /// Writes a reviewed draft onto the existing matches.
  /// [lock] marks them as the official timetable so later auto-scheduling
  /// leaves them in place.
  String? applyAutoSchedule({
    required String tournamentId,
    required AutoSchedulePlan plan,
    required AutoScheduleConfig config,
    required bool lock,
  }) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    final user = currentUser;
    if (user == null || t.organizerId != user.id) {
      return 'Only the organizer can approve the timetable';
    }
    final all = matchesFor(tournamentId);
    final audit = AutoScheduleEngine.audit(
      plan: plan,
      config: config,
      matches: all,
      identityOf: _timetableIdentity(tournamentId),
    );
    if (!audit.canApprove && lock) {
      return audit.blocking.isEmpty
          ? 'Resolve the draft before approving.'
          : audit.blocking.first;
    }
    if (plan.unscheduled.isNotEmpty && lock) {
      return 'Some matches are still unscheduled.';
    }

    final snaps = <String, ({
      DateTime start,
      int slot,
      String court,
      bool fixed,
      String? umpireId,
      String? umpireName,
    })>{};
    void remember(LiveMatch m) {
      snaps[m.id] = (
        start: m.startTime,
        slot: m.scheduleSlotMinutes,
        court: m.court,
        fixed: m.scheduleFixed,
        umpireId: m.umpireId,
        umpireName: m.umpireName,
      );
    }

    void rollback() {
      for (final entry in snaps.entries) {
        final m = matchById(entry.key);
        if (m == null) continue;
        m.startTime = entry.value.start;
        m.scheduleSlotMinutes = entry.value.slot;
        m.court = entry.value.court;
        m.scheduleFixed = entry.value.fixed;
        m.umpireId = entry.value.umpireId;
        m.umpireName = entry.value.umpireName;
      }
    }

    for (final p in plan.placements) {
      final m = matchById(p.matchId);
      if (m == null) return 'Match ${p.matchId} was not found';
      if (m.status == LiveMatchStatus.finished) {
        return 'Finished matches stay on their original time';
      }
      remember(m);
    }
    for (final missed in plan.unscheduled) {
      final m = matchById(missed.matchId);
      if (m == null || m.scheduleFixed) continue;
      if (m.status != LiveMatchStatus.upcoming) continue;
      remember(m);
    }

    for (final p in plan.placements) {
      final m = matchById(p.matchId)!;
      m.startTime = p.start;
      m.scheduleSlotMinutes = p.slotMinutes;
      m.court = p.court;
      if (lock) m.scheduleFixed = true;
      if (p.umpireId == null) {
        m.umpireId = null;
        m.umpireName = null;
      } else {
        m.umpireId = p.umpireId;
        m.umpireName = p.umpireName;
      }
    }
    for (final missed in plan.unscheduled) {
      final m = matchById(missed.matchId);
      if (m == null || !snaps.containsKey(m.id)) continue;
      m.court = '';
    }

    final clashes = CourtScheduleEngine.restClashes(
      matches: matchesFor(tournamentId),
      identityOf: _timetableIdentity(tournamentId),
      requiredRestMinutes: config.restMinutes,
    );
    final overlaps = CourtScheduleEngine.courtOverlaps(
      matches: matchesFor(tournamentId),
    );
    final umpireHits = CourtScheduleEngine.umpireOverlaps(
      matches: matchesFor(tournamentId),
    );
    if (clashes.isNotEmpty || overlaps.isNotEmpty || umpireHits.isNotEmpty) {
      rollback();
      if (clashes.isNotEmpty) {
        return CourtScheduleEngine.restConflictMessage(
          player: clashes.first.playerLabel,
          gapMinutes: clashes.first.gapMinutes,
          other: clashes.first.later,
          requiredMinutes: config.restMinutes,
        );
      }
      return 'The draft still has a court or umpire clash. Nothing was saved.';
    }

    t.autoSchedule = config;
    notifyListeners();
    _publish();
    return null;
  }

  /// Back-compat entry used by older callers/tests.
  String? autoFillCourtTimetable({
    required String tournamentId,
    required DateTime sessionStart,
    int slotMinutes = 15,
    LeaderboardCategory? category,
    List<String>? allowedCourts,
  }) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    final courts = allowedCourts == null
        ? t.courtLabels
        : [
            for (final c in allowedCourts)
              if (c.trim().isNotEmpty) c.trim(),
          ];
    if (courts.isEmpty) return 'No courts selected';

    if (category != null) {
      return generateCourtTimetable(
        tournamentId: tournamentId,
        sessionStart: sessionStart,
        slotMinutes: slotMinutes,
        category: category,
        court: courts.first,
      );
    }

    String? lastErr;
    var courtIndex = 0;
    for (final cat in t.categories) {
      final court = courts[courtIndex % courts.length];
      final err = generateCourtTimetable(
        tournamentId: tournamentId,
        sessionStart: sessionStart,
        slotMinutes: slotMinutes,
        category: cat,
        court: court,
      );
      if (err != null && courts.length > 1) {
        courtIndex++;
        final retry = generateCourtTimetable(
          tournamentId: tournamentId,
          sessionStart: sessionStart,
          slotMinutes: slotMinutes,
          category: cat,
          court: courts[courtIndex % courts.length],
        );
        lastErr = retry;
      } else {
        lastErr = err;
      }
      courtIndex++;
    }
    return lastErr;
  }

  /// After a match completes on a court, recompute that court's average and
  /// shift eligible upcoming matches on the same court only.
  String? recalculateCourtScheduleAfterCompletion({
    required String completedMatchId,
  }) {
    if (_courtRecalcDoneForMatch.contains(completedMatchId)) {
      return null;
    }
    final completed = matchById(completedMatchId);
    if (completed == null) return 'Match not found';
    if (completed.status != LiveMatchStatus.finished) {
      return 'Match is not completed';
    }
    final court = completed.court.trim();
    if (court.isEmpty) {
      _courtRecalcDoneForMatch.add(completedMatchId);
      return null;
    }

    final all = matchesFor(completed.tournamentId);
    final avg = CourtScheduleEngine.cumulativeAverageMinutes(
      tournamentMatches: all,
      court: court,
    );
    if (avg == null) {
      _courtRecalcDoneForMatch.add(completedMatchId);
      return null;
    }

    final latest = CourtScheduleEngine.latestCompletedOnCourt(
      tournamentMatches: all,
      court: court,
    );
    if (latest == null) {
      _courtRecalcDoneForMatch.add(completedMatchId);
      return null;
    }
    final anchor = latest.playedEndedAt?.toLocal() ??
        CourtScheduleEngine.plannedEnd(latest);

    final upcoming = CourtScheduleEngine.eligibleUpcomingOnCourt(
      tournamentMatches: all,
      court: court,
    );
    if (upcoming.isEmpty) {
      _courtRecalcDoneForMatch.add(completedMatchId);
      return null;
    }

    final snapshots = {
      for (final m in upcoming)
        m.id: (start: m.startTime, slot: m.scheduleSlotMinutes),
    };

    var cursor = anchor;
    final proposed = <({LiveMatch match, DateTime start, DateTime end})>[];
    for (final m in upcoming) {
      if (m.scheduleFixed) {
        cursor = CourtScheduleEngine.plannedEnd(m, fallbackSlot: avg);
        continue;
      }
      final start = cursor;
      final end = start.add(Duration(minutes: avg));
      proposed.add((match: m, start: start, end: end));
      cursor = end;
    }

    final movingIds = {for (final p in proposed) p.match.id};
    // Apply proposed times for this court only. Court occupancy among the
    // moving set is sequential by construction; validate player conflicts and
    // any fixed appointments that remain on this court.
    for (final p in proposed) {
      p.match.startTime = p.start;
      p.match.scheduleSlotMinutes = avg;
    }

    String? validationError;
    for (final p in proposed) {
      // Fixed appointments on this court (not in proposed) must not overlap.
      for (final other in all) {
        if (movingIds.contains(other.id)) continue;
        if (other.id == completedMatchId) continue;
        if (other.court.trim() != court) continue;
        if (other.teamA == 'BYE' || other.teamB == 'BYE') continue;
        // Finished matches on this court are history — do not block the new
        // sequence that starts at the latest completion time.
        if (other.status == LiveMatchStatus.finished) continue;
        if (!other.scheduleFixed && other.status == LiveMatchStatus.upcoming) {
          // Unmoved upcoming on same court should not exist; treat as conflict.
        }
        final oStart = other.startTime.toLocal();
        final oEnd = CourtScheduleEngine.plannedEnd(other, fallbackSlot: avg);
        if (CourtScheduleEngine.overlaps(p.start, p.end, oStart, oEnd)) {
          validationError = 'Could not update $court timetable: conflict with '
              '${other.teamA} vs ${other.teamB} '
              '(${CourtScheduleEngine.formatRange(oStart, oEnd)}). '
              'Previous schedule kept.';
          break;
        }
      }
      if (validationError != null) break;

      final identity = _timetableIdentity(completed.tournamentId);
      final playerHit = CourtScheduleEngine.findPlayerConflict(
        tournamentMatches: all,
        candidate: p.match,
        start: p.start,
        end: p.end,
        ignoreMatchIds: {...movingIds, completedMatchId},
        fallbackSlot: avg,
        identityOf: identity,
      );
      if (playerHit != null) {
        validationError = 'Could not update $court timetable: ${playerHit.player} is '
            'already scheduled in ${playerHit.match.teamA} vs ${playerHit.match.teamB}. '
            'Previous schedule kept.';
        break;
      }
      final restHit = CourtScheduleEngine.findRestConflict(
        tournamentMatches: all,
        candidate: p.match,
        start: p.start,
        end: p.end,
        ignoreMatchIds: movingIds,
        fallbackSlot: avg,
        identityOf: identity,
      );
      if (restHit != null) {
        validationError = 'Could not update $court timetable: '
            '${CourtScheduleEngine.restConflictMessage(
          player: restHit.player,
          gapMinutes: restHit.gapMinutes,
          other: restHit.match,
          fallbackSlot: avg,
        )} Previous schedule kept.';
        break;
      }
    }
    if (validationError != null) {
      for (final e in snapshots.entries) {
        final m = matchById(e.key);
        if (m == null) continue;
        m.startTime = e.value.start;
        m.scheduleSlotMinutes = e.value.slot;
      }
      return validationError;
    }

    _courtRecalcDoneForMatch.add(completedMatchId);
    notifyListeners();
    _publish();
    return null;
  }

  /// Semifinal completion gate for manual finals scheduling.
  ({bool eligible, List<LiveMatch> outstanding}) finalsSchedulingEligibility({
    required String tournamentId,
    required LeaderboardCategory category,
  }) {
    final all = matchesForCategory(tournamentId, category);
    final semis = all.where(CourtScheduleEngine.isSemiFinalRound).toList();
    if (semis.isEmpty) {
      return (eligible: true, outstanding: const <LiveMatch>[]);
    }
    final outstanding = semis
        .where((m) => m.status != LiveMatchStatus.finished)
        .where((m) => m.teamA != 'BYE' && m.teamB != 'BYE')
        .toList();
    return (eligible: outstanding.isEmpty, outstanding: outstanding);
  }

  /// Manually schedule a Final once eligibility passes.
  String? scheduleFinalMatch({
    required String matchId,
    required DateTime startTime,
    required String court,
    required int slotMinutes,
  }) {
    final m = matchById(matchId);
    if (m == null) return 'Match not found';
    if (!CourtScheduleEngine.isFinalRound(m)) {
      return 'Only finals use this scheduling path';
    }
    final gate = finalsSchedulingEligibility(
      tournamentId: m.tournamentId,
      category: m.category,
    );
    if (!gate.eligible) {
      final names = gate.outstanding
          .map((s) => '${s.teamA} vs ${s.teamB}')
          .join('; ');
      return 'Complete all semifinals first. Outstanding: $names';
    }
    return assignMatchSchedule(
      matchId,
      startTime: startTime,
      court: court,
      slotMinutes: slotMinutes,
      scheduleFixed: true,
    );
  }

  /// Upcoming / live matches in this category that list [displayName] on a side.
  int matchesFeaturingParticipant({
    required String tournamentId,
    required LeaderboardCategory category,
    required String displayName,
  }) {
    final needle = displayName.trim().toLowerCase();
    if (needle.isEmpty) return 0;
    return matchesForCategory(tournamentId, category).where((m) {
      if (m.status == LiveMatchStatus.finished) return false;
      return LiveMatch.sideContainsPlayer(m.teamA, displayName) ||
          LiveMatch.sideContainsPlayer(m.teamB, displayName);
    }).length;
  }

  String? _addOrganizerEntrantInternal({
    required String tournamentId,
    required String playerName,
    required LeaderboardCategory category,
    String? partnerName,
  }) {
    final user = currentUser;
    final t = tournamentById(tournamentId);
    if (user == null || t == null) return 'Not signed in';
    if (t.organizerId != user.id) {
      return 'Only the organizer can add participants';
    }
    if (!t.categories.contains(category)) {
      return '${category.label} is not enabled for this event';
    }

    final name = playerName.trim();
    if (name.isEmpty) return 'Player name is required';
    if (!PlayerLabel.hasFirstAndLast(name)) {
      return 'Enter first and last name';
    }
    if (category.isDoubles) {
      final partner = partnerName?.trim() ?? '';
      if (partner.isEmpty) return 'Partner name is required for doubles';
      if (!PlayerLabel.hasFirstAndLast(partner)) {
        return 'Enter partner first and last name';
      }
    }

    if (!_hasCategorySlot(tournamentId, category)) {
      return 'No slots left in ${category.label}';
    }

    final slotId = _newId('E');
    final used = _usedPlayerCodes(tournamentId);
    final reg = Registration(
      tournamentId: tournamentId,
      userId: 'organizer-entry-$slotId',
      playerName: name,
      registeredAt: DateTime.now(),
      paymentStatus: PaymentStatus.free,
      category: category,
      partnerName: partnerName?.trim(),
    );
    _assignCodesToRegistration(reg, used);
    registrations.add(reg);
    return null;
  }

  List<LiveMatch> matchesFor(String tournamentId) =>
      matches.where((m) => m.tournamentId == tournamentId).toList();

  /// Resolves match-sheet names to a stable identity. Prefers the 4-digit
  /// player code so two people called "Yash" stay separate on leaderboards.
  PlayerIdentity playerIdentity() {
    String norm(String s) => PlayerLabel.bareName(s).trim().toLowerCase();
    bool isAccount(String userId) =>
        userId.isNotEmpty && !userId.startsWith('organizer-entry-');

    final uidByEmail = <String, String>{};
    for (final r in registrations) {
      final email = r.kyc?.email ?? '';
      if (isAccount(r.userId) && email.trim().isNotEmpty) {
        uidByEmail[norm(email)] = r.userId;
      }
    }

    final byCode = <String, String>{};
    final byEntry = <String, String>{};
    String entryKey(String tid, LeaderboardCategory c, String name) =>
        '$tid|${c.name}|${norm(name)}';
    for (final r in registrations) {
      if (r.playerCode.trim().isNotEmpty) {
        byCode['${r.tournamentId}:${r.playerCode.trim()}'] = isAccount(r.userId)
            ? 'uid:${r.userId}'
            : 'code:${r.tournamentId}:${r.playerCode.trim()}';
      }
      final partnerCode = (r.partnerCode ?? '').trim();
      if (partnerCode.isNotEmpty) {
        final partnerEmail = norm(r.partnerEmail ?? '');
        final uid = uidByEmail[partnerEmail];
        byCode['${r.tournamentId}:$partnerCode'] = uid != null
            ? 'uid:$uid'
            : 'code:${r.tournamentId}:$partnerCode';
      }
      if (isAccount(r.userId)) {
        byEntry[entryKey(r.tournamentId, r.category, r.playerName)] =
            'uid:${r.userId}';
      }
      final partner = r.partnerName ?? '';
      final partnerEmail = norm(r.partnerEmail ?? '');
      if (partner.trim().isNotEmpty && partnerEmail.isNotEmpty) {
        final uid = uidByEmail[partnerEmail];
        byEntry[entryKey(r.tournamentId, r.category, partner)] =
            uid != null ? 'uid:$uid' : 'email:$partnerEmail';
      }
    }

    return (m, name) {
      final code = PlayerLabel.codeOf(name);
      if (code != null) {
        return byCode['${m.tournamentId}:$code'] ??
            'code:${m.tournamentId}:$code';
      }
      return byEntry[entryKey(m.tournamentId, m.category, name)] ??
          'name:${norm(name)}';
    };
  }

  /// Identity key for a name entered in [tournamentId] / [category], the same
  /// key the leaderboard and player stats pages use.
  String playerKeyFor(
    String tournamentId,
    LeaderboardCategory category,
    String name,
  ) =>
      playerIdentity()(
        LiveMatch(
          id: '',
          tournamentId: tournamentId,
          teamA: '',
          teamB: '',
          round: '',
          startTime: DateTime.fromMillisecondsSinceEpoch(0),
          status: LiveMatchStatus.upcoming,
          category: category,
        ),
        name,
      );

  /// Resolves a leaderboard identity key to the player's unique id and email.
  /// Doubles keys (`uid:a+uid:b`) yield both members joined with ` / `.
  ({String id, String email}) Function(String playerKey) playerContacts() {
    final emailByUid = <String, String>{};
    for (final r in registrations) {
      final email = r.kyc?.email.trim() ?? '';
      if (email.isNotEmpty) emailByUid.putIfAbsent(r.userId, () => email);
    }
    final me = currentUser;
    if (me != null && me.email.isNotEmpty) {
      emailByUid.putIfAbsent(me.id, () => me.email);
    }

    ({String id, String email}) one(String key) {
      if (key.startsWith('uid:')) {
        final uid = key.substring(4);
        return (id: uid, email: emailByUid[uid] ?? '');
      }
      if (key.startsWith('email:')) return (id: '', email: key.substring(6));
      return (id: '', email: '');
    }

    return (playerKey) {
      final members =
          playerKey.split(RegExp(r'\+(?=(uid|email|name):)')).map(one).toList();
      if (members.length == 1) return members.first;
      String join(Iterable<String> parts) => parts.every((p) => p.isEmpty)
          ? ''
          : parts.map((p) => p.isEmpty ? '—' : p).join(' / ');
      return (
        id: join(members.map((m) => m.id)),
        email: join(members.map((m) => m.email)),
      );
    };
  }

  /// Ranked standings across every tournament: +1 point per match won.
  List<LeaderboardRow> leaderboard({required LeaderboardCategory category}) =>
      computeLeaderboard(
        matches: matches,
        category: category,
        identity: playerIdentity(),
      );

  /// Combined standings across all tournaments and categories.
  List<OverallLeaderboardRow> overallLeaderboard() =>
      computeOverallLeaderboard(matches: matches, identity: playerIdentity());

  /// Match history for one player (by identity key) across every category.
  List<PlayerMatchRecord> playerLeaderboardHistory(String playerKey) =>
      computePlayerMatchHistory(
        matches: matches,
        playerKey: playerKey,
        tournamentNames: tournamentNameById,
        identity: playerIdentity(),
      );

  Map<String, String> get tournamentNameById =>
      {for (final t in tournaments) t.id: t.name};

  /// Newest-first community feed.
  List<CommunityPost> get feedPosts {
    final copy = List<CommunityPost>.from(posts);
    copy.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return copy;
  }

  /// Creates a post as the signed-in user. Returns post id or null if invalid.
  String? createPost(String body) {
    final user = currentUser;
    if (user == null) return null;
    final trimmed = body.trim();
    if (trimmed.isEmpty || trimmed.length > 500) return null;

    final id = _newId('P');
    posts.add(CommunityPost(
      id: id,
      authorId: user.id,
      authorName: user.name,
      authorPhotoUrl: user.photoUrl,
      body: trimmed,
      createdAt: DateTime.now(),
    ));
    notifyListeners();
    _publish();
    _logUserAction(
      'post_create',
      folder: 'posts',
      childId: id,
      extra: {'postId': id},
    );
    return id;
  }

  void deletePost(String id) {
    final user = currentUser;
    if (user == null) return;
    final index = posts.indexWhere((p) => p.id == id);
    if (index == -1) return;
    if (posts[index].authorId != user.id) return;
    posts.removeAt(index);
    notifyListeners();
    _publish();
  }

  void togglePostLike(String id) {
    final user = currentUser;
    if (user == null) return;
    final index = posts.indexWhere((p) => p.id == id);
    if (index == -1) return;
    final post = posts[index];
    if (post.likedBy(user.id)) {
      post.likedByUserIds.remove(user.id);
    } else {
      post.likedByUserIds.add(user.id);
    }
    notifyListeners();
    _publish();
  }

  List<LiveMatch> get liveMatches => matches.where((m) {
        if (m.status != LiveMatchStatus.live) return false;
        if (m.isFriendly) return false;
        final t = tournamentById(m.tournamentId);
        return t == null || !t.isFriendly;
      }).toList();

  /// Public tournaments that are Live (status) or have a match in play.
  /// Home / Live pages show these above Upcoming. Newest scoring activity first.
  List<({Tournament tournament, List<LiveMatch> live, int upcomingCount})>
      liveEventTournaments() {
    final liveByTid = <String, List<LiveMatch>>{};
    for (final m in liveMatches) {
      liveByTid.putIfAbsent(m.tournamentId, () => []).add(m);
    }

    final ids = <String>{
      ...liveByTid.keys,
      for (final t in tournaments)
        if (!t.isFriendly && t.status == TournamentStatus.live) t.id,
    };

    final out =
        <({Tournament tournament, List<LiveMatch> live, int upcomingCount})>[];
    for (final tid in ids) {
      final t = tournamentById(tid);
      if (t == null || t.isFriendly) continue;
      final live = List<LiveMatch>.from(liveByTid[tid] ?? const [])
        ..sort((a, b) => a.startTime.compareTo(b.startTime));
      final upcoming = matchesFor(tid)
          .where((m) => m.status == LiveMatchStatus.upcoming)
          .length;
      out.add((tournament: t, live: live, upcomingCount: upcoming));
    }
    out.sort((a, b) {
      // Matches currently scoring first, then by most recent live tip-off,
      // then by tournament start.
      final byLiveCount = b.live.length.compareTo(a.live.length);
      if (byLiveCount != 0) return byLiveCount;
      if (a.live.isNotEmpty && b.live.isNotEmpty) {
        final aTime = a.live.map((m) => m.startTime).reduce(
              (x, y) => x.isAfter(y) ? x : y,
            );
        final bTime = b.live.map((m) => m.startTime).reduce(
              (x, y) => x.isAfter(y) ? x : y,
            );
        final byActivity = bTime.compareTo(aTime);
        if (byActivity != 0) return byActivity;
      }
      return b.tournament.start.compareTo(a.tournament.start);
    });
    return out;
  }

  LiveMatch? matchById(String id) {
    for (final m in matches) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// True once any match in this tournament has been started or finished.
  bool hasTournamentPlayStarted(String tournamentId) {
    return matchesFor(tournamentId).any((m) {
      if (m.isFriendly) return false;
      return m.status == LiveMatchStatus.live ||
          m.status == LiveMatchStatus.finished ||
          m.playedStartedAt != null;
    });
  }

  /// Auto-generate all fixtures for a category from confirmed entrants.
  /// Returns null on success, or an error message.
  String? generateFixtures(
    String tournamentId,
    LeaderboardCategory category, {
    bool replace = false,
  }) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    if (!t.categories.contains(category)) {
      return '${category.label} is not enabled for this event';
    }

    ensurePlayerCodes(publish: false);
    final regs = confirmedRegistrationsForCategory(tournamentId, category);
    final entrants = _fixtureSideLabels(regs);
    if (entrants.length < 2) {
      return 'Need at least 2 confirmed entrants in ${category.label}';
    }
    if (t.requiresFullGroups) {
      final gErr = GroupSizeRules.incompleteGroupsError(
        groupSize: t.groupSize,
        count: entrants.length,
        allowEmpty: false,
      );
      if (gErr != null) return gErr;
    }

    final existingAuto = matchesForCategory(tournamentId, category)
        .where((m) => m.autoGenerated)
        .toList();
    if (existingAuto.isNotEmpty && !replace) {
      return 'Fixtures already exist — tap Regenerate to replace them';
    }
    if (replace && hasTournamentPlayStarted(tournamentId)) {
      return 'Cannot regenerate after a match has started';
    }
    if (existingAuto.any((m) => m.status == LiveMatchStatus.live)) {
      return 'Cannot regenerate while a match is live in this category';
    }

    matches.removeWhere(
      (m) =>
          m.tournamentId == tournamentId &&
          m.category == category &&
          m.autoGenerated,
    );

    final seeded = [
      for (var i = 0; i < regs.length; i++)
        SeededEntrant(name: entrants[i], seed: regs[i].seed),
    ];
    final plan = scheduleForTournament(
      tournament: t,
      entrants: entrants,
      seededEntrants: seeded,
    );
    if (plan.isEmpty) {
      return 'Could not build a schedule — check format settings and entrants';
    }
    final keyToId = <String, String>{};
    final now = DateTime.now();

    for (final fx in plan) {
      keyToId[fx.key] = _newId('M');
    }

    var playable = 0;
    for (final fx in plan) {
      final id = keyToId[fx.key]!;
      final nextId =
          fx.knockoutNextKey == null ? null : keyToId[fx.knockoutNextKey!];
      final isBye = fx.teamA == 'BYE' || fx.teamB == 'BYE';
      final bothBye = fx.teamA == 'BYE' && fx.teamB == 'BYE';
      final court = (isBye && !bothBye) ? '' : _courtForPlayable(t, playable);
      if (!(isBye && !bothBye)) playable++;
      matches.add(LiveMatch(
        id: id,
        tournamentId: tournamentId,
        teamA: fx.teamA,
        teamB: fx.teamB,
        round: fx.round,
        startTime: now,
        status: (isBye && !bothBye)
            ? LiveMatchStatus.finished
            : LiveMatchStatus.upcoming,
        category: category,
        periodLabel: (isBye && !bothBye) ? 'Walkover' : 'Game 1',
        periods: (isBye && !bothBye)
            ? [
                fx.teamA == 'BYE'
                    ? (0, t.pointsToWin.clamp(1, 99))
                    : (t.pointsToWin.clamp(1, 99), 0),
              ]
            : [],
        autoGenerated: true,
        fixtureOrder: fx.fixtureOrder,
        knockoutNextMatchId: nextId,
        knockoutWinnerToSideA: fx.knockoutWinnerToSideA,
        stage: fx.stage,
        groupId: fx.groupId,
        bestOf: t.bestOf.clamp(1, 7),
        pointsToWin: t.pointsToWin.clamp(1, 99),
        deuceEnabled: t.deuceEnabled,
        deuceCap: t.resolvedDeuceCap,
        deuceDecidingPoint: t.resolvedDeuceCap,
        venue: t.location.trim(),
        venueMapsUrl: t.mapsUrl,
        court: court,
      ));
    }

    notifyListeners();
    _publish();
    return null;
  }

  String? upsertCricketTeam(CricketTeam team) {
    final t = tournamentById(team.tournamentId);
    if (t == null || !t.isCricket) return 'Cricket tournament not found';
    final name = team.name.trim();
    if (name.isEmpty) return 'Team name is required';
    if (team.players.isEmpty) return 'Add at least one player';
    if (team.captainPlayerId == null ||
        !team.players.any((p) => p.id == team.captainPlayerId)) {
      return 'Select a captain from the squad';
    }
    final cfg = t.cricket ?? CricketTournamentConfig();
    if (team.players.length > cfg.maxSquadSize) {
      return 'Squad cannot exceed ${cfg.maxSquadSize} players';
    }
    final idx = cricketTeams.indexWhere((e) => e.id == team.id);
    if (idx >= 0) {
      cricketTeams[idx] = team;
    } else {
      cricketTeams.add(team);
    }
    notifyListeners();
    _publish();
    _logUserAction(
      'cricket_team_upsert',
      folder: 'cricketTeams',
      childId: team.id,
      extra: {'tournamentId': team.tournamentId, 'name': team.name},
    );
    return null;
  }

  void removeCricketTeam(String teamId) {
    cricketTeams.removeWhere((e) => e.id == teamId);
    notifyListeners();
    _publish();
  }

  String? generateCricketFixtures(
    String tournamentId,
    CricketCategory category, {
    bool replace = false,
  }) {
    final t = tournamentById(tournamentId);
    if (t == null || !t.isCricket) return 'Cricket tournament not found';
    final cfg = t.cricket ?? CricketTournamentConfig();
    if (!cfg.categories.contains(category)) {
      return '${category.label} is not enabled for this event';
    }
    final teams = cricketTeamsForCategory(tournamentId, category);
    final entrants = [for (final team in teams) team.displayName];
    if (entrants.length < 2) {
      return 'Need at least 2 teams in ${category.label}';
    }
    final existing = matches
        .where((m) =>
            m.tournamentId == tournamentId &&
            m.autoGenerated &&
            m.cricket?.category == category)
        .toList();
    if (existing.isNotEmpty && !replace) {
      return 'Fixtures already exist — tap Regenerate to replace them';
    }
    if (replace && hasTournamentPlayStarted(tournamentId)) {
      return 'Cannot regenerate after a match has started';
    }
    matches.removeWhere((m) =>
        m.tournamentId == tournamentId &&
        m.autoGenerated &&
        m.cricket?.category == category);

    final seeded = [
      for (final team in teams)
        SeededEntrant(name: team.displayName, seed: team.seed),
    ];
    final plan = scheduleForTournament(
      tournament: t,
      entrants: entrants,
      seededEntrants: seeded,
    );
    if (plan.isEmpty) {
      return 'Could not build a schedule — check format settings and teams';
    }
    final keyToId = <String, String>{};
    final now = DateTime.now();
    for (final fx in plan) {
      keyToId[fx.key] = _newId('M');
    }
    final nameToTeam = {for (final team in teams) team.displayName: team};
    var playable = 0;
    for (final fx in plan) {
      final id = keyToId[fx.key]!;
      final nextId =
          fx.knockoutNextKey == null ? null : keyToId[fx.knockoutNextKey!];
      final isBye = fx.teamA == 'BYE' || fx.teamB == 'BYE';
      final bothBye = fx.teamA == 'BYE' && fx.teamB == 'BYE';
      final pitch = (isBye && !bothBye) ? '' : _courtForPlayable(t, playable);
      if (!(isBye && !bothBye)) playable++;
      final teamA = nameToTeam[fx.teamA];
      final teamB = nameToTeam[fx.teamB];
      matches.add(LiveMatch(
        id: id,
        tournamentId: tournamentId,
        teamA: fx.teamA,
        teamB: fx.teamB,
        round: fx.round,
        startTime: now,
        status: (isBye && !bothBye)
            ? LiveMatchStatus.finished
            : LiveMatchStatus.upcoming,
        periodLabel: (isBye && !bothBye) ? 'Walkover' : 'Innings 1',
        autoGenerated: true,
        fixtureOrder: fx.fixtureOrder,
        knockoutNextMatchId: nextId,
        knockoutWinnerToSideA: fx.knockoutWinnerToSideA,
        stage: fx.stage,
        groupId: fx.groupId,
        venue: t.location.trim(),
        venueMapsUrl: t.mapsUrl,
        court: pitch,
        cricket: CricketMatchState(
          teamAId: teamA?.id,
          teamBId: teamB?.id,
          category: category,
          oversLimit: cfg.resolvedOvers,
          ballsPerOver: cfg.ballsPerOver,
          maxWickets: (cfg.playersPerSide - 1).clamp(1, 10),
          inningsPerSide: cfg.matchFormat.inningsPerSide,
          resultText: (isBye && !bothBye)
              ? (fx.teamA == 'BYE'
                  ? '${fx.teamB} won by walkover'
                  : '${fx.teamA} won by walkover')
              : null,
          winnerSideA: (isBye && !bothBye)
              ? (fx.teamA == 'BYE' ? false : true)
              : null,
        ),
      ));
    }
    notifyListeners();
    _publish();
    return null;
  }

  void startCricketMatch(
    String matchId, {
    required bool teamABatsFirst,
    String? striker,
    String? nonStriker,
    String? bowler,
  }) {
    final m = matchById(matchId);
    if (m == null) return;
    if (!m.canStartPlay) return;
    final t = tournamentById(m.tournamentId);
    final cfg = t?.cricket;
    if (m.cricket == null) {
      if (t == null || !t.isCricket) return;
      m.cricket = CricketMatchState(
        oversLimit: cfg?.resolvedOvers ?? 20,
        ballsPerOver: cfg?.ballsPerOver ?? 6,
        maxWickets: ((cfg?.playersPerSide ?? 11) - 1).clamp(1, 10),
        inningsPerSide: cfg?.matchFormat.inningsPerSide ?? 1,
      );
    }
    final state = m.cricket!;
    if (cfg != null) {
      state.oversLimit = cfg.resolvedOvers;
      state.ballsPerOver = cfg.ballsPerOver;
      state.maxWickets = (cfg.playersPerSide - 1).clamp(1, 10);
      state.inningsPerSide = cfg.matchFormat.inningsPerSide;
    }
    state.innings = [CricketInnings(battingSideA: teamABatsFirst)];
    state.currentInningsIndex = 0;
    state.strikerName = striker;
    state.nonStrikerName = nonStriker;
    state.bowlerName = bowler;
    state.resultText = null;
    state.winnerSideA = null;
    m.status = LiveMatchStatus.live;
    m.playedStartedAt = DateTime.now().toUtc();
    m.periodLabel = 'Innings 1';
    if (t != null && t.status == TournamentStatus.upcoming) {
      t.status = TournamentStatus.live;
    }
    notifyListeners();
    _publish();
  }

  void recordCricketBall(String matchId, CricketBallEvent event) {
    final m = matchById(matchId);
    final state = m?.cricket;
    if (m == null || state == null || m.status != LiveMatchStatus.live) return;
    if (m.playSuspended) {
      m.playSuspended = false;
    }
    if (state.ballsPerOver < 1) state.ballsPerOver = 6;
    if (state.maxWickets < 1) state.maxWickets = 10;
    var inn = state.currentInnings;
    // A fresh innings must accept balls. A zero-ball "closed" flag was
    // swallowing every run button while Finish still worked.
    if (inn.isClosed && inn.ballLog.isEmpty && inn.runs == 0) {
      inn.declared = false;
      inn.allOut = false;
      inn.oversComplete = false;
    }
    if (inn.isClosed) {
      _maybeAdvanceCricketInnings(m);
      if (m.status != LiveMatchStatus.live) return;
      inn = state.currentInnings;
      if (inn.isClosed && inn.ballLog.isEmpty && inn.runs == 0) {
        inn.declared = false;
        inn.allOut = false;
        inn.oversComplete = false;
      }
    }
    if (inn.isClosed) return;
    final closed = CricketScoring.applyBall(
      innings: inn,
      event: event,
      oversLimit: state.oversLimit,
      ballsPerOver: state.ballsPerOver,
      maxWickets: state.maxWickets,
    );
    if (CricketScoring.shouldSwapEnds(event)) {
      final s = state.strikerName;
      state.strikerName = state.nonStrikerName;
      state.nonStrikerName = s;
    }
    _syncCricketCardScores(m);
    if (closed) {
      _maybeAdvanceCricketInnings(m);
    }
    notifyListeners();
    _publish();
  }

  void undoCricketBall(String matchId) {
    final m = matchById(matchId);
    final state = m?.cricket;
    if (m == null || state == null || m.status != LiveMatchStatus.live) return;
    CricketScoring.undoLast(state.currentInnings);
    _syncCricketCardScores(m);
    notifyListeners();
    _publish();
  }

  void declareCricketInnings(String matchId) {
    final m = matchById(matchId);
    final state = m?.cricket;
    if (m == null || state == null || m.status != LiveMatchStatus.live) return;
    state.currentInnings.declared = true;
    _maybeAdvanceCricketInnings(m);
    notifyListeners();
    _publish();
  }

  void endCricketInnings(String matchId) {
    final m = matchById(matchId);
    final state = m?.cricket;
    if (m == null || state == null || m.status != LiveMatchStatus.live) return;
    state.currentInnings.oversComplete = true;
    _maybeAdvanceCricketInnings(m);
    notifyListeners();
    _publish();
  }

  void finishCricketMatch(String matchId) {
    final m = matchById(matchId);
    final state = m?.cricket;
    if (m == null || state == null) return;
    state.resultText = CricketScoring.resultAfterComplete(
      state: state,
      teamA: m.teamA,
      teamB: m.teamB,
    );
    m.status = LiveMatchStatus.finished;
    m.playedEndedAt = DateTime.now().toUtc();
    m.periodLabel = state.resultText ?? 'Finished';
    _syncCricketCardScores(m);
    _onMatchFinished(m);
    notifyListeners();
    _publish();
  }

  void _syncCricketCardScores(LiveMatch m) {
    final state = m.cricket;
    if (state == null) return;
    var a = 0;
    var b = 0;
    for (final inn in state.innings) {
      if (inn.battingSideA) {
        a = inn.runs;
      } else {
        b = inn.runs;
      }
    }
    // Match rules cap scoreA/scoreB at 99. A higher cricket total rejected
    // the whole match write, so the next snapshot wiped the ball.
    m.scoreA = a.clamp(0, 99);
    m.scoreB = b.clamp(0, 99);
  }

  void _maybeAdvanceCricketInnings(LiveMatch m) {
    final state = m.cricket;
    if (state == null) return;
    final inn = state.currentInnings;
    if (!inn.isClosed && !CricketScoring.chaseWon(inn)) return;

    final limited = state.inningsPerSide <= 1;
    if (limited && state.innings.length == 1) {
      state.innings.add(CricketScoring.startChaseInnings(
        first: inn,
        oversLimit: state.oversLimit,
      ));
      state.currentInningsIndex = 1;
      m.periodLabel = 'Innings 2';
      return;
    }
    if (limited && state.innings.length >= 2) {
      finishCricketMatch(m.id);
      return;
    }
    if (state.innings.length < state.inningsPerSide * 2) {
      state.innings.add(CricketInnings(battingSideA: !inn.battingSideA));
      state.currentInningsIndex = state.innings.length - 1;
      m.periodLabel = 'Innings ${state.innings.length}';
      return;
    }
    finishCricketMatch(m.id);
  }


  /// Knockout matches for a category (full KO event, or KO stage only).
  List<LiveMatch> knockoutMatchesFor(
    String tournamentId,
    LeaderboardCategory category,
  ) {
    final t = tournamentById(tournamentId);
    final all = matchesForCategory(tournamentId, category);
    if (t?.format == TournamentFormat.knockout) return List<LiveMatch>.from(all);
    return [
      for (final m in all)
        if (m.stage == MatchStage.knockout) m,
    ];
  }

  /// First-round draw slots in sheet order (position 1…N).
  List<String>? knockoutFirstRoundSlots(
    String tournamentId,
    LeaderboardCategory category,
  ) {
    final rounds = buildBwfBracketRounds(
      knockoutMatchesFor(tournamentId, category),
    );
    if (rounds.isEmpty || rounds.first.isEmpty) return null;
    return [
      for (final m in rounds.first) ...[m.teamA, m.teamB],
    ];
  }

  /// Whether the organizer can still reshuffle first-round positions.
  String? knockoutBracketEditBlockReason(
    String tournamentId,
    LeaderboardCategory category,
  ) {
    final t = tournamentById(tournamentId);
    final user = currentUser;
    if (t == null) return 'Tournament not found';
    if (user == null || t.organizerId != user.id) {
      return 'Only the organizer can edit the bracket';
    }
    final rounds = buildBwfBracketRounds(
      knockoutMatchesFor(tournamentId, category),
    );
    if (rounds.isEmpty || rounds.first.isEmpty) {
      return 'Generate the draw before editing the bracket';
    }
    for (final m in rounds.first) {
      if (m.status == LiveMatchStatus.live) {
        return 'Cannot edit while a first-round match is live';
      }
      if (m.status == LiveMatchStatus.finished && !_isByeWalkoverMatch(m)) {
        return 'Cannot edit after a first-round match has been played';
      }
    }
    for (var r = 1; r < rounds.length; r++) {
      for (final m in rounds[r]) {
        if (m.status == LiveMatchStatus.live) {
          return 'Cannot edit while a later-round match is live';
        }
        if (m.status == LiveMatchStatus.finished &&
            !LiveMatch.isPlaceholderSide(m.teamA) &&
            !LiveMatch.isPlaceholderSide(m.teamB) &&
            m.periods.isNotEmpty) {
          return 'Cannot edit after a later-round match has been played';
        }
      }
    }
    return null;
  }

  /// Apply a new first-round slot order (length = 2 × first-round matches).
  ///
  /// Pairing is consecutive: slots[0] vs slots[1], slots[2] vs slots[3], …
  /// Later rounds are cleared and BYE walkovers are re-advanced.
  String? applyKnockoutFirstRoundSlots({
    required String tournamentId,
    required LeaderboardCategory category,
    required List<String> slots,
  }) {
    final blocked = knockoutBracketEditBlockReason(tournamentId, category);
    if (blocked != null) return blocked;

    final t = tournamentById(tournamentId)!;
    final rounds = buildBwfBracketRounds(
      knockoutMatchesFor(tournamentId, category),
    );
    final first = rounds.first;
    final expected = first.length * 2;
    if (slots.length != expected) {
      return 'Expected $expected draw positions, got ${slots.length}';
    }

    final normalized = [
      for (final raw in slots)
        () {
          final n = raw.trim();
          return n.isEmpty ? 'TBD' : n;
        }(),
    ];

    // Clear later rounds so stale advancers do not linger after a reshuffle.
    for (var r = 1; r < rounds.length; r++) {
      for (final m in rounds[r]) {
        m.teamA = 'TBD';
        m.teamB = 'TBD';
        _clearKnockoutMatchPlayState(m);
        m.court = '';
      }
    }

    var playable = 0;
    for (var i = 0; i < first.length; i++) {
      final m = first[i];
      m.teamA = normalized[i * 2];
      m.teamB = normalized[i * 2 + 1];
      _clearKnockoutMatchPlayState(m);

      final aBye = m.teamA == 'BYE';
      final bBye = m.teamB == 'BYE';
      final isBye = aBye || bBye;
      final bothBye = aBye && bBye;
      if (isBye && !bothBye) {
        m.status = LiveMatchStatus.finished;
        m.periodLabel = 'Walkover';
        m.periods = [
          aBye
              ? (0, t.pointsToWin.clamp(1, 99))
              : (t.pointsToWin.clamp(1, 99), 0),
        ];
        m.court = '';
      } else {
        m.status = LiveMatchStatus.upcoming;
        m.periodLabel = 'Game 1';
        m.periods = [];
        if (!bothBye) {
          if (m.court.trim().isEmpty) {
            m.court = _courtForPlayable(t, playable);
          }
          playable++;
        } else {
          m.status = LiveMatchStatus.finished;
          m.court = '';
        }
      }
    }

    for (final m in first) {
      if (_isByeWalkoverMatch(m)) {
        _advanceKnockoutWinner(m);
      }
    }

    notifyListeners();
    _publish();
    return null;
  }

  bool _isByeWalkoverMatch(LiveMatch m) {
    if (m.status != LiveMatchStatus.finished) return false;
    final aBye = m.teamA.trim() == 'BYE';
    final bBye = m.teamB.trim() == 'BYE';
    return aBye != bBye && m.periodLabel.toLowerCase().contains('walkover');
  }

  void _clearKnockoutMatchPlayState(LiveMatch m) {
    m.scoreA = 0;
    m.scoreB = 0;
    m.periods = [];
    m.pointLog = [];
    m.status = LiveMatchStatus.upcoming;
    m.periodLabel = 'Game 1';
    m.playedStartedAt = null;
    m.playedEndedAt = null;
    m.currentSetStartedAt = null;
    m.setDurationsSeconds = [];
    m.servingPlayerA = null;
    m.receivingPlayerB = null;
    m.initialServerName = null;
    m.initialReceiverName = null;
    m.sideARightPlayer = null;
    m.sideBRightPlayer = null;
  }

  /// Guards against concurrent auto + manual knockout generation creating
  /// duplicate brackets (same pairings, different ids → wrong tap targets).
  bool _knockoutGenLock = false;

  /// Build knockout bracket from group-stage advancers (multistage only).
  String? generateKnockoutStage(
    String tournamentId,
    LeaderboardCategory category,
  ) {
    if (_knockoutGenLock) {
      return 'Knockout generation already in progress';
    }
    _knockoutGenLock = true;
    try {
      return _generateKnockoutStageBody(tournamentId, category);
    } finally {
      _knockoutGenLock = false;
    }
  }

  String? _generateKnockoutStageBody(
    String tournamentId,
    LeaderboardCategory category,
  ) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    if (t.format != TournamentFormat.multistage) {
      return 'Knockout stage is only for Groups + Knockout format';
    }
    if (!t.categories.contains(category)) {
      return '${category.label} is not enabled for this event';
    }

    final groupMatches = matchesForCategory(tournamentId, category)
        .where((m) => m.autoGenerated && m.stage == MatchStage.group)
        .toList();
    if (groupMatches.isEmpty) {
      return 'Generate group-stage fixtures first';
    }
    if (!groupStageComplete(groupMatches)) {
      return 'Finish all group matches before generating knockout';
    }

    final existingKo = matchesForCategory(tournamentId, category)
        .where((m) => m.autoGenerated && m.stage == MatchStage.knockout)
        .toList();
    if (existingKo.isNotEmpty) {
      // A race can create two full brackets. Keep the one with real progress.
      if (_hasDuplicateKnockoutBracket(existingKo)) {
        _repairDuplicateKnockoutBracketsFor(tournamentId, category);
        return 'Duplicate knockout brackets were cleaned up';
      }
      return 'Knockout stage already exists for ${category.label}';
    }

    final groupStandings = computeGroupStandings(
      matches: matchesFor(tournamentId),
      category: category,
      format: TournamentFormat.roundRobin,
    );
    final advancers = pickKnockoutAdvancers(
      groupStandings: groupStandings,
      advanceCount: t.advancePerGroup,
    );
    if (advancers.length < 2) {
      return 'Need at least 2 advancers — check group size and advance count';
    }

    final maxOrder = matchesForCategory(tournamentId, category)
        .fold(0, (max, m) => m.fixtureOrder > max ? m.fixtureOrder : max);
    final plan = scheduleKnockoutFromGroups(
      advancers: advancers,
      orderOffset: maxOrder + 1,
    );

    final keyToId = <String, String>{};
    final now = DateTime.now();
    for (final fx in plan) {
      keyToId[fx.key] = _newId('M');
    }

    var playable = 0;
    for (final fx in plan) {
      final id = keyToId[fx.key]!;
      final nextId =
          fx.knockoutNextKey == null ? null : keyToId[fx.knockoutNextKey!];
      final isBye = fx.teamA == 'BYE' || fx.teamB == 'BYE';
      final bothBye = fx.teamA == 'BYE' && fx.teamB == 'BYE';
      final court = (isBye && !bothBye) ? '' : _courtForPlayable(t, playable);
      if (!(isBye && !bothBye)) playable++;
      matches.add(LiveMatch(
        id: id,
        tournamentId: tournamentId,
        teamA: fx.teamA,
        teamB: fx.teamB,
        round: fx.round,
        startTime: now,
        status: (isBye && !bothBye)
            ? LiveMatchStatus.finished
            : LiveMatchStatus.upcoming,
        category: category,
        periodLabel: (isBye && !bothBye) ? 'Walkover' : 'Game 1',
        periods: (isBye && !bothBye)
            ? [
                fx.teamA == 'BYE'
                    ? (0, t.pointsToWin.clamp(1, 99))
                    : (t.pointsToWin.clamp(1, 99), 0),
              ]
            : [],
        autoGenerated: true,
        fixtureOrder: fx.fixtureOrder,
        knockoutNextMatchId: nextId,
        knockoutWinnerToSideA: fx.knockoutWinnerToSideA,
        stage: MatchStage.knockout,
        bestOf: t.bestOf.clamp(1, 7),
        pointsToWin: t.pointsToWin.clamp(1, 99),
        deuceEnabled: t.deuceEnabled,
        deuceCap: t.resolvedDeuceCap,
        deuceDecidingPoint: t.resolvedDeuceCap,
        venue: t.location.trim(),
        venueMapsUrl: t.mapsUrl,
        court: court,
      ));
    }

    _dedupeMatchesById();
    notifyListeners();
    _publish();
    return null;
  }

  /// True when two knockout brackets were generated (e.g. two Finals).
  /// Placeholder TBD/BYE slots in the same round are not duplicates.
  bool _hasDuplicateKnockoutBracket(List<LiveMatch> knockout) {
    final byRound = <String, int>{};
    for (final m in knockout) {
      byRound[m.round] = (byRound[m.round] ?? 0) + 1;
    }
    if ((byRound['Final'] ?? 0) >= 2) return true;
    if ((byRound['Semi final'] ?? 0) >= 4) return true;
    if ((byRound['Quarter final'] ?? 0) >= 8) return true;
    if ((byRound['Round of 16'] ?? 0) >= 16) return true;
    // Same pairing listed twice in one round (identical regenerate race).
    final pairKeys = <String, int>{};
    for (final m in knockout) {
      if (_isPlaceholderSide(m.teamA) && _isPlaceholderSide(m.teamB)) {
        continue;
      }
      final teams = [m.teamA, m.teamB]..sort();
      final k = '${m.round}|${teams.join('|')}';
      pairKeys[k] = (pairKeys[k] ?? 0) + 1;
    }
    return pairKeys.values.any((c) => c > 1);
  }

  bool _isPlaceholderSide(String name) {
    final n = name.trim();
    return n.isEmpty || n == 'TBD' || n == 'BYE';
  }

  int _knockoutProgressScore(LiveMatch m) {
    var s = 0;
    if (m.status == LiveMatchStatus.finished) s += 20;
    if (m.status == LiveMatchStatus.live) s += 10;
    if (m.teamA != 'TBD' && m.teamA != 'BYE') s += 2;
    if (m.teamB != 'TBD' && m.teamB != 'BYE') s += 2;
    s += m.periods.length * 3;
    s += m.scoreA + m.scoreB;
    return s;
  }

  /// Keep the knockout tree with the most scored/finished matches; drop the rest.
  void _repairDuplicateKnockoutBracketsFor(
    String tournamentId,
    LeaderboardCategory category,
  ) {
    final ko = matches
        .where(
          (m) =>
              m.tournamentId == tournamentId &&
              m.category == category &&
              m.autoGenerated &&
              m.stage == MatchStage.knockout,
        )
        .toList();
    if (ko.length < 2 || !_hasDuplicateKnockoutBracket(ko)) return;

    final byId = {for (final m in ko) m.id: m};
    final parent = <String, String>{};
    String find(String x) {
      parent.putIfAbsent(x, () => x);
      final p = parent[x]!;
      if (p == x) return x;
      return parent[x] = find(p);
    }

    void union(String a, String b) {
      final ra = find(a);
      final rb = find(b);
      if (ra != rb) parent[ra] = rb;
    }

    for (final m in ko) {
      find(m.id);
      final next = m.knockoutNextMatchId;
      if (next != null && byId.containsKey(next)) {
        union(m.id, next);
      }
    }

    final groups = <String, List<LiveMatch>>{};
    for (final m in ko) {
      groups.putIfAbsent(find(m.id), () => []).add(m);
    }

    if (groups.length < 2) {
      // Same graph but duplicated pairings — keep highest-progress per pairing.
      // Never collapse TBD vs TBD placeholders (those are real empty slots).
      final bestByPair = <String, LiveMatch>{};
      final keep = <String>{};
      for (final m in ko) {
        if (_isPlaceholderSide(m.teamA) && _isPlaceholderSide(m.teamB)) {
          keep.add(m.id);
          continue;
        }
        final teams = [m.teamA, m.teamB]..sort();
        final key = '${m.round}|${teams.join('|')}';
        final prev = bestByPair[key];
        if (prev == null ||
            _knockoutProgressScore(m) > _knockoutProgressScore(prev)) {
          bestByPair[key] = m;
        }
      }
      keep.addAll(bestByPair.values.map((m) => m.id));
      matches.removeWhere(
        (m) =>
            m.tournamentId == tournamentId &&
            m.category == category &&
            m.autoGenerated &&
            m.stage == MatchStage.knockout &&
            !keep.contains(m.id),
      );
      return;
    }

    final ranked = groups.values.toList()
      ..sort((a, b) {
        final sa = a.fold<int>(0, (s, m) => s + _knockoutProgressScore(m));
        final sb = b.fold<int>(0, (s, m) => s + _knockoutProgressScore(m));
        return sb.compareTo(sa);
      });
    final keepIds = ranked.first.map((m) => m.id).toSet();
    matches.removeWhere(
      (m) =>
          m.tournamentId == tournamentId &&
          m.category == category &&
          m.autoGenerated &&
          m.stage == MatchStage.knockout &&
          !keepIds.contains(m.id),
    );
  }

  /// Fix any duplicate knockout brackets left over from earlier races.
  void repairDuplicateKnockoutBrackets({bool publish = true}) {
    final keys = <String>{};
    for (final m in matches) {
      if (!m.autoGenerated || m.stage != MatchStage.knockout) continue;
      keys.add('${m.tournamentId}::${m.category.name}');
    }
    var changed = false;
    for (final key in keys) {
      final parts = key.split('::');
      if (parts.length != 2) continue;
      final tid = parts[0];
      final cat = LeaderboardCategoryX.parse(parts[1]);
      final before = matches.length;
      _repairDuplicateKnockoutBracketsFor(tid, cat);
      if (matches.length != before) changed = true;
    }
    _dedupeMatchesById();
    if (changed && publish) {
      notifyListeners();
      _publish();
    }
  }

  void _dedupeMatchesById() {
    final seen = <String>{};
    matches.removeWhere((m) {
      if (seen.contains(m.id)) return true;
      seen.add(m.id);
      return false;
    });
  }

  void _advanceKnockoutWinner(LiveMatch m) {
    final nextId = m.knockoutNextMatchId;
    if (nextId == null) return;
    final aWon = m.sideAWon;
    if (aWon == null) return;

    var winner = aWon ? m.teamA : m.teamB;
    if (winner == 'BYE' || winner == 'TBD') return;

    final next = matchById(nextId);
    if (next == null) return;

    if (m.knockoutWinnerToSideA) {
      next.teamA = winner;
    } else {
      next.teamB = winner;
    }
  }

  void _onMatchFinished(LiveMatch m) {
    _advanceKnockoutWinner(m);
    _maybeAutoGenerateKnockout(m);
    // Court-wise intelligent reschedule (same court only; no delay wording).
    recalculateCourtScheduleAfterCompletion(completedMatchId: m.id);
  }

  /// After the last group match finishes, build QF / SF / Final automatically.
  void _maybeAutoGenerateKnockout(LiveMatch finished) {
    final t = tournamentById(finished.tournamentId);
    if (t == null || t.format != TournamentFormat.multistage) return;
    if (finished.stage != MatchStage.group) return;
    ensureKnockoutStageFor(finished.tournamentId, finished.category);
  }

  /// Create knockout brackets for any multistage category whose groups are
  /// finished but still missing KO fixtures (e.g. groups completed before
  /// auto-gen shipped, or the host never reopened Manage).
  void ensureKnockoutStagesReady() {
    for (final t in List<Tournament>.from(tournaments)) {
      if (t.format != TournamentFormat.multistage) continue;
      for (final cat in t.categories) {
        ensureKnockoutStageFor(t.id, cat);
      }
    }
  }

  /// Returns `true` when a new knockout bracket was created.
  bool ensureKnockoutStageFor(
    String tournamentId,
    LeaderboardCategory category,
  ) {
    final t = tournamentById(tournamentId);
    if (t == null || t.format != TournamentFormat.multistage) return false;

    final groupMatches = matchesForCategory(tournamentId, category)
        .where((m) => m.autoGenerated && m.stage == MatchStage.group)
        .toList();
    if (!groupStageComplete(groupMatches)) return false;

    final hasKnockout = matchesForCategory(tournamentId, category)
        .any((m) => m.autoGenerated && m.stage == MatchStage.knockout);
    if (hasKnockout) return false;

    return generateKnockoutStage(tournamentId, category) == null;
  }

  String addMatch({
    required String tournamentId,
    required String teamA,
    required String teamB,
    required String round,
    required DateTime startTime,
    String court = '',
    String venue = '',
    String venueDetails = '',
    String? venueMapsUrl,
    String? venuePlaceId,
    LeaderboardCategory category = LeaderboardCategory.mensSingles,
    int? bestOf,
    int? pointsToWin,
    bool? deuceEnabled,
    int? deuceCap,
    int? deuceDecidingPoint,
    bool isFriendly = false,
    String? umpireId,
    String? umpireName,
  }) {
    final t = tournamentById(tournamentId);
    final resolvedVenue =
        venue.trim().isNotEmpty ? venue.trim() : (t?.location.trim() ?? '');
    final resolvedDetails = venueDetails.trim();
    final resolvedMaps =
        (venueMapsUrl != null && venueMapsUrl.trim().isNotEmpty)
            ? venueMapsUrl.trim()
            : t?.mapsUrl;
    final resolvedPlaceId =
        venuePlaceId != null && venuePlaceId.trim().isNotEmpty
            ? venuePlaceId.trim()
            : null;

    final resolvedBestOf = (bestOf ?? t?.bestOf ?? 3).clamp(1, 7);
    final resolvedPoints = (pointsToWin ?? t?.pointsToWin ?? 21).clamp(1, 99);
    final resolvedDeuceOn = deuceEnabled ?? t?.deuceEnabled ?? true;
    var resolvedCap = (deuceCap ?? t?.deuceCap ?? 30).clamp(1, 99);
    var resolvedDeciding =
        (deuceDecidingPoint ?? t?.deuceCap ?? resolvedCap).clamp(1, 99);
    if (resolvedCap < resolvedPoints) resolvedCap = resolvedPoints;
    if (resolvedDeciding < resolvedPoints) resolvedDeciding = resolvedPoints;

    final id = _newId('M');
    final cricket = t != null && t.isCricket;
    final cfg = t?.cricket ?? CricketTournamentConfig();
    matches.add(LiveMatch(
      id: id,
      tournamentId: tournamentId,
      teamA: teamA,
      teamB: teamB,
      round: round,
      startTime: startTime,
      court: court.trim().isNotEmpty
          ? court.trim()
          : (cricket
              ? (t.pitchLabels.first)
              : (t?.courtLabels.first ?? 'Court 1')),
      venue: resolvedVenue,
      venueDetails: resolvedDetails,
      venueMapsUrl: resolvedMaps,
      venuePlaceId: resolvedPlaceId,
      status: LiveMatchStatus.upcoming,
      category: category,
      periodLabel: cricket ? 'Innings 1' : 'Game 1',
      bestOf: resolvedBestOf,
      pointsToWin: resolvedPoints,
      deuceEnabled: resolvedDeuceOn,
      deuceCap: resolvedCap,
      deuceDecidingPoint: resolvedDeciding,
      isFriendly: isFriendly,
      umpireId: umpireId,
      umpireName: umpireName,
      cricket: cricket
          ? CricketMatchState(
              oversLimit: cfg.resolvedOvers,
              ballsPerOver: cfg.ballsPerOver,
              maxWickets: (cfg.playersPerSide - 1).clamp(1, 10),
              inningsPerSide: cfg.matchFormat.inningsPerSide,
            )
          : null,
    ));
    notifyListeners();
    _publish();
    return id;
  }

  /// Add an umpire to a tournament roster. Returns umpire id or null.
  String? addTournamentUmpire(String tournamentId, String name) {
    final t = tournamentById(tournamentId);
    if (t == null) return null;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final id = _newId('U');
    t.umpires.add(TournamentUmpire(id: id, name: trimmed));
    notifyListeners();
    _publish();
    return id;
  }

  /// Rename an umpire and refresh denormalized names on assigned matches.
  String? updateTournamentUmpire(
    String tournamentId,
    String umpireId,
    String name,
  ) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Enter an umpire name';
    TournamentUmpire? ump;
    for (final u in t.umpires) {
      if (u.id == umpireId) {
        ump = u;
        break;
      }
    }
    if (ump == null) return 'Umpire not found';
    ump.name = trimmed;
    for (final m in matchesFor(tournamentId)) {
      if (m.umpireId == umpireId) m.umpireName = trimmed;
    }
    notifyListeners();
    _publish();
    return null;
  }

  /// Remove umpire from roster and clear assignments on matches.
  String? removeTournamentUmpire(String tournamentId, String umpireId) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    final before = t.umpires.length;
    t.umpires.removeWhere((u) => u.id == umpireId);
    if (t.umpires.length == before) return 'Umpire not found';
    for (final m in matchesFor(tournamentId)) {
      if (m.umpireId == umpireId) {
        m.umpireId = null;
        m.umpireName = null;
      }
    }
    notifyListeners();
    _publish();
    return null;
  }

  /// Assign / clear umpire on a match. Only allowed before the match starts.
  String? assignMatchUmpire(String matchId, {String? umpireId}) {
    final m = matchById(matchId);
    if (m == null) return 'Match not found';
    if (m.status != LiveMatchStatus.upcoming) {
      return 'Umpire can only be changed before the match starts';
    }
    if (umpireId == null || umpireId.isEmpty) {
      m.umpireId = null;
      m.umpireName = null;
      notifyListeners();
      _publish();
      return null;
    }
    final t = tournamentById(m.tournamentId);
    if (t == null) return 'Tournament not found';
    TournamentUmpire? ump;
    for (final u in t.umpires) {
      if (u.id == umpireId) {
        ump = u;
        break;
      }
    }
    if (ump == null) return 'Umpire not found';
    m.umpireId = ump.id;
    m.umpireName = ump.name;
    notifyListeners();
    _publish();
    return null;
  }

  /// Station an umpire on a court. Upcoming matches on that court are assigned
  /// to them; they are cleared from upcoming matches on other courts.
  String? setUmpireAssignedCourt({
    required String tournamentId,
    required String umpireId,
    String? court,
  }) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    TournamentUmpire? ump;
    for (final u in t.umpires) {
      if (u.id == umpireId) {
        ump = u;
        break;
      }
    }
    if (ump == null) return 'Umpire not found';
    final labels = t.courtLabels;
    final next = (court ?? '').trim();
    if (next.isNotEmpty && !labels.contains(next)) {
      return 'Pick one of this tournament\'s courts';
    }
    ump.assignedCourt = next;
    var assigned = 0;
    var cleared = 0;
    for (final m in matchesFor(tournamentId)) {
      if (m.status != LiveMatchStatus.upcoming) continue;
      if (next.isNotEmpty && m.court.trim() == next) {
        m.umpireId = ump.id;
        m.umpireName = ump.name;
        assigned++;
      } else if (m.umpireId == umpireId &&
          (next.isEmpty || m.court.trim() != next)) {
        m.umpireId = null;
        m.umpireName = null;
        cleared++;
      }
    }
    notifyListeners();
    _publish();
    if (next.isEmpty) {
      return cleared > 0
          ? 'Court cleared. Unassigned from $cleared upcoming match${cleared == 1 ? '' : 'es'}.'
          : null;
    }
    return 'Stationed on $next'
        '${assigned > 0 ? ' · $assigned upcoming match${assigned == 1 ? '' : 'es'} assigned' : ''}';
  }

  /// Shuffle upcoming matches across the umpire roster.
  /// Umpires stationed on a court keep that court's matches; the rest are
  /// spread evenly at random.
  String? randomAssignMatchUmpires(String tournamentId) {
    final t = tournamentById(tournamentId);
    if (t == null) return 'Tournament not found';
    if (t.umpires.isEmpty) {
      return 'Add umpires before generating assignments';
    }
    final pool = matchesFor(tournamentId)
        .where(
          (m) =>
              m.status == LiveMatchStatus.upcoming &&
              m.teamA != 'BYE' &&
              m.teamB != 'BYE',
        )
        .toList();
    if (pool.isEmpty) return 'No upcoming matches to assign';

    final rng = Random();
    final umps = List<TournamentUmpire>.from(t.umpires)..shuffle(rng);
    final byCourt = <String, TournamentUmpire>{};
    for (final u in umps) {
      final court = u.assignedCourt.trim();
      if (court.isNotEmpty) byCourt.putIfAbsent(court, () => u);
    }
    final leftover = <LiveMatch>[];
    for (final m in pool) {
      final stationed = byCourt[m.court.trim()];
      if (stationed != null) {
        m.umpireId = stationed.id;
        m.umpireName = stationed.name;
      } else {
        leftover.add(m);
      }
    }
    leftover.shuffle(rng);
    final rotator =
        umps.where((u) => !u.hasAssignedCourt).toList(growable: false);
    final cycle = rotator.isNotEmpty ? rotator : umps;
    for (var i = 0; i < leftover.length; i++) {
      final u = cycle[i % cycle.length];
      leftover[i].umpireId = u.id;
      leftover[i].umpireName = u.name;
    }
    notifyListeners();
    _publish();
    return 'Assigned ${pool.length} match${pool.length == 1 ? '' : 'es'} '
        'across ${umps.length} umpire${umps.length == 1 ? '' : 's'}';
  }

  List<LiveMatch> matchesForUmpire(String tournamentId, String umpireId) {
    final tid = normalizeEntityId(tournamentId);
    final uid = normalizeEntityId(umpireId);
    final list = matches
        .where(
          (m) =>
              normalizeEntityId(m.tournamentId) == tid &&
              normalizeEntityId(m.umpireId) == uid,
        )
        .toList();
    list.sort((a, b) {
      final byStatus = a.status.index.compareTo(b.status.index);
      if (byStatus != 0) return byStatus;
      return a.fixtureOrder.compareTo(b.fixtureOrder);
    });
    return list;
  }

  void startMatch(
    String matchId, {
    int? bestOf,
    int? pointsToWin,
    bool? deuceEnabled,
    int? deuceCap,
    int? deuceDecidingPoint,
    bool? serverSideA,
    String? servingPlayerA,
    String? receivingPlayerB,
  }) {
    final m = matchById(matchId);
    if (m == null) return;
    // Knockout slots with TBD/BYE are not playable until both sides advance.
    if (!m.hasDecidedSides) return;
    if (bestOf != null) m.bestOf = bestOf.clamp(1, 7);
    if (pointsToWin != null) {
      m.pointsToWin = pointsToWin.clamp(1, 99);
    }
    if (deuceEnabled != null) m.deuceEnabled = deuceEnabled;
    if (m.deuceEnabled) {
      final points = m.pointsToWin;
      var cap = (deuceCap ?? m.deuceCap).clamp(1, 99);
      var deciding = (deuceDecidingPoint ?? m.deuceDecidingPoint).clamp(1, 99);
      if (cap < points) cap = points;
      if (deciding < points) deciding = points;
      m.deuceCap = cap;
      m.deuceDecidingPoint = deciding;
    }

    final opensServeA = serverSideA ?? true;
    m.serverSideAInitial = opensServeA;

    String? serverName = servingPlayerA;
    String? receiverName = receivingPlayerB;

    if (m.isDoublesMatch) {
      final aPlayers = m.sideAPlayers;
      final bPlayers = m.sideBPlayers;
      if (opensServeA) {
        serverName = serverName != null && aPlayers.contains(serverName)
            ? serverName
            : aPlayers.first;
        receiverName = receiverName != null && bPlayers.contains(receiverName)
            ? receiverName
            : bPlayers.first;
      } else {
        serverName = serverName != null && bPlayers.contains(serverName)
            ? serverName
            : bPlayers.first;
        receiverName = receiverName != null && aPlayers.contains(receiverName)
            ? receiverName
            : aPlayers.first;
      }
      m.initialServerName = serverName;
      m.initialReceiverName = receiverName;
      m.servingPlayerA = opensServeA ? serverName : null;
      m.receivingPlayerB = opensServeA ? receiverName : null;
    } else {
      m.initialServerName = opensServeA ? m.teamA : m.teamB;
      m.initialReceiverName = opensServeA ? m.teamB : m.teamA;
      m.servingPlayerA = null;
      m.receivingPlayerB = null;
    }

    final serve = initialServeState(
      match: m,
      serverSideA: opensServeA,
      servingPlayer: m.initialServerName,
      receivingPlayer: m.initialReceiverName,
    );
    _writeServeState(m, serve);

    final now = DateTime.now().toUtc();
    m.status = LiveMatchStatus.live;
    m.periodLabel =
        m.periods.isEmpty ? 'Game 1' : 'Game ${m.periods.length + 1}';
    m.playedStartedAt ??= now;
    m.playedEndedAt = null;
    m.currentSetStartedAt ??= now;
    if (m.periods.isEmpty) {
      m.pointLog.clear();
    }
    final t = tournamentById(m.tournamentId);
    if (t != null && t.status == TournamentStatus.upcoming) {
      t.status = TournamentStatus.live;
    }
    notifyListeners();
    _publish();
  }

  void _writeServeState(LiveMatch m, BwfServeState serve) {
    m.serverSideA = serve.serverSideA;
    m.sideARightPlayer = serve.sideARightPlayer;
    m.sideBRightPlayer = serve.sideBRightPlayer;
    if (m.isDoublesMatch) {
      m.servingPlayerA = serve.currentServerName(m);
      m.receivingPlayerB = serve.currentReceiverName(m);
    }
  }

  void _syncServeFromLog(LiveMatch m) {
    _writeServeState(m, recomputeServeState(m));
  }

  bool canUndoPoint(String matchId) {
    final m = matchById(matchId);
    if (m == null || m.status != LiveMatchStatus.live) return false;
    final game = m.currentSetNumber;
    return m.pointLog.any((e) => e.gameNumber == game);
  }

  /// Rally sides for the current game (for BWF serve inference).
  List<bool> pointHistoryFor(String matchId) {
    final m = matchById(matchId);
    if (m == null) return const [];
    final game = m.currentSetNumber;
    return [
      for (final e in m.pointLog)
        if (e.gameNumber == game) e.sideA,
    ];
  }

  /// Full timestamped scoring log for the umpire history panel.
  List<MatchPointEvent> scoringPointLogFor(String matchId) =>
      List<MatchPointEvent>.from(matchById(matchId)?.pointLog ?? const []);

  /// Umpire in-match controls. Ignored once the match is finished.
  /// Each call stamps a notice the spectator screen animates.
  void changeShuttle(String matchId) => _touchUmpireMatch(matchId, (m) {
        m.shuttleNumber = (m.shuttleNumber + 1).clamp(1, 99);
        _stampNotice(m, 'shuttle', 'Shuttle change  ·  #${m.shuttleNumber}');
      });

  void logShuttleTube(String matchId) => _touchUmpireMatch(matchId, (m) {
        final box = m.tubesPerBox.clamp(1, 12);
        m.tubesPerBox = box;
        m.tubeNumber = m.tubeNumber >= box ? 1 : m.tubeNumber + 1;
        _stampNotice(m, 'tube', 'New tube  ·  ${m.tubeNumber}/$box');
      });

  void setShuttleSpec(
    String matchId, {
    required String model,
    required int speed,
  }) =>
      _touchUmpireMatch(matchId, (m) {
        final name = model.trim();
        if (name.isNotEmpty) m.shuttleModel = name;
        m.shuttleSpeed = speed.clamp(70, 82);
        _stampNotice(
          m,
          'shuttle',
          'Shuttle  ·  ${m.shuttleModel} · Speed ${m.shuttleSpeed}',
        );
      });

  /// Ends the match as a walkover for [winnerIsA]. Remaining games are awarded
  /// to the winner so knockout and standings advance correctly.
  void awardWalkover(String matchId, {required bool winnerIsA}) {
    final m = matchById(matchId);
    if (m == null || m.status == LiveMatchStatus.finished) return;
    final now = DateTime.now().toUtc();
    m.playedStartedAt ??= now;
    m.scoreA = 0;
    m.scoreB = 0;
    m.currentSetStartedAt = null;
    m.timeoutUntil = null;
    m.timeoutLabel = '';
    m.playSuspended = false;
    while (!m.matchWonByGames) {
      m.periods.add(
        winnerIsA ? (m.pointsToWin, 0) : (0, m.pointsToWin),
      );
      m.setDurationsSeconds.add(1);
    }
    m.status = LiveMatchStatus.finished;
    m.periodLabel = 'Walkover';
    m.playedEndedAt = now;
    final winner = winnerIsA ? m.teamA : m.teamB;
    _stampNotice(m, 'walkover', 'Walkover  ·  $winner');
    _onMatchFinished(m);
    notifyListeners();
    _publish();
  }

  void summonReferee(String matchId, String reason) =>
      _touchUmpireMatch(matchId, (m) {
        final call = reason.trim();
        m.refereeAssist = call;
        _stampNotice(m, 'referee', 'Referee called  ·  $call');
      });

  void recordSanction(
    String matchId, {
    required String side,
    required String kind,
  }) =>
      _touchUmpireMatch(matchId, (m) {
        m.sanctionCount = (m.sanctionCount + 1).clamp(0, 99);
        m.lastSanction = '$kind · $side';
        _stampNotice(m, 'sanction', 'Sanction  ·  $kind · $side');
      });

  void setPlaySuspended(String matchId, {required bool suspended}) =>
      _touchUmpireMatch(matchId, (m) {
        m.playSuspended = suspended;
        _stampNotice(
          m,
          suspended ? 'suspend' : 'resume',
          suspended ? 'Play suspended' : 'Play resumed',
        );
      });

  /// Injury (2 min) or interval timeout. The end time is shared so every
  /// spectator screen counts down together.
  void startMatchTimeout(
    String matchId, {
    required int seconds,
    required String label,
  }) =>
      _touchUmpireMatch(matchId, (m) {
        final total = seconds.clamp(1, 600);
        final mins = total ~/ 60;
        final secs = (total % 60).toString().padLeft(2, '0');
        m.timeoutUntil = DateTime.now().add(Duration(seconds: total));
        m.timeoutLabel = label;
        _stampNotice(
          m,
          label == 'Injury' ? 'injury' : 'timeout',
          '$label  ·  $mins:$secs',
        );
      });

  void clearMatchTimeout(String matchId) {
    final current = matchById(matchId);
    if (current == null || current.timeoutUntil == null) return;
    _touchUmpireMatch(matchId, (m) {
      m.timeoutUntil = null;
      m.timeoutLabel = '';
      _stampNotice(m, 'resume', 'Play resumes');
    });
  }

  static const _actionLogCap = 60;

  void _stampNotice(LiveMatch m, String kind, String text) {
    m.noticeKind = kind;
    m.noticeText = text;
    m.noticeAt = DateTime.now();
    m.actionLog.add(UmpireActionEvent(
      at: DateTime.now().toUtc(),
      kind: kind,
      text: text,
    ));
    if (m.actionLog.length > _actionLogCap) {
      m.actionLog.removeRange(0, m.actionLog.length - _actionLogCap);
    }
  }

  /// Umpire calls across the given tournaments, newest first.
  List<(LiveMatch, UmpireActionEvent)> umpireActivityFor(
    Iterable<String> tournamentIds,
  ) {
    final ids = tournamentIds.toSet();
    final list = [
      for (final m in matches)
        if (ids.contains(m.tournamentId))
          for (final e in m.actionLog) (m, e),
    ];
    list.sort((a, b) => b.$2.at.compareTo(a.$2.at));
    return list;
  }

  void _touchUmpireMatch(String matchId, void Function(LiveMatch m) change) {
    final m = matchById(matchId);
    if (m == null || m.status == LiveMatchStatus.finished) return;
    change(m);
    notifyListeners();
    _publish();
  }

  /// Organizer taps +1 / −1 — this is what drives live scores on every screen.
  /// Reaching a completed set under the match's points/deuce rules pauses for
  /// Next Set / Finish; reaching [LiveMatch.gamesToWin] finishes the match.
  void addPoint(String matchId, {required bool toA, int amount = 1}) {
    final m = matchById(matchId);
    if (m == null || m.status != LiveMatchStatus.live || m.playSuspended) {
      return;
    }
    final cap = m.maxSetPoints;
    if (toA) {
      m.scoreA = (m.scoreA + amount).clamp(0, cap);
    } else {
      m.scoreB = (m.scoreB + amount).clamp(0, cap);
    }
    if (amount > 0) {
      final beforeServe = BwfServeState(
        serverSideA: m.serverSideA,
        sideARightPlayer: m.sideARightPlayer,
        sideBRightPlayer: m.sideBRightPlayer,
      );
      final scorer = _rallyScorerName(
        match: m,
        serve: beforeServe,
        pointToA: toA,
      );
      m.pointLog.add(MatchPointEvent(
        at: DateTime.now().toUtc(),
        sideA: toA,
        scoreA: m.scoreA,
        scoreB: m.scoreB,
        gameNumber: m.currentSetNumber,
        scorerName: scorer,
      ));
      final next = applyRallyToServe(
        before: beforeServe,
        match: m,
        pointToA: toA,
      );
      _writeServeState(m, next);
      _trimPointLog(m);
      ScoringSound.playPoint();
    } else if (amount < 0) {
      final game = m.currentSetNumber;
      for (var i = m.pointLog.length - 1; i >= 0; i--) {
        final e = m.pointLog[i];
        if (e.gameNumber == game && e.sideA == toA) {
          m.pointLog.removeAt(i);
          break;
        }
      }
      _syncServeFromLog(m);
    }
    if (amount > 0 && m.currentGameComplete) {
      // Leave scores on the board so the scoreboard can show Set / Match
      // complete overlays; organizer confirms with Next Set / Finish Match.
      notifyListeners();
      _publish();
      return;
    }
    notifyListeners();
    _publish();
  }

  /// Who “won” the rally for the shuttle badge (doubles: that partner).
  String _rallyScorerName({
    required LiveMatch match,
    required BwfServeState serve,
    required bool pointToA,
  }) {
    if (!match.isDoublesMatch) {
      return pointToA ? match.teamA : match.teamB;
    }
    // Serving side keeps serve → current server scored.
    // Receiving side wins → receiver scored (service over).
    if (serve.serverSideA == pointToA) {
      return serve.currentServerName(match) ??
          (pointToA ? match.sideAPlayers.first : match.sideBPlayers.first);
    }
    return serve.currentReceiverName(match) ??
        (pointToA ? match.sideAPlayers.first : match.sideBPlayers.first);
  }

  /// Keep the rally log from blowing up phone memory / RTDB payloads — that
  /// freeze is what users saw as a crash back to 0–0–0.
  static const _pointLogCap = 180;

  void _trimPointLog(LiveMatch m) {
    if (m.pointLog.length <= _pointLogCap) return;
    final game = m.currentSetNumber;
    final current = [
      for (final e in m.pointLog)
        if (e.gameNumber == game) e,
    ];
    final older = [
      for (final e in m.pointLog)
        if (e.gameNumber != game) e,
    ];
    final keepOlder = (_pointLogCap - current.length).clamp(0, older.length);
    m.pointLog
      ..clear()
      ..addAll(older.sublist(older.length - keepOlder))
      ..addAll(current);
  }

  void undoPoint(String matchId) {
    final m = matchById(matchId);
    if (m == null || m.status != LiveMatchStatus.live) return;
    final game = m.currentSetNumber;
    var idx = -1;
    for (var i = m.pointLog.length - 1; i >= 0; i--) {
      if (m.pointLog[i].gameNumber == game) {
        idx = i;
        break;
      }
    }
    if (idx < 0) return;
    final toA = m.pointLog[idx].sideA;
    m.pointLog.removeAt(idx);
    final cap = m.maxSetPoints;
    if (toA) {
      m.scoreA = (m.scoreA - 1).clamp(0, cap);
    } else {
      m.scoreB = (m.scoreB - 1).clamp(0, cap);
    }
    _syncServeFromLog(m);
    notifyListeners();
    _publish();
  }

  /// Change ends — players swap court sides; scores and serve stay with them.
  String? swapCourtSides(String matchId) {
    final m = matchById(matchId);
    if (m == null) return 'Match not found';
    if (m.status == LiveMatchStatus.finished) {
      return 'Finished matches cannot change sides';
    }
    if (!m.hasDecidedSides) {
      return 'Both sides must be set before changing ends';
    }

    final teamA = m.teamA;
    m.teamA = m.teamB;
    m.teamB = teamA;

    final scoreA = m.scoreA;
    m.scoreA = m.scoreB;
    m.scoreB = scoreA;

    m.periods = [
      for (final p in m.periods) (p.$2, p.$1),
    ];

    final rightA = m.sideARightPlayer;
    m.sideARightPlayer = m.sideBRightPlayer;
    m.sideBRightPlayer = rightA;

    m.serverSideA = !m.serverSideA;
    m.serverSideAInitial = !m.serverSideAInitial;

    m.pointLog = [
      for (final e in m.pointLog)
        MatchPointEvent(
          at: e.at,
          sideA: !e.sideA,
          scoreA: e.scoreB,
          scoreB: e.scoreA,
          gameNumber: e.gameNumber,
          scorerName: e.scorerName,
        ),
    ];

    _syncServeFromLog(m);
    notifyListeners();
    _publish();
    return null;
  }

  /// Flip who serves without moving players — umpire correction.
  String? toggleServe(String matchId) {
    final m = matchById(matchId);
    if (m == null) return 'Match not found';
    if (m.status != LiveMatchStatus.live) {
      return 'Serve can only be toggled while the match is live';
    }
    if (!m.hasDecidedSides) return 'Both sides must be set first';
    m.serverSideA = !m.serverSideA;
    notifyListeners();
    _publish();
    return null;
  }

  void setPeriodLabel(String matchId, String label) {
    final m = matchById(matchId);
    if (m == null) return;
    m.periodLabel = label;
    notifyListeners();
    _publish();
  }

  void closePeriod(String matchId) {
    final m = matchById(matchId);
    if (m == null || m.status != LiveMatchStatus.live) return;
    if (m.scoreA == 0 && m.scoreB == 0) return;
    final now = DateTime.now().toUtc();
    final setStart = m.currentSetStartedAt ?? m.playedStartedAt ?? now;
    var setSecs = now.difference(setStart).inSeconds;
    if (setSecs < 1) setSecs = 1;
    m.setDurationsSeconds.add(setSecs);
    m.periods.add((m.scoreA, m.scoreB));

    if (m.gamesA >= m.gamesToWin || m.gamesB >= m.gamesToWin) {
      // Keep final-set scores visible for the match-complete banner.
      m.status = LiveMatchStatus.finished;
      m.periodLabel = 'Match over';
      m.playedEndedAt = now;
      m.currentSetStartedAt = null;
      _onMatchFinished(m);
    } else {
      m.scoreA = 0;
      m.scoreB = 0;
      m.periodLabel = 'Game ${m.periods.length + 1}';
      m.currentSetStartedAt = now;
      final last = m.periods.last;
      final serve = serveStateForNextGame(
        match: m,
        previousGameWonByA: last.$1 > last.$2,
      );
      _writeServeState(m, serve);
    }
    notifyListeners();
    _publish();
  }

  void finishMatch(String matchId) {
    final m = matchById(matchId);
    if (m == null) return;
    final now = DateTime.now().toUtc();
    if (m.scoreA != 0 || m.scoreB != 0) {
      final setStart = m.currentSetStartedAt ?? m.playedStartedAt ?? now;
      var setSecs = now.difference(setStart).inSeconds;
      if (setSecs < 1) setSecs = 1;
      m.setDurationsSeconds.add(setSecs);
      m.periods.add((m.scoreA, m.scoreB));
      m.scoreA = 0;
      m.scoreB = 0;
      m.currentSetStartedAt = null;
    }
    // Round of 16 (and other best-of-3) matches must reach gamesToWin.
    if (!m.matchWonByGames && m.bestOf >= 3) {
      // Keep playing — do not force-finish short of a best-of series.
      if (m.periods.isNotEmpty) {
        m.periodLabel = 'Game ${m.periods.length + 1}';
        m.currentSetStartedAt ??= now;
      }
      notifyListeners();
      _publish();
      return;
    }
    m.status = LiveMatchStatus.finished;
    m.periodLabel = 'Match over';
    m.playedStartedAt ??= now;
    m.playedEndedAt = now;
    m.currentSetStartedAt = null;
    _onMatchFinished(m);
    notifyListeners();
    _publish();
  }

  // ------------------------------------------------------------------
  // Cross-tab sync
  // ------------------------------------------------------------------

  Future<bool>? _remoteWrite;

  void _publish() {
    if (_applyingRemote) {
      _publishQueued = true;
      return;
    }
    _revision++;
    _cacheLocalSnapshot();
    _publishRemote();
  }

  /// Waits until the latest registration write has reached the server.
  /// Checkout uses this so Razorpay opens only after the entry is saved.
  Future<bool> flushRemoteWrites() async {
    _publish();
    final pending = _remoteWrite;
    if (pending != null && !await pending) return false;
    if (!LiveBackend.instance.isReady) return !_publishQueued;
    return true;
  }

  /// Reload cache. RTDB still owns live updates; other tabs ignore this once
  /// Firebase is connected. Without it, a crashed tab comes back as `0 0 0`.
  void _cacheLocalSnapshot() {
    if (tournaments.isEmpty && matches.isEmpty) return;
    try {
      final payload = <String, dynamic>{
        'revision': _revision,
        'tournaments': [
          for (final t in tournaments) _encodeTournament(t),
        ],
        'matches': [
          for (final m in matches) _encodeMatch(m),
        ],
        'registrations': [
          for (final r in registrations) _encodeRegistration(r),
        ],
        'cricketTeams': [
          for (final t in cricketTeams) t.toJson(),
        ],
        'posts': [
          for (final p in posts) _encodePost(p),
        ],
      };
      final raw = jsonEncode(payload);
      _lastAppliedRaw = raw;
      LiveSync.write(raw);
    } catch (e) {
      debugPrint('sports1 live: local cache write failed → $e');
    }
  }

  // ------------------------------------------------------------------
  // Realtime Database sync
  // ------------------------------------------------------------------

  String _registrationKey(Registration r) =>
      '${r.tournamentId}__${r.userId}__${r.category.name}';

  /// Codes already used by players/partners in [tournamentId].
  Set<String> _usedPlayerCodes(String tournamentId) {
    final used = <String>{};
    for (final r in registrations) {
      if (r.tournamentId != tournamentId) continue;
      if (r.playerCode.trim().isNotEmpty) used.add(r.playerCode.trim());
      final partner = (r.partnerCode ?? '').trim();
      if (partner.isNotEmpty) used.add(partner);
    }
    return used;
  }

  /// Stable-then-unique 4-digit code for a registration slot or partner.
  String _allocatePlayerCode(String tournamentId, String salt, Set<String> used) {
    var hash = 0;
    for (final unit in '$tournamentId|$salt'.codeUnits) {
      hash = (hash * 33 + unit) & 0x7fffffff;
    }
    for (var i = 0; i < 10000; i++) {
      final code = ((hash + i) % 10000).toString().padLeft(4, '0');
      if (used.add(code)) return code;
    }
    // Extremely unlikely: tournament already has 10000 codes.
    final fallback = _rng.nextInt(10000).toString().padLeft(4, '0');
    used.add(fallback);
    return fallback;
  }

  void _assignCodesToRegistration(Registration r, Set<String> used) {
    if (r.playerCode.trim().isEmpty) {
      r.playerCode = _allocatePlayerCode(
        r.tournamentId,
        '${r.userId}|${r.category.name}|player',
        used,
      );
    } else {
      used.add(r.playerCode.trim());
    }
    final partner = (r.partnerName ?? '').trim();
    if (r.category.isDoubles && partner.isNotEmpty) {
      if ((r.partnerCode ?? '').trim().isEmpty) {
        r.partnerCode = _allocatePlayerCode(
          r.tournamentId,
          '${r.userId}|${r.category.name}|partner|$partner',
          used,
        );
      } else {
        used.add(r.partnerCode!.trim());
      }
    }
  }

  /// Backfill missing 4-digit codes and rewrite draw labels that still use
  /// bare names. Safe to call after remote sync.
  void ensurePlayerCodes({bool publish = true}) {
    final byTournament = <String, List<Registration>>{};
    for (final r in registrations) {
      byTournament.putIfAbsent(r.tournamentId, () => []).add(r);
    }
    var changed = false;
    for (final entry in byTournament.entries) {
      final used = <String>{};
      for (final r in entry.value) {
        final beforePlayer = r.playerCode;
        final beforePartner = r.partnerCode;
        _assignCodesToRegistration(r, used);
        if (r.playerCode != beforePlayer || r.partnerCode != beforePartner) {
          changed = true;
        }
      }
      if (_syncDrawLabelsForTournament(entry.key)) changed = true;
    }
    if (!changed) return;
    notifyListeners();
    if (publish) _publish();
  }

  /// Side label without legacy ` - ####` suffixes.
  String _bareDisplayName(Registration r) => r.displayName;

  /// Match-sheet labels for a category roster.
  ///
  /// When two entrants share the same display name, append their unique
  /// player code (`Yash Dubal - 1042`) so fixtures and leaderboards keep
  /// them distinct. Unique names stay bare.
  List<String> _fixtureSideLabels(List<Registration> regs) {
    final counts = <String, int>{};
    for (final r in regs) {
      final key = r.displayName.toLowerCase();
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return [
      for (final r in regs)
        if ((counts[r.displayName.toLowerCase()] ?? 0) > 1 &&
            r.playerCode.trim().isNotEmpty)
          '${r.displayName} - ${r.playerCode.trim()}'
        else
          r.displayName,
    ];
  }

  String _preferredSideLabel(Registration r, List<Registration> peers) {
    final sameName = peers
        .where(
          (o) => o.displayName.toLowerCase() == r.displayName.toLowerCase(),
        )
        .length;
    if (sameName > 1 && r.playerCode.trim().isNotEmpty) {
      return '${r.displayName} - ${r.playerCode.trim()}';
    }
    return r.displayName;
  }

  /// Normalize `teamA`/`teamB` labels. Keep player codes when two entrants
  /// share a name; otherwise prefer bare `First Last` labels.
  bool _syncDrawLabelsForTournament(String tournamentId) {
    final byCategory = <LeaderboardCategory, List<Registration>>{};
    for (final r in registrations) {
      if (r.tournamentId != tournamentId) continue;
      byCategory.putIfAbsent(r.category, () => []).add(r);
    }

    String? labeledSide(LeaderboardCategory category, String side) {
      final raw = side.trim();
      if (raw.isEmpty || raw == 'BYE' || raw == 'TBD') return null;

      final list = byCategory[category] ?? const [];
      final stripped = PlayerLabel.bareSide(raw);
      final code = PlayerLabel.codeOf(raw);
      if (code != null) {
        for (final r in list) {
          if (r.playerCode.trim() == code) {
            final want = _preferredSideLabel(r, list);
            return want == raw ? null : want;
          }
        }
      }
      final exact = [
        for (final r in list)
          if (PlayerLabel.matches(r.displayName, raw) ||
              PlayerLabel.matches(r.displayName, stripped) ||
              r.displayName.toLowerCase() == stripped.toLowerCase())
            r,
      ];
      if (exact.length == 1) {
        final want = _preferredSideLabel(exact.first, list);
        return want == raw ? null : want;
      }
      if (exact.length > 1) {
        // Ambiguous bare name — leave coded labels alone; don't strip codes.
        return null;
      }
      return stripped == raw ? null : stripped;
    }

    var changed = false;
    for (final m in matches) {
      if (m.tournamentId != tournamentId) continue;
      final a = labeledSide(m.category, m.teamA);
      final b = labeledSide(m.category, m.teamB);
      if (a != null && a != m.teamA) {
        m.teamA = a;
        changed = true;
      }
      if (b != null && b != m.teamB) {
        m.teamB = b;
        changed = true;
      }
    }
    return changed;
  }

  static final Random _rng = Random();

  /// List-length ids (`T0007`) collide the moment two devices create something
  /// at the same time, silently overwriting one of them. New entities get a
  /// time-ordered unique id instead; the seeded `T0001`-style ids still work.
  static String _newId(String prefix) {
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final salt = _rng.nextInt(1296).toRadixString(36).padLeft(2, '0');
    return '$prefix$stamp$salt';
  }

  /// Subscribes to shared live data. Safe to call for signed-out spectators —
  /// reads are public, writes are not.
  void attachRemote() {
    final backend = LiveBackend.instance;
    if (!backend.isReady || _backendSubs.isNotEmpty) return;

    _backendSubs.add(
      backend.collection('tournaments').listen((data) {
        final hadRemote = _remoteIds.any((p) => p.startsWith('tournaments/'));
        // A reconnect can briefly emit null/empty. Applying that used to wipe
        // the home counts to 0–0–0 until the real tree arrived again.
        if (data.isEmpty && hadRemote) {
          debugPrint('sports1 live: ignored empty tournaments snapshot');
          return;
        }
        // First answer from the backend is authoritative: drop tournaments
        // that only came from this browser's cached snapshot.
        if (!_tournamentsHydrated && _cachedTournamentIds.isNotEmpty) {
          final before = tournaments.length;
          tournaments.removeWhere((t) =>
              _cachedTournamentIds.contains(t.id) && !data.containsKey(t.id));
          _cachedTournamentIds.clear();
          if (tournaments.length != before) _cacheLocalSnapshot();
        }
        _backendEmpty = data.isEmpty;
        final first = !_tournamentsHydrated;
        _tournamentsHydrated = true;
        if (first) _publishQueued = true;
        if (data.isEmpty) {
          notifyListeners();
          _maybeSeedRemote();
          _flushQueuedPublish();
          return;
        }
        _mergeRemote<Tournament>(
          data: data,
          prefix: 'tournaments',
          decode: _decodeTournament,
          encode: _encodeTournament,
          target: tournaments,
          idOf: (t) => t.id,
        );
      }, onError: (Object e) {
        debugPrint('sports1 live: tournaments listen failed → $e');
        _tournamentsHydrated = true;
        notifyListeners();
      }),
    );

    _backendSubs.add(
      backend.collection('matches').listen((data) {
        final hadRemote = _remoteIds.any((p) => p.startsWith('matches/'));
        final first = !_matchesHydrated;

        // First backend answer wins: an empty production tree must drop sticky
        // localStorage demos so Leaderboard / live boards stay clean.
        if (first && data.isEmpty) {
          _matchesHydrated = true;
          if (matches.isNotEmpty) {
            matches.clear();
            _remoteIds.removeWhere((p) => p.startsWith('matches/'));
            _publishedJson.removeWhere((p, _) => p.startsWith('matches/'));
            try {
              LiveSync.clear();
            } catch (_) {}
            _cacheLocalSnapshot();
          }
          notifyListeners();
          _flushQueuedPublish();
          return;
        }

        if (data.isEmpty && (hadRemote || matches.isNotEmpty)) {
          debugPrint('sports1 live: ignored empty matches snapshot');
          return;
        }
        _matchesHydrated = true;
        if (first) _publishQueued = true;
        if (data.isEmpty) {
          notifyListeners();
          _flushQueuedPublish();
          return;
        }
        _mergeRemote<LiveMatch>(
          data: data,
          prefix: 'matches',
          decode: _decodeMatch,
          encode: _encodeMatch,
          target: matches,
          idOf: (m) => m.id,
          preferLocal: _localMatchIsAhead,
        );
      }, onError: (Object e) {
        debugPrint('sports1 live: matches listen failed → $e');
        _matchesHydrated = true;
        notifyListeners();
      }),
    );

    _backendSubs.add(
      backend.collection('registrations').listen((data) {
        if (data.isEmpty) return;
        _mergeRemote<Registration>(
          data: data,
          prefix: 'registrations',
          decode: _decodeRegistration,
          encode: _encodeRegistration,
          target: registrations,
          idOf: _registrationKey,
        );
        ensurePlayerCodes(publish: true);
      }),
    );

    _backendSubs.add(
      backend.collection('cricketTeams').listen((data) {
        if (data.isEmpty) return;
        _mergeRemote<CricketTeam>(
          data: data,
          prefix: 'cricketTeams',
          decode: (m) => CricketTeam.fromJson(m),
          encode: (t) => t.toJson(),
          target: cricketTeams,
          idOf: (t) => t.id,
        );
      }),
    );

    _backendSubs.add(
      backend.collection('posts').listen((data) {
        if (data.isEmpty) return;
        _mergeRemote<CommunityPost>(
          data: data,
          prefix: 'posts',
          decode: _decodePost,
          encode: _encodePost,
          target: posts,
          idOf: (p) => p.id,
        );
      }),
    );

    _backendSubs.add(
      backend.collection('withdrawalNotices').listen((data) {
        final next = <WithdrawalNotice>[];
        for (final entry in data.entries) {
          try {
            final raw = Map<String, dynamic>.from(entry.value);
            final tid = raw['tournamentId']?.toString() ?? '';
            final playerId = raw['playerId']?.toString() ?? '';
            if (tid.isEmpty || playerId.isEmpty) continue;
            final at = raw['createdAt'];
            DateTime created;
            if (at is num) {
              created = DateTime.fromMillisecondsSinceEpoch(at.toInt());
            } else {
              created = DateTime.tryParse(at?.toString() ?? '') ??
                  DateTime.now();
            }
            DateTime? resolvedAt;
            final rawResolved = raw['resolvedAt'];
            if (rawResolved is num) {
              resolvedAt = DateTime.fromMillisecondsSinceEpoch(
                rawResolved.toInt(),
              );
            } else if (rawResolved != null) {
              resolvedAt = DateTime.tryParse(rawResolved.toString());
            }
            next.add(WithdrawalNotice(
              id: entry.key,
              tournamentId: tid,
              playerId: playerId,
              playerName: (raw['playerName']?.toString() ?? 'Player').trim(),
              category: raw['category']?.toString() ?? '',
              createdAt: created,
              status: WithdrawalNotice.parseStatus(raw['status']?.toString()),
              phone: (raw['phone']?.toString() ?? '').trim(),
              email: (raw['email']?.toString() ?? '').trim(),
              amountPaidPaise: (raw['amountPaidPaise'] as num?)?.toInt() ?? 0,
              paymentStatus: (raw['paymentStatus']?.toString() ?? '').trim(),
              resolvedAt: resolvedAt,
            ));
          } catch (e) {
            debugPrint('sports1 live: skipped withdrawal ${entry.key} → $e');
          }
        }
        next.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        withdrawals
          ..clear()
          ..addAll(next);
        notifyListeners();
      }),
    );
  }

  /// True when this device has a newer score than the snapshot (in-flight tap
  /// or a stale second tab). Applying the older copy is what reset boards to
  /// 0–0 after the organizer scored.
  bool _localMatchIsAhead(LiveMatch local, LiveMatch remote) {
    final localBalls = local.cricket?.innings
            .fold<int>(0, (n, inn) => n + inn.ballLog.length) ??
        0;
    final remoteBalls = remote.cricket?.innings
            .fold<int>(0, (n, inn) => n + inn.ballLog.length) ??
        0;
    if (localBalls != remoteBalls) return localBalls > remoteBalls;
    if (local.pointLog.length != remote.pointLog.length) {
      return local.pointLog.length > remote.pointLog.length;
    }
    final localSets = local.periods.length;
    final remoteSets = remote.periods.length;
    if (localSets != remoteSets) return localSets > remoteSets;
    final localPts = local.scoreA + local.scoreB;
    final remotePts = remote.scoreA + remote.scoreB;
    return localPts > remotePts;
  }

  /// Replaces entities in place so existing list order (and therefore the
  /// on-screen order) survives a remote update.
  void _mergeRemote<T>({
    required Map<String, Map<String, dynamic>> data,
    required String prefix,
    required T Function(Map<String, dynamic>) decode,
    required Map<String, dynamic> Function(T) encode,
    required List<T> target,
    required String Function(T) idOf,
    bool Function(T local, T remote)? preferLocal,
  }) {
    _applyingRemote = true;
    try {
      final incomingIds = data.keys.toSet();
      final seen = <String>{};
      var decodedCount = 0;
      for (final entry in data.entries) {
        final T decoded;
        try {
          final raw = Map<String, dynamic>.from(entry.value);
          if ((raw['id']?.toString() ?? '').trim().isEmpty) {
            raw['id'] = entry.key;
          }
          decoded = decode(raw);
        } catch (e) {
          debugPrint('sports1 live: skipped bad $prefix/${entry.key} → $e');
          continue;
        }
        final id = idOf(decoded);
        if (id.isEmpty) continue;
        seen.add(id);
        decodedCount++;

        final index = target.indexWhere((existing) => idOf(existing) == id);
        if (index != -1 &&
            preferLocal != null &&
            preferLocal(target[index], decoded)) {
          continue;
        }
        // Re-encode through our own encoder so the diff baseline is canonical.
        _publishedJson['$prefix/$id'] = jsonEncode(encode(decoded));

        if (index == -1) {
          target.add(decoded);
        } else {
          target[index] = decoded;
        }
      }
      // If nothing decoded, keep what we already show — a corrupt payload
      // used to delete every live match and flash zeros.
      if (decodedCount == 0 && target.isNotEmpty) {
        debugPrint('sports1 live: kept local $prefix; snapshot did not decode');
        return;
      }
      // Keep local-only entities (just created, write still in flight). Only
      // drop something that we previously loaded from the backend and the
      // backend no longer has. Failed decodes stay on screen.
      target.removeWhere((existing) {
        final id = idOf(existing);
        if (seen.contains(id) || incomingIds.contains(id)) return false;
        return _remoteIds.contains('$prefix/$id');
      });
      _remoteIds.removeWhere((path) => path.startsWith('$prefix/'));
      for (final id in incomingIds) {
        _remoteIds.add('$prefix/$id');
      }
      _publishedJson.removeWhere((path, _) {
        if (!path.startsWith('$prefix/')) return false;
        final id = path.substring(prefix.length + 1);
        final stillLocal = target.any((e) => idOf(e) == id);
        return !stillLocal && !seen.contains(id);
      });
    } finally {
      _applyingRemote = false;
    }
    _rememberPublicCounts();
    _cacheLocalSnapshot();
    notifyListeners();
    _flushQueuedPublish();
  }

  void _flushQueuedPublish() {
    if (!_publishQueued || _applyingRemote) return;
    _publishQueued = false;
    _publish();
  }

  /// Pushes only entities whose encoded form differs from the backend copy.
  void _publishRemote() {
    final backend = LiveBackend.instance;
    if (!backend.isReady || !_tournamentsHydrated) {
      _publishQueued = true;
      return;
    }
    if (_applyingRemote) {
      _publishQueued = true;
      return;
    }
    // Writes require auth; spectators simply read.
    final user = currentUser;
    if (user == null) return;

    final updates = <String, Object?>{};

    void put(String path, Map<String, dynamic> data) {
      final encoded = jsonEncode(data);
      if (_publishedJson[path] == encoded) return;
      _publishedJson[path] = encoded;
      updates[path] = data;
    }

    bool ownsTournament(Tournament t) => t.organizerId == user.id;

    for (final t in tournaments) {
      if (!ownsTournament(t)) continue;
      put('tournaments/${t.id}', _encodeTournament(t));
    }
    if (_matchesHydrated) {
      for (final m in matches) {
        final t = tournamentById(m.tournamentId);
        if (t == null || !ownsTournament(t)) continue;
        put('matches/${m.id}', _encodeMatch(m));
      }
    }
    for (final r in registrations) {
      final t = tournamentById(r.tournamentId);
      if (r.userId != user.id && (t == null || !ownsTournament(t))) continue;
      put('registrations/${_registrationKey(r)}', _encodeRegistration(r));
    }
    for (final ct in cricketTeams) {
      final t = tournamentById(ct.tournamentId);
      if (ct.registeredByUserId != user.id &&
          (t == null || !ownsTournament(t))) {
        continue;
      }
      put('cricketTeams/${ct.id}', ct.toJson());
    }
    for (final p in posts) {
      if (p.authorId != user.id) continue;
      put('posts/${p.id}', _encodePost(p));
    }

    if (updates.isNotEmpty) {
      // Chain so an earlier entry cannot land after a later one and hide it.
      final previous = _remoteWrite ?? Future<bool>.value(true);
      final write = previous.then((prevOk) async {
        final ok = await backend.update(updates);
        return prevOk && ok;
      });
      _remoteWrite = write;
      unawaited(write);
    }
  }

  /// Demo tournaments stay offline-only. Never push local seed fixtures into
  /// the shared production database — organisers create real events instead.
  void _maybeSeedRemote() {}

  void _applySnapshot(String raw, {required bool fromRemote}) {
    if (raw == _lastAppliedRaw) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final rev = (map['revision'] as num?)?.toInt() ?? 0;
      if (rev <= _revision && fromRemote) {
        if (_revision > 0 && rev < _revision) return;
      }

      final tList = (map['tournaments'] as List?) ?? const [];
      final mList = (map['matches'] as List?) ?? const [];
      final rList = (map['registrations'] as List?) ?? const [];
      final ctList = (map['cricketTeams'] as List?) ?? const [];
      final pList = (map['posts'] as List?) ?? const [];

      if (tList.isEmpty && mList.isEmpty) {
        debugPrint('sports1 live: ignored empty local snapshot');
        return;
      }

      final nextTournaments = <Tournament>[];
      for (final e in tList) {
        try {
          nextTournaments.add(_decodeTournament(
            Map<String, dynamic>.from(e as Map),
          ));
        } catch (err) {
          debugPrint('sports1 live: skipped cached tournament → $err');
        }
      }
      final nextMatches = <LiveMatch>[];
      for (final e in mList) {
        try {
          nextMatches.add(_decodeMatch(Map<String, dynamic>.from(e as Map)));
        } catch (err) {
          debugPrint('sports1 live: skipped cached match → $err');
        }
      }
      if (nextTournaments.isEmpty &&
          nextMatches.isEmpty &&
          tournaments.isNotEmpty) {
        return;
      }

      _applyingRemote = true;
      _revision = rev > _revision ? rev : _revision;

      tournaments
        ..clear()
        ..addAll(nextTournaments);
      if (!_tournamentsHydrated) {
        _cachedTournamentIds
          ..clear()
          ..addAll(nextTournaments.map((t) => t.id));
      }
      matches
        ..clear()
        ..addAll(nextMatches);
      _dedupeMatchesById();
      repairDuplicateKnockoutBrackets(publish: false);
      registrations
        ..clear()
        ..addAll([
          for (final e in rList)
            if (e is Map) _decodeRegistration(Map<String, dynamic>.from(e)),
        ]);
      cricketTeams
        ..clear()
        ..addAll([
          for (final e in ctList)
            if (e is Map) CricketTeam.fromJson(Map<String, dynamic>.from(e)),
        ]);
      ensurePlayerCodes(publish: true);
      posts
        ..clear()
        ..addAll([
          for (final e in pList)
            if (e is Map) _decodePost(Map<String, dynamic>.from(e)),
        ]);

      _lastAppliedRaw = raw;
      _rememberPublicCounts();
      notifyListeners();
    } catch (e) {
      debugPrint('sports1 live: snapshot ignored → $e');
    } finally {
      _applyingRemote = false;
    }
    ensureKnockoutStagesReady();
    _flushQueuedPublish();
  }

  static List<LeaderboardCategory> _decodeFixtureStars(Object? value) {
    final known = {
      for (final category in LeaderboardCategory.values)
        category.name: category,
    };
    final out = <LeaderboardCategory>[];
    final seen = <LeaderboardCategory>{};
    for (final raw in _asJsList(value)) {
      final category = known[raw?.toString()];
      if (category == null || !seen.add(category)) continue;
      out.add(category);
    }
    return out;
  }

  static Map<String, int> _decodeCategoryFees(Object? value) {
    final map = _stringKeyedMap(value);
    if (map == null) return const {};
    final fees = <String, int>{};
    for (final entry in map.entries) {
      final amount = entry.value;
      if (amount is num && amount >= 0) fees[entry.key] = amount.toInt();
    }
    return fees;
  }

  static Map<String, dynamic>? _stringKeyedMap(Object? value) {
    if (value == null) return null;
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return {
        for (final entry in value.entries) entry.key.toString(): entry.value,
      };
    }
    return null;
  }

  static String _clip(String value, int max) {
    final trimmed = value.trim();
    if (trimmed.length <= max) return trimmed;
    return trimmed.substring(0, max);
  }

  /// RTDB turns arrays into maps (`{0: …, 1: …}`) when keys are sparse.
  static List<dynamic> _asJsList(Object? value) {
    if (value == null) return const [];
    if (value is List) return List<dynamic>.from(value);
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

  static (int, int)? _asScorePair(Object? value) {
    final list = _asJsList(value);
    if (list.length < 2) return null;
    final a = list[0];
    final b = list[1];
    if (a is! num || b is! num) return null;
    return (a.toInt(), b.toInt());
  }

  Map<String, dynamic> _encodeTournament(Tournament t) => {
        'id': t.id,
        'name': _clip(t.name, 120),
        'sport': t.sport.name,
        'location': _clip(t.location, 160),
        if (t.mapsUrl != null && t.mapsUrl!.isNotEmpty)
          'mapsUrl': _clip(t.mapsUrl!, 500),
        'start': t.start.toIso8601String(),
        'end': t.end.toIso8601String(),
        'format': t.format.name,
        'maxParticipants': t.maxParticipants,
        'minParticipants': t.minParticipants,
        'entryFee': t.entryFee,
        if (t.categoryFees.isNotEmpty) 'categoryFees': t.categoryFees,
        'description': _clip(t.description, 2000),
        if (t.rules.trim().isNotEmpty) 'rules': t.rules.trim(),
        'organizerId': t.organizerId,
        'organizerName': t.organizerName,
        'status': t.status.name,
        if (t.registrationOpens != null)
          'registrationOpens': t.registrationOpens!.toIso8601String(),
        if (t.registrationCloses != null)
          'registrationCloses': t.registrationCloses!.toIso8601String(),
        if (t.withdrawalDeadline != null)
          'withdrawalDeadline': t.withdrawalDeadline!.toIso8601String(),
        if (!t.allowPlayerWithdrawal) 'allowPlayerWithdrawal': false,
        if (!t.waitlistEnabled) 'waitlistEnabled': false,
        if (t.whatsappGroupUrl.trim().isNotEmpty)
          'whatsappGroupUrl': _clip(t.whatsappGroupUrl.trim(), 500),
        'hostUpiId': t.hostUpiId,
        if (t.hostPaymentQrDataUrl != null &&
            t.hostPaymentQrDataUrl!.isNotEmpty)
          'hostPaymentQrDataUrl': t.hostPaymentQrDataUrl,
        if (t.bannerImageUrl != null && t.bannerImageUrl!.isNotEmpty)
          'bannerImageUrl': t.bannerImageUrl,
        if (t.venueImageUrls.isNotEmpty) 'venueImageUrls': t.venueImageUrls,
        'payout': t.payout.toJson(),
        'categories': [for (final c in t.categories) c.name],
        if (t.fixtureStarredCategories.isNotEmpty)
          'fixtureStarredCategories': [
            for (final c in t.fixtureStarredCategories) c.name,
          ],
        'roundRobinLegs': t.roundRobinLegs,
        'groupSize': t.groupSize,
        'advancePerGroup': t.advancePerGroup,
        'bestOf': t.bestOf,
        'pointsToWin': t.pointsToWin,
        'deuceEnabled': t.deuceEnabled,
        'deuceCap': t.deuceCap,
        'courtCount': t.courtCount,
        if (t.isFriendly) 'isFriendly': true,
        'drawMode': t.drawMode.name,
        if (t.umpires.isNotEmpty)
          'umpires': [for (final u in t.umpires) u.toJson()],
        if (t.categorySchedule.isNotEmpty)
          'categorySchedule': [
            for (final s in t.categorySchedule) s.toJson(),
          ],
        if (t.cricket != null) 'cricket': t.cricket!.toJson(),
        if (t.autoSchedule != null) 'autoSchedule': t.autoSchedule!.toJson(),
      };

  static String _asString(Object? value, [String fallback = '']) {
    if (value == null) return fallback;
    return value.toString();
  }

  static bool _asBool(Object? value, bool fallback) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final text = value.toLowerCase().trim();
      if (text == 'true' || text == '1') return true;
      if (text == 'false' || text == '0' || text.isEmpty) return false;
    }
    return fallback;
  }

  Tournament _decodeTournament(Map<String, dynamic> m) => Tournament(
        id: _asString(m['id']),
        name: _asString(m['name']),
        sport: Sport.values.firstWhere(
          (s) => s.name == m['sport']?.toString(),
          orElse: () => Sport.badminton,
        ),
        location: _asString(m['location']),
        mapsUrl: m['mapsUrl'] == null ? null : _asString(m['mapsUrl']),
        start: DateTime.tryParse(_asString(m['start'])) ?? DateTime.now(),
        end: DateTime.tryParse(_asString(m['end'])) ?? DateTime.now(),
        format: TournamentFormat.values.firstWhere(
          (f) => f.name == m['format']?.toString(),
          orElse: () => TournamentFormat.knockout,
        ),
        maxParticipants: (m['maxParticipants'] as num?)?.toInt() ?? 32,
        minParticipants: (m['minParticipants'] as num?)?.toInt() ?? 2,
        entryFee: (m['entryFee'] as num?)?.toInt() ?? 0,
        categoryFees: _decodeCategoryFees(m['categoryFees']),
        description: _asString(m['description']),
        rules: _asString(m['rules']).trim(),
        organizerId: _asString(m['organizerId']),
        organizerName: _asString(m['organizerName']),
        status: TournamentStatus.values.firstWhere(
          (s) => s.name == m['status']?.toString(),
          orElse: () => TournamentStatus.upcoming,
        ),
        registrationOpens: DateTime.tryParse(_asString(m['registrationOpens'])),
        registrationCloses:
            DateTime.tryParse(_asString(m['registrationCloses'])),
        withdrawalDeadline:
            DateTime.tryParse(_asString(m['withdrawalDeadline'])),
        allowPlayerWithdrawal: _asBool(m['allowPlayerWithdrawal'], true),
        waitlistEnabled: _asBool(m['waitlistEnabled'], true),
        whatsappGroupUrl: _asString(m['whatsappGroupUrl']),
        hostUpiId: _asString(m['hostUpiId']),
        hostPaymentQrDataUrl: m['hostPaymentQrDataUrl'] == null
            ? null
            : _asString(m['hostPaymentQrDataUrl']),
        bannerImageUrl:
            m['bannerImageUrl'] == null ? null : _asString(m['bannerImageUrl']),
        venueImageUrls: [
          for (final url in _asJsList(m['venueImageUrls']))
            if (url != null && url.toString().trim().isNotEmpty) url.toString(),
        ],
        payout: OrganizerPayout.fromJson(_stringKeyedMap(m['payout'])),
        categories: () {
          final sport = Sport.values.firstWhere(
            (s) => s.name == m['sport']?.toString(),
            orElse: () => Sport.badminton,
          );
          final raw = _asJsList(m['categories']);
          if (sport == Sport.cricket) {
            return <LeaderboardCategory>[
              for (final e in raw) LeaderboardCategoryX.parse(e.toString()),
            ];
          }
          if (raw.isEmpty) {
            return List<LeaderboardCategory>.from(
              LeaderboardCategory.classicOpen,
            );
          }
          return [
            for (final e in raw) LeaderboardCategoryX.parse(e.toString()),
          ];
        }(),
        fixtureStarredCategories: _decodeFixtureStars(
          m['fixtureStarredCategories'],
        ),
        roundRobinLegs: (m['roundRobinLegs'] as num?)?.toInt() ?? 1,
        groupSize: (m['groupSize'] as num?)?.toInt() ?? 0,
        advancePerGroup: (m['advancePerGroup'] as num?)?.toInt() ?? 2,
        bestOf: (m['bestOf'] as num?)?.toInt() ?? 3,
        pointsToWin: (m['pointsToWin'] as num?)?.toInt() ?? 21,
        deuceEnabled: _asBool(m['deuceEnabled'], true),
        deuceCap: (m['deuceCap'] as num?)?.toInt() ?? 30,
        courtCount: (m['courtCount'] as num?)?.toInt() ?? 1,
        isFriendly: _asBool(m['isFriendly'], false),
        drawMode: DrawModeX.parse(m['drawMode']?.toString()),
        umpires: [
          for (final u in _asJsList(m['umpires']))
            if (u is Map)
              TournamentUmpire.fromJson(
                Map<String, dynamic>.from(
                  _stringKeyedMap(u) ?? const <String, dynamic>{},
                ),
              ),
        ],
        categorySchedule: [
          for (final s in _asJsList(m['categorySchedule']))
            if (s is Map)
              CategoryScheduleEntry.fromJson(
                Map<String, dynamic>.from(
                  _stringKeyedMap(s) ?? const <String, dynamic>{},
                ),
              ),
        ],
        cricket: m['cricket'] is Map
            ? CricketTournamentConfig.fromJson(
                Map<String, dynamic>.from(
                  _stringKeyedMap(m['cricket']) ?? const <String, dynamic>{},
                ),
              )
            : (m['sport']?.toString() == Sport.cricket.name
                ? CricketTournamentConfig()
                : null),
        autoSchedule: AutoScheduleConfig.tryParse(m['autoSchedule']),
      );

  Map<String, dynamic> _encodeMatch(LiveMatch m) => {
        'id': m.id,
        'tournamentId': m.tournamentId,
        'teamA': _clip(m.teamA, 120),
        'teamB': _clip(m.teamB, 120),
        'round': m.round,
        'court': m.court,
        if (m.venue.trim().isNotEmpty) 'venue': m.venue,
        if (m.venueDetails.trim().isNotEmpty) 'venueDetails': m.venueDetails,
        if (m.venueMapsUrl != null && m.venueMapsUrl!.isNotEmpty)
          'venueMapsUrl': m.venueMapsUrl,
        if (m.venuePlaceId != null && m.venuePlaceId!.isNotEmpty)
          'venuePlaceId': m.venuePlaceId,
        'startTime': m.startTime.toIso8601String(),
        if (m.scheduleSlotMinutes != 15)
          'scheduleSlotMinutes': m.scheduleSlotMinutes,
        if (m.scheduleFixed) 'scheduleFixed': true,
        'status': m.status.name,
        'category': m.category.name,
        'scoreA': m.scoreA,
        'scoreB': m.scoreB,
        'periods': [
          for (final p in m.periods) [p.$1, p.$2],
        ],
        'periodLabel': _clip(m.periodLabel, 40),
        if (m.knockoutNextMatchId != null)
          'knockoutNextMatchId': m.knockoutNextMatchId,
        'knockoutWinnerToSideA': m.knockoutWinnerToSideA,
        'autoGenerated': m.autoGenerated,
        'fixtureOrder': m.fixtureOrder,
        'stage': m.stage.name,
        if (m.groupId != null) 'groupId': m.groupId,
        'bestOf': m.bestOf,
        'pointsToWin': m.pointsToWin,
        'deuceEnabled': m.deuceEnabled,
        'deuceCap': m.deuceCap,
        'deuceDecidingPoint': m.deuceDecidingPoint,
        if (m.isFriendly) 'isFriendly': true,
        if (m.playedStartedAt != null)
          'playedStartedAt': m.playedStartedAt!.toIso8601String(),
        if (m.playedEndedAt != null)
          'playedEndedAt': m.playedEndedAt!.toIso8601String(),
        if (m.currentSetStartedAt != null)
          'currentSetStartedAt': m.currentSetStartedAt!.toIso8601String(),
        if (m.setDurationsSeconds.isNotEmpty)
          'setDurationsSeconds': m.setDurationsSeconds,
        if (m.umpireId != null && m.umpireId!.isNotEmpty)
          'umpireId': m.umpireId,
        if (m.umpireName != null && m.umpireName!.isNotEmpty)
          'umpireName': m.umpireName,
        if (m.servingPlayerA != null && m.servingPlayerA!.isNotEmpty)
          'servingPlayerA': m.servingPlayerA,
        if (m.receivingPlayerB != null && m.receivingPlayerB!.isNotEmpty)
          'receivingPlayerB': m.receivingPlayerB,
        'serverSideAInitial': m.serverSideAInitial,
        if (m.initialServerName != null && m.initialServerName!.isNotEmpty)
          'initialServerName': m.initialServerName,
        if (m.initialReceiverName != null && m.initialReceiverName!.isNotEmpty)
          'initialReceiverName': m.initialReceiverName,
        'serverSideA': m.serverSideA,
        if (m.sideARightPlayer != null && m.sideARightPlayer!.isNotEmpty)
          'sideARightPlayer': m.sideARightPlayer,
        if (m.sideBRightPlayer != null && m.sideBRightPlayer!.isNotEmpty)
          'sideBRightPlayer': m.sideBRightPlayer,
        if (m.shuttleNumber != 1) 'shuttleNumber': m.shuttleNumber,
        if (m.tubeNumber != 1) 'tubeNumber': m.tubeNumber,
        if (m.tubesPerBox != 4) 'tubesPerBox': m.tubesPerBox,
        if (m.shuttleModel != 'Yonex AS-50')
          'shuttleModel': _clip(m.shuttleModel, 40),
        if (m.shuttleSpeed != 77) 'shuttleSpeed': m.shuttleSpeed,
        if (m.playSuspended) 'playSuspended': true,
        if (m.sanctionCount > 0) 'sanctionCount': m.sanctionCount,
        if (m.lastSanction.isNotEmpty)
          'lastSanction': _clip(m.lastSanction, 80),
        if (m.refereeAssist.isNotEmpty)
          'refereeAssist': _clip(m.refereeAssist, 80),
        if (m.noticeKind.isNotEmpty) 'noticeKind': _clip(m.noticeKind, 20),
        if (m.noticeText.isNotEmpty) 'noticeText': _clip(m.noticeText, 80),
        if (m.noticeAt != null) 'noticeAt': m.noticeAt!.toIso8601String(),
        if (m.timeoutUntil != null)
          'timeoutUntil': m.timeoutUntil!.toIso8601String(),
        if (m.timeoutLabel.isNotEmpty)
          'timeoutLabel': _clip(m.timeoutLabel, 40),
        if (m.pointLog.isNotEmpty)
          'pointLog': [
            for (final e in m.pointLog.length <= 120
                ? m.pointLog
                : m.pointLog.sublist(m.pointLog.length - 120))
              e.toJson(),
          ],
        if (m.actionLog.isNotEmpty)
          'actionLog': [
            for (final e in m.actionLog.length <= _actionLogCap
                ? m.actionLog
                : m.actionLog.sublist(m.actionLog.length - _actionLogCap))
              {...e.toJson(), 'text': _clip(e.text, 80)},
          ],
        if (m.cricket != null) 'cricket': m.cricket!.toJson(),
      };

  LiveMatch _decodeMatch(Map<String, dynamic> m) {
    final round = m['round']?.toString() ?? '';
    final storedBestOf = (m['bestOf'] as num?)?.toInt();
    final match = LiveMatch(
      id: m['id']?.toString() ?? '',
      tournamentId: m['tournamentId']?.toString() ?? '',
      teamA: m['teamA']?.toString() ?? '',
      teamB: m['teamB']?.toString() ?? '',
      round: round,
      court: m['court']?.toString() ?? '',
      venue: m['venue']?.toString() ?? '',
      venueDetails: m['venueDetails']?.toString() ?? '',
      venueMapsUrl: m['venueMapsUrl']?.toString(),
      venuePlaceId: m['venuePlaceId']?.toString(),
      startTime:
          DateTime.tryParse(m['startTime']?.toString() ?? '') ?? DateTime.now(),
      scheduleSlotMinutes:
          (m['scheduleSlotMinutes'] as num?)?.toInt() ?? 15,
      scheduleFixed: m['scheduleFixed'] as bool? ?? false,
      status: LiveMatchStatus.values.firstWhere(
        (s) => s.name == m['status'],
        orElse: () => LiveMatchStatus.upcoming,
      ),
      category: LeaderboardCategoryX.parse(m['category'] as String?),
      scoreA: (m['scoreA'] as num?)?.toInt() ?? 0,
      scoreB: (m['scoreB'] as num?)?.toInt() ?? 0,
      periods: [
        for (final p in _asJsList(m['periods']))
          if (_asScorePair(p) != null) _asScorePair(p)!,
      ],
      periodLabel: m['periodLabel'] as String? ?? '',
      knockoutNextMatchId: m['knockoutNextMatchId'] as String?,
      knockoutWinnerToSideA: m['knockoutWinnerToSideA'] as bool? ?? true,
      autoGenerated: m['autoGenerated'] as bool? ?? false,
      fixtureOrder: (m['fixtureOrder'] as num?)?.toInt() ?? 0,
      stage: MatchStageX.parse(m['stage'] as String?),
      groupId: m['groupId'] as String?,
      bestOf: storedBestOf ?? bestOfForKnockoutRound(round),
      pointsToWin: (m['pointsToWin'] as num?)?.toInt() ?? 21,
      deuceEnabled: m['deuceEnabled'] as bool? ?? true,
      deuceCap: (m['deuceCap'] as num?)?.toInt() ?? 30,
      deuceDecidingPoint: (m['deuceDecidingPoint'] as num?)?.toInt() ?? 30,
      isFriendly: m['isFriendly'] as bool? ?? false,
      playedStartedAt:
          DateTime.tryParse(m['playedStartedAt']?.toString() ?? ''),
      playedEndedAt: DateTime.tryParse(m['playedEndedAt']?.toString() ?? ''),
      currentSetStartedAt:
          DateTime.tryParse(m['currentSetStartedAt']?.toString() ?? ''),
      setDurationsSeconds: [
        for (final s in _asJsList(m['setDurationsSeconds']))
          if (s is num) s.toInt(),
      ],
      umpireId: m['umpireId'] as String?,
      umpireName: m['umpireName'] as String?,
      servingPlayerA: m['servingPlayerA'] as String?,
      receivingPlayerB: m['receivingPlayerB'] as String?,
      serverSideAInitial: m['serverSideAInitial'] as bool? ?? true,
      initialServerName: m['initialServerName'] as String?,
      initialReceiverName: m['initialReceiverName'] as String?,
      serverSideA: m['serverSideA'] as bool? ?? true,
      sideARightPlayer: m['sideARightPlayer'] as String?,
      sideBRightPlayer: m['sideBRightPlayer'] as String?,
      shuttleNumber: (m['shuttleNumber'] as num?)?.toInt() ?? 1,
      tubeNumber: (m['tubeNumber'] as num?)?.toInt() ?? 1,
      tubesPerBox: (m['tubesPerBox'] as num?)?.toInt() ?? 4,
      shuttleModel: (m['shuttleModel'] as String?)?.trim().isNotEmpty == true
          ? m['shuttleModel'] as String
          : 'Yonex AS-50',
      shuttleSpeed: (m['shuttleSpeed'] as num?)?.toInt() ?? 77,
      playSuspended: m['playSuspended'] as bool? ?? false,
      sanctionCount: (m['sanctionCount'] as num?)?.toInt() ?? 0,
      lastSanction: m['lastSanction'] as String? ?? '',
      refereeAssist: m['refereeAssist'] as String? ?? '',
      noticeKind: m['noticeKind'] as String? ?? '',
      noticeText: m['noticeText'] as String? ?? '',
      noticeAt: DateTime.tryParse(m['noticeAt']?.toString() ?? ''),
      timeoutUntil: DateTime.tryParse(m['timeoutUntil']?.toString() ?? ''),
      timeoutLabel: m['timeoutLabel'] as String? ?? '',
      pointLog: [
        for (final e in _asJsList(m['pointLog']))
          if (e is Map) MatchPointEvent.fromJson(Map<String, dynamic>.from(e)),
      ],
      actionLog: [
        for (final e in _asJsList(m['actionLog']))
          if (e is Map)
            UmpireActionEvent.fromJson(Map<String, dynamic>.from(e)),
      ],
      cricket: () {
        final raw = _stringKeyedMap(m['cricket']);
        return raw == null ? null : CricketMatchState.fromJson(raw);
      }(),
    );
    try {
      if (match.cricket == null &&
          (match.pointLog.isNotEmpty || match.status == LiveMatchStatus.live)) {
        _writeServeState(match, recomputeServeState(match));
      }
    } catch (e) {
      debugPrint('sports1 live: serve recompute skipped → $e');
    }
    return match;
  }

  Map<String, dynamic> _encodeRegistration(Registration r) => {
        'tournamentId': r.tournamentId,
        'userId': r.userId,
        'playerName': r.playerName,
        if (r.playerCode.trim().isNotEmpty) 'playerCode': r.playerCode.trim(),
        'registeredAt': r.registeredAt.toIso8601String(),
        if (r.kyc != null) 'kyc': r.kyc!.toJson(),
        'paymentStatus': r.paymentStatus.name,
        if (r.paymentId != null) 'paymentId': r.paymentId,
        if (r.paymentUtr != null) 'paymentUtr': r.paymentUtr,
        'amountPaid': r.amountPaid,
        if (r.expectedAmountPaise > 0)
          'expectedAmountPaise': r.expectedAmountPaise,
        if (r.amountPaidPaise > 0) 'amountPaidPaise': r.amountPaidPaise,
        if (r.paymentReference != null) 'paymentReference': r.paymentReference,
        if (r.paymentScreenshotDataUrl != null)
          'paymentScreenshotDataUrl': r.paymentScreenshotDataUrl,
        'category': r.category.name,
        if (r.partnerName != null && r.partnerName!.isNotEmpty)
          'partnerName': r.partnerName,
        if (r.partnerCode != null && r.partnerCode!.trim().isNotEmpty)
          'partnerCode': r.partnerCode!.trim(),
        if (r.partnerPhone != null && r.partnerPhone!.isNotEmpty)
          'partnerPhone': r.partnerPhone,
        if (r.partnerEmail != null && r.partnerEmail!.isNotEmpty)
          'partnerEmail': r.partnerEmail,
        if (r.seed != null) 'seed': r.seed,
        if (r.attendance != null) 'attendance': r.attendance!.name,
        if (r.attendanceAt != null)
          'attendanceAt': r.attendanceAt!.toIso8601String(),
        if (r.onWaitlist) 'onWaitlist': true,
      };

  Registration _decodeRegistration(Map<String, dynamic> m) => Registration(
        tournamentId: m['tournamentId'] as String,
        userId: m['userId'] as String,
        playerName: m['playerName'] as String,
        playerCode: m['playerCode']?.toString() ?? '',
        registeredAt: DateTime.parse(m['registeredAt'] as String),
        kyc: m['kyc'] == null
            ? null
            : RegistrationKyc.fromJson(_stringKeyedMap(m['kyc']) ?? const {}),
        paymentStatus: PaymentStatusX.parse(m['paymentStatus'] as String?),
        paymentId: m['paymentId'] as String?,
        paymentUtr: m['paymentUtr'] as String?,
        amountPaid: (m['amountPaid'] as num?)?.toInt() ?? 0,
        expectedAmountPaise: (m['expectedAmountPaise'] as num?)?.toInt() ?? 0,
        amountPaidPaise: (m['amountPaidPaise'] as num?)?.toInt() ?? 0,
        paymentReference: m['paymentReference'] as String?,
        paymentScreenshotDataUrl: m['paymentScreenshotDataUrl'] as String?,
        category: LeaderboardCategoryX.parse(m['category'] as String?),
        partnerName: m['partnerName'] as String?,
        partnerCode: m['partnerCode']?.toString(),
        partnerPhone: m['partnerPhone'] as String?,
        partnerEmail: m['partnerEmail'] as String?,
        seed: (m['seed'] as num?)?.toInt(),
        attendance: AttendanceStatusX.parse(m['attendance'] as String?),
        attendanceAt: DateTime.tryParse(m['attendanceAt']?.toString() ?? ''),
        onWaitlist: _asBool(m['onWaitlist'], false),
      );

  Map<String, dynamic> _encodePost(CommunityPost p) => {
        'id': p.id,
        'authorId': p.authorId,
        'authorName': p.authorName,
        if (p.authorPhotoUrl != null && p.authorPhotoUrl!.isNotEmpty)
          'authorPhotoUrl': p.authorPhotoUrl,
        'body': p.body,
        'createdAt': p.createdAt.toIso8601String(),
        'likedByUserIds': p.likedByUserIds,
      };

  CommunityPost _decodePost(Map<String, dynamic> m) => CommunityPost(
        id: m['id'] as String,
        authorId: m['authorId'] as String,
        authorName: m['authorName'] as String,
        authorPhotoUrl: m['authorPhotoUrl'] as String?,
        body: m['body'] as String,
        createdAt: DateTime.parse(m['createdAt'] as String),
        likedByUserIds:
            (m['likedByUserIds'] as List?)?.map((e) => e.toString()).toList() ??
                const [],
      );

  void _ensureDemoProfileHistory() {
    final now = DateTime.now();
    if (tournamentById('T0003') != null && !isRegistered('T0003', 'U000001')) {
      registrations.add(Registration(
        tournamentId: 'T0003',
        userId: 'U000001',
        playerName: 'Shailesh Sharma',
        registeredAt: now.subtract(const Duration(days: 2)),
      ));
    }
    if (tournamentById('T0006') != null &&
        !isRegistered('T0006', 'local-google-user')) {
      registrations.add(Registration(
        tournamentId: 'T0006',
        userId: 'local-google-user',
        playerName: 'Yash Dubal',
        registeredAt: now.subtract(const Duration(days: 48)),
      ));
    }
    if (tournamentById('T0006') != null && !isRegistered('T0006', 'U000001')) {
      registrations.add(Registration(
        tournamentId: 'T0006',
        userId: 'U000001',
        playerName: 'Shailesh Sharma',
        registeredAt: now.subtract(const Duration(days: 48)),
      ));
    }
    if (tournamentById('T0006') != null &&
        !matches.any((m) => m.id == 'M0007')) {
      matches.add(LiveMatch(
        id: 'M0007',
        tournamentId: 'T0006',
        teamA: 'Shailesh Sharma',
        teamB: 'Dev Nair',
        round: 'Round of 16',
        startTime: now.subtract(const Duration(days: 38)),
        status: LiveMatchStatus.finished,
        periods: const [(21, 17), (18, 21), (21, 16)],
        periodLabel: 'Match over',
      ));
    }
    _publish();
  }

  void _ensureDemoCommunityPosts() {
    if (posts.isNotEmpty) return;
    final now = DateTime.now();
    posts.addAll([
      CommunityPost(
        id: 'P0001',
        authorId: 'demo-user-1',
        authorName: 'Priya Mehta',
        body:
            'Just watched an insane 3-setter at the Mumbai Open — 21–19 in the decider! '
            'Badminton at its finest 🔥',
        createdAt: now.subtract(const Duration(hours: 2)),
        likedByUserIds: ['U000001', 'demo-user-2'],
      ),
      CommunityPost(
        id: 'P0002',
        authorId: 'demo-user-2',
        authorName: 'Arjun Kulkarni',
        body:
            'Anyone playing doubles this weekend at Sports Hub? Looking for a partner '
            'around intermediate level.',
        createdAt: now.subtract(const Duration(hours: 5)),
        likedByUserIds: ['demo-user-3'],
      ),
      CommunityPost(
        id: 'P0003',
        authorId: 'ORG01',
        authorName: 'sports1',
        body:
            'Registrations for Pune Summer Smash close tomorrow! 8 spots left in '
            "men's singles. Don't miss out.",
        createdAt: now.subtract(const Duration(days: 1)),
        likedByUserIds: [
          'U000001',
          'demo-user-1',
          'demo-user-2',
          'demo-user-3'
        ],
      ),
      CommunityPost(
        id: 'P0004',
        authorId: 'demo-user-3',
        authorName: 'Neha Desai',
        body:
            'Tip for beginners: focus on footwork before smashes. Changed my game '
            'completely after 2 months of drills.',
        createdAt: now.subtract(const Duration(days: 2)),
      ),
    ]);
    _publish();
  }

  /// Ensures enough finished matches exist for category + overall leaderboards.
  void _ensureDemoLeaderboardData() {
    final finished =
        matches.where((m) => m.status == LiveMatchStatus.finished).length;
    var changed = false;

    if (finished < 12) {
      final existingIds = matches.map((m) => m.id).toSet();
      for (final m in _leaderboardDemoMatches(DateTime.now())) {
        if (existingIds.contains(m.id)) continue;
        matches.add(m);
        changed = true;
      }
    }

    // Backfill play clocks so the public finish estimator has samples.
    for (final m in matches) {
      if (m.status != LiveMatchStatus.finished) continue;
      if (m.playedStartedAt != null && m.playedEndedAt != null) continue;
      if (!m.id.startsWith('M-LB') && !m.id.startsWith('M000')) continue;
      final ended = (m.playedEndedAt ?? m.startTime).toUtc();
      final sets = m.periods.isEmpty ? 2 : m.periods.length;
      final play = Duration(minutes: 18 + sets * 6);
      m.playedEndedAt ??= ended;
      m.playedStartedAt ??= ended.subtract(play);
      if (m.setDurationsSeconds.isEmpty) {
        final per = play.inSeconds ~/ sets;
        m.setDurationsSeconds = [
          for (var i = 0; i < sets; i++)
            i == sets - 1 ? play.inSeconds - per * (sets - 1) : per,
        ];
      }
      changed = true;
    }

    if (changed) {
      notifyListeners();
      _publish();
    }
  }

  /// Finished matches across MS / WS / MD / WD for demo leaderboards.
  static List<LiveMatch> _leaderboardDemoMatches(DateTime now) {
    LiveMatch fin({
      required String id,
      required String tournamentId,
      required String teamA,
      required String teamB,
      required String round,
      required LeaderboardCategory category,
      required List<(int, int)> periods,
      required Duration ago,
      String court = 'Court 1',

      /// Wall-clock play length used by the finish estimator (demo).
      Duration playLength = const Duration(minutes: 28),
    }) {
      final ended = now.subtract(ago).toUtc();
      final started = ended.subtract(playLength);
      final setSecs = <int>[];
      if (periods.isNotEmpty) {
        final perSet = playLength.inSeconds ~/ periods.length;
        for (var i = 0; i < periods.length; i++) {
          setSecs.add(
            i == periods.length - 1
                ? playLength.inSeconds - perSet * (periods.length - 1)
                : perSet,
          );
        }
      }
      return LiveMatch(
        id: id,
        tournamentId: tournamentId,
        teamA: teamA,
        teamB: teamB,
        round: round,
        court: court,
        startTime: now.subtract(ago),
        status: LiveMatchStatus.finished,
        category: category,
        periods: periods,
        periodLabel: 'Match over',
        playedStartedAt: started,
        playedEndedAt: ended,
        setDurationsSeconds: setSecs,
      );
    }

    return [
      // --- Men's singles (City Smash Open + Masters) ---
      fin(
        id: 'M-LB01',
        tournamentId: 'T0001',
        teamA: 'Suraj Patel',
        teamB: 'Dev Nair',
        round: 'Group stage',
        category: LeaderboardCategory.mensSingles,
        periods: const [(21, 12), (21, 18)],
        ago: const Duration(days: 3),
      ),
      fin(
        id: 'M-LB02',
        tournamentId: 'T0001',
        teamA: 'Rohan Verma',
        teamB: 'Arjun Mehta',
        round: 'Group stage',
        category: LeaderboardCategory.mensSingles,
        periods: const [(21, 19), (21, 15)],
        ago: const Duration(days: 3, hours: 2),
      ),
      fin(
        id: 'M-LB03',
        tournamentId: 'T0001',
        teamA: 'Suraj Patel',
        teamB: 'Arjun Mehta',
        round: 'Quarter final',
        category: LeaderboardCategory.mensSingles,
        periods: const [(21, 14), (21, 16)],
        ago: const Duration(days: 2),
      ),
      fin(
        id: 'M-LB04',
        tournamentId: 'T0001',
        teamA: 'Rohan Verma',
        teamB: 'Dev Nair',
        round: 'Quarter final',
        category: LeaderboardCategory.mensSingles,
        periods: const [(21, 18), (19, 21), (21, 17)],
        ago: const Duration(days: 2, hours: 3),
      ),
      fin(
        id: 'M-LB05',
        tournamentId: 'T0006',
        teamA: 'Rohan Verma',
        teamB: 'Suraj Patel',
        round: 'Final',
        category: LeaderboardCategory.mensSingles,
        periods: const [(21, 15), (18, 21), (21, 19)],
        ago: const Duration(days: 36),
        court: 'Centre Court',
      ),
      fin(
        id: 'M-LB06',
        tournamentId: 'T0006',
        teamA: 'Suraj Patel',
        teamB: 'Dev Nair',
        round: 'Semi final',
        category: LeaderboardCategory.mensSingles,
        periods: const [(21, 16), (21, 14)],
        ago: const Duration(days: 37),
      ),
      fin(
        id: 'M-LB07',
        tournamentId: 'T0006',
        teamA: 'Rohan Verma',
        teamB: 'Arjun Mehta',
        round: 'Semi final',
        category: LeaderboardCategory.mensSingles,
        periods: const [(19, 21), (21, 17), (21, 18)],
        ago: const Duration(days: 37, hours: 2),
      ),
      fin(
        id: 'M-LB08',
        tournamentId: 'T0002',
        teamA: 'Suraj Patel',
        teamB: 'Rohan Verma',
        round: 'League · Match 3',
        category: LeaderboardCategory.mensSingles,
        periods: const [(21, 19), (21, 17)],
        ago: const Duration(days: 1),
        court: 'Court A',
      ),
      fin(
        id: 'M-LB09',
        tournamentId: 'T0002',
        teamA: 'Dev Nair',
        teamB: 'Arjun Mehta',
        round: 'League · Match 4',
        category: LeaderboardCategory.mensSingles,
        periods: const [(21, 18), (21, 16)],
        ago: const Duration(days: 1, hours: 2),
        court: 'Court B',
      ),
      // --- Women's singles ---
      fin(
        id: 'M-LB10',
        tournamentId: 'T0006',
        teamA: 'Ananya Iyer',
        teamB: 'Kiran Shah',
        round: 'Final',
        category: LeaderboardCategory.womensSingles,
        periods: const [(21, 19), (21, 17)],
        ago: const Duration(days: 35),
        court: 'Court 2',
      ),
      fin(
        id: 'M-LB11',
        tournamentId: 'T0006',
        teamA: 'Ananya Iyer',
        teamB: 'Priya Rao',
        round: 'Semi final',
        category: LeaderboardCategory.womensSingles,
        periods: const [(21, 12), (21, 15)],
        ago: const Duration(days: 36),
      ),
      fin(
        id: 'M-LB12',
        tournamentId: 'T0001',
        teamA: 'Ananya Iyer',
        teamB: 'Kiran Shah',
        round: 'Group stage',
        category: LeaderboardCategory.womensSingles,
        periods: const [(21, 16), (21, 14)],
        ago: const Duration(days: 2, hours: 5),
        court: 'Court 2',
      ),
      fin(
        id: 'M-LB13',
        tournamentId: 'T0001',
        teamA: 'Kiran Shah',
        teamB: 'Meera Joshi',
        round: 'Group stage',
        category: LeaderboardCategory.womensSingles,
        periods: const [(21, 18), (21, 19)],
        ago: const Duration(days: 2, hours: 7),
        court: 'Court 3',
      ),
      fin(
        id: 'M-LB14',
        tournamentId: 'T0002',
        teamA: 'Ananya Iyer',
        teamB: 'Neha Desai',
        round: 'League · Match 2',
        category: LeaderboardCategory.womensSingles,
        periods: const [(21, 11), (21, 13)],
        ago: const Duration(hours: 30),
        court: 'Court C',
      ),
      // --- Men's doubles ---
      fin(
        id: 'M-LB15',
        tournamentId: 'T0006',
        teamA: 'Suraj Patel / Rohan Verma',
        teamB: 'Dev Nair / Arjun Mehta',
        round: 'Final',
        category: LeaderboardCategory.mensDoubles,
        periods: const [(21, 18), (19, 21), (21, 16)],
        ago: const Duration(days: 34),
        court: 'Court 3',
      ),
      fin(
        id: 'M-LB16',
        tournamentId: 'T0002',
        teamA: 'Suraj Patel / Dev Nair',
        teamB: 'Rohan Verma / Arjun Mehta',
        round: 'League · Match 5',
        category: LeaderboardCategory.mensDoubles,
        periods: const [(21, 18), (21, 19)],
        ago: const Duration(hours: 20),
        court: 'Court A',
      ),
      fin(
        id: 'M-LB17',
        tournamentId: 'T0002',
        teamA: 'Rohan Verma / Arjun Mehta',
        teamB: 'Vikram Singh / Karan Malhotra',
        round: 'League · Match 6',
        category: LeaderboardCategory.mensDoubles,
        periods: const [(21, 15), (21, 14)],
        ago: const Duration(hours: 18),
        court: 'Court B',
      ),
      fin(
        id: 'M-LB18',
        tournamentId: 'T0002',
        teamA: 'Suraj Patel / Dev Nair',
        teamB: 'Vikram Singh / Karan Malhotra',
        round: 'League · Match 7',
        category: LeaderboardCategory.mensDoubles,
        periods: const [(21, 12), (21, 18)],
        ago: const Duration(hours: 16),
        court: 'Court A',
      ),
      // --- Women's doubles ---
      fin(
        id: 'M-LB19',
        tournamentId: 'T0006',
        teamA: 'Ananya Iyer / Priya Rao',
        teamB: 'Kiran Shah / Meera Joshi',
        round: 'Final',
        category: LeaderboardCategory.womensDoubles,
        periods: const [(21, 14), (21, 12)],
        ago: const Duration(days: 33),
        court: 'Court 4',
      ),
      fin(
        id: 'M-LB20',
        tournamentId: 'T0002',
        teamA: 'Ananya Iyer / Priya Rao',
        teamB: 'Kiran Shah / Meera Joshi',
        round: 'League · Match 1',
        category: LeaderboardCategory.womensDoubles,
        periods: const [(21, 17), (21, 15)],
        ago: const Duration(hours: 28),
        court: 'Court D',
      ),
      fin(
        id: 'M-LB21',
        tournamentId: 'T0002',
        teamA: 'Kiran Shah / Meera Joshi',
        teamB: 'Neha Desai / Priya Rao',
        round: 'League · Match 3',
        category: LeaderboardCategory.womensDoubles,
        periods: const [(18, 21), (21, 16), (21, 14)],
        ago: const Duration(hours: 22),
        court: 'Court C',
      ),
    ];
  }

  void _seed() {
    final now = DateTime.now();

    Tournament t({
      required String id,
      required String name,
      required String location,
      required int startOffsetDays,
      required int lengthDays,
      required TournamentStatus status,
      TournamentFormat format = TournamentFormat.knockout,
      int maxParticipants = 32,
      int entryFee = 500,
      String organizerId = 'ORG01',
      String organizerName = 'sports1',
      String? description,
    }) =>
        Tournament(
          id: id,
          name: name,
          sport: Sport.badminton,
          location: location,
          start: now.add(Duration(days: startOffsetDays)),
          end: now.add(Duration(days: startOffsetDays + lengthDays)),
          format: format,
          maxParticipants: maxParticipants,
          entryFee: entryFee,
          description: description ??
              'Official badminton tournament on sports1. Register, play, and follow every rally with live scoring.',
          organizerId: organizerId,
          organizerName: organizerName,
          status: status,
        );

    tournaments.addAll([
      t(
        id: 'T0001',
        name: 'City Smash Open 2026',
        location: 'Khar Gymkhana, Mumbai',
        startOffsetDays: -1,
        lengthDays: 3,
        status: TournamentStatus.live,
        maxParticipants: 64,
        entryFee: 800,
      ),
      t(
        id: 'T0002',
        name: 'Corporate Badminton Cup',
        location: 'BKC Sports Hub',
        startOffsetDays: -2,
        lengthDays: 4,
        status: TournamentStatus.live,
        format: TournamentFormat.league,
        maxParticipants: 24,
        entryFee: 1200,
      ),
      t(
        id: 'T0003',
        name: 'Monsoon Doubles Challenge',
        location: 'Andheri Sports Complex',
        startOffsetDays: 5,
        lengthDays: 2,
        status: TournamentStatus.upcoming,
        format: TournamentFormat.roundRobin,
        maxParticipants: 32,
        entryFee: 600,
      ),
      t(
        id: 'T0004',
        name: 'Youth Shuttle Series',
        location: 'Powai Indoor Arena',
        startOffsetDays: 12,
        lengthDays: 2,
        status: TournamentStatus.upcoming,
        maxParticipants: 48,
        entryFee: 400,
      ),
      t(
        id: 'T0005',
        name: 'Weekend Shuttle Bash',
        location: 'Smash Club, Mumbai',
        startOffsetDays: 2,
        lengthDays: 1,
        status: TournamentStatus.upcoming,
        format: TournamentFormat.roundRobin,
        maxParticipants: 16,
        entryFee: 0,
        organizerId: 'local-google-user',
        organizerName: 'Yash Devloper Dubal',
        description:
            'Your demo tournament. Go LIVE, add matches, and tap scores — viewers see every point instantly.',
      ),
      t(
        id: 'T0006',
        name: 'West Coast Masters 2025',
        location: 'Pune Badminton Academy',
        startOffsetDays: -40,
        lengthDays: 4,
        status: TournamentStatus.completed,
        maxParticipants: 32,
        entryFee: 1000,
      ),
    ]);

    matches.addAll([
      LiveMatch(
        id: 'M0001',
        tournamentId: 'T0001',
        teamA: 'Suraj Patel',
        teamB: 'Rohan Verma',
        round: 'Semi final',
        court: 'Court 1',
        startTime: now.subtract(const Duration(minutes: 25)),
        status: LiveMatchStatus.live,
        category: LeaderboardCategory.mensSingles,
        scoreA: 14,
        scoreB: 11,
        periods: const [(21, 18)],
        periodLabel: 'Game 2',
        playedStartedAt: now.toUtc().subtract(const Duration(minutes: 25)),
        currentSetStartedAt: now.toUtc().subtract(const Duration(minutes: 12)),
        setDurationsSeconds: const [780],
      ),
      LiveMatch(
        id: 'M0002',
        tournamentId: 'T0001',
        teamA: 'Ananya Iyer',
        teamB: 'Kiran Shah',
        round: 'Semi final',
        court: 'Court 2',
        startTime: now.subtract(const Duration(minutes: 10)),
        status: LiveMatchStatus.live,
        category: LeaderboardCategory.womensSingles,
        scoreA: 8,
        scoreB: 6,
        periodLabel: 'Game 1',
        playedStartedAt: now.toUtc().subtract(const Duration(minutes: 10)),
        currentSetStartedAt: now.toUtc().subtract(const Duration(minutes: 10)),
      ),
      LiveMatch(
        id: 'M0003',
        tournamentId: 'T0001',
        teamA: 'Dev Nair',
        teamB: 'Arjun Mehta',
        round: 'Quarter final',
        court: 'Court 3',
        startTime: now.add(const Duration(hours: 2)),
        status: LiveMatchStatus.upcoming,
        category: LeaderboardCategory.mensSingles,
        periodLabel: 'Game 1',
      ),
      LiveMatch(
        id: 'M0004',
        tournamentId: 'T0002',
        teamA: 'Suraj Patel / Dev Nair',
        teamB: 'Rohan Verma / Arjun Mehta',
        round: 'League · Match 5',
        court: 'Court A',
        startTime: now.subtract(const Duration(minutes: 40)),
        status: LiveMatchStatus.live,
        category: LeaderboardCategory.mensDoubles,
        scoreA: 19,
        scoreB: 17,
        periodLabel: 'Game 1',
        playedStartedAt: now.toUtc().subtract(const Duration(minutes: 18)),
        currentSetStartedAt: now.toUtc().subtract(const Duration(minutes: 18)),
      ),
      LiveMatch(
        id: 'M0005',
        tournamentId: 'T0005',
        teamA: 'Suraj Patel',
        teamB: 'Arjun Mehta',
        round: 'Round robin · Match 1',
        court: 'Court 1',
        startTime: now.add(const Duration(days: 2)),
        status: LiveMatchStatus.upcoming,
        category: LeaderboardCategory.mensSingles,
        periodLabel: 'Game 1',
      ),
    ]);

    matches.addAll(_leaderboardDemoMatches(now));

    registrations.addAll([
      Registration(
        tournamentId: 'T0001',
        userId: 'R000252014',
        playerName: 'Suraj Patel',
        registeredAt: now.subtract(const Duration(days: 12)),
      ),
      Registration(
        tournamentId: 'T0001',
        userId: 'R000301226',
        playerName: 'Rohan Verma',
        registeredAt: now.subtract(const Duration(days: 11)),
      ),
      Registration(
        tournamentId: 'T0001',
        userId: 'R000287441',
        playerName: 'Ananya Iyer',
        registeredAt: now.subtract(const Duration(days: 10)),
      ),
      Registration(
        tournamentId: 'T0001',
        userId: 'R000174559',
        playerName: 'Kiran Shah',
        registeredAt: now.subtract(const Duration(days: 9)),
      ),
      Registration(
        tournamentId: 'T0003',
        userId: 'R000265980',
        playerName: 'Dev Nair',
        registeredAt: now.subtract(const Duration(days: 2)),
      ),
      Registration(
        tournamentId: 'T0005',
        userId: 'organizer-entry-seed1',
        playerName: 'Suraj Patel',
        registeredAt: now.subtract(const Duration(days: 1)),
        category: LeaderboardCategory.mensSingles,
        paymentStatus: PaymentStatus.free,
      ),
      Registration(
        tournamentId: 'T0005',
        userId: 'organizer-entry-seed2',
        playerName: 'Rohan Verma',
        registeredAt: now.subtract(const Duration(days: 1)),
        category: LeaderboardCategory.mensSingles,
        paymentStatus: PaymentStatus.free,
      ),
      Registration(
        tournamentId: 'T0005',
        userId: 'organizer-entry-seed3',
        playerName: 'Dev Nair',
        registeredAt: now.subtract(const Duration(hours: 20)),
        category: LeaderboardCategory.mensSingles,
        paymentStatus: PaymentStatus.free,
      ),
      Registration(
        tournamentId: 'T0005',
        userId: 'organizer-entry-seed4',
        playerName: 'Arjun Mehta',
        registeredAt: now.subtract(const Duration(hours: 18)),
        category: LeaderboardCategory.mensSingles,
        paymentStatus: PaymentStatus.free,
      ),
    ]);
  }
}
