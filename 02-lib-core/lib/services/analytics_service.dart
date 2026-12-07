import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';
import '../state/app_state.dart';

/// Production GA4 collection (page views + basic user activity).
///
/// No-ops on staging / when Analytics is not configured, so test deploys never
/// pollute live behaviour data.
class AnalyticsService {
  AnalyticsService._();
  static final AnalyticsService instance = AnalyticsService._();

  FirebaseAnalytics? _analytics;
  String? _lastScreen;
  String? _lastUserId;
  VoidCallback? _appListener;
  bool _ready = false;

  bool get isEnabled {
    if (!DefaultFirebaseOptions.isConfigured) return false;
    if (DefaultFirebaseOptions.isStaging) return false;
    final mid = DefaultFirebaseOptions.web.measurementId;
    return mid != null && mid.isNotEmpty;
  }

  /// Call once after [Firebase.initializeApp] succeeds.
  Future<void> start() async {
    if (_ready || !isEnabled) return;
    try {
      final analytics = FirebaseAnalytics.instance;
      await analytics.setAnalyticsCollectionEnabled(true);
      _analytics = analytics;
      _ready = true;
      await analytics.logAppOpen();
      _listenAuth();
      debugPrint('sports1 analytics: started (GA4)');
    } catch (e, st) {
      debugPrint('sports1 analytics: start failed → $e\n$st');
    }
  }

  void _listenAuth() {
    _lastUserId = AppState.instance.currentUser?.id;
    _appListener ??= () {
      final id = AppState.instance.currentUser?.id;
      if (id == _lastUserId) return;
      final previous = _lastUserId;
      _lastUserId = id;
      if (id != null) {
        unawaited(_onSignedIn(id));
      } else if (previous != null) {
        unawaited(_onSignedOut());
      }
    };
    AppState.instance.addListener(_appListener!);
    final existing = AppState.instance.currentUser;
    if (existing != null) {
      unawaited(_onSignedIn(existing.id, fromRestore: true));
    }
  }

  Future<void> _onSignedIn(String userId, {bool fromRestore = false}) async {
    final a = _analytics;
    if (a == null) return;
    try {
      await a.setUserId(id: userId);
      if (!fromRestore) {
        await a.logLogin(loginMethod: 'google');
      }
    } catch (e) {
      debugPrint('sports1 analytics: sign-in log failed → $e');
    }
  }

  Future<void> _onSignedOut() async {
    final a = _analytics;
    if (a == null) return;
    try {
      await a.logEvent(name: 'logout');
      await a.setUserId(id: null);
    } catch (e) {
      debugPrint('sports1 analytics: sign-out log failed → $e');
    }
  }

  /// SPA screen / route change.
  Future<void> logScreen(Uri uri) async {
    final a = _analytics;
    if (a == null || !_ready) return;
    final name = _screenName(uri);
    if (name == _lastScreen) return;
    _lastScreen = name;
    try {
      await a.logScreenView(screenName: name, screenClass: 'sports1');
    } catch (e) {
      debugPrint('sports1 analytics: screen log failed → $e');
    }
  }

  Future<void> logEvent(String name, [Map<String, Object>? params]) async {
    final a = _analytics;
    if (a == null || !_ready) return;
    try {
      await a.logEvent(name: name, parameters: params);
    } catch (e) {
      debugPrint('sports1 analytics: event $name failed → $e');
    }
  }

  /// Homepage / list banner or cover card → tournament page.
  Future<void> logTournamentBannerClick({
    required String tournamentId,
    String? tournamentName,
    String source = 'home',
  }) {
    return logEvent('tournament_banner_click', {
      'tournament_id': _clip(tournamentId),
      if (tournamentName != null && tournamentName.isNotEmpty)
        'tournament_name': _clip(tournamentName, 100),
      'source': _clip(source, 40),
    });
  }

  /// User tapped Register / Join waitlist on a tournament page.
  Future<void> logRegisterClick({
    required String tournamentId,
    String? tournamentName,
    String source = 'tournament_page',
  }) {
    return logEvent('register_click', {
      'tournament_id': _clip(tournamentId),
      if (tournamentName != null && tournamentName.isNotEmpty)
        'tournament_name': _clip(tournamentName, 100),
      'source': _clip(source, 40),
    });
  }

  /// Registration sheet opened (details / KYC step).
  Future<void> logRegistrationStart({
    required String tournamentId,
    String? tournamentName,
    int categoryCount = 0,
  }) {
    return logEvent('registration_start', {
      'tournament_id': _clip(tournamentId),
      if (tournamentName != null && tournamentName.isNotEmpty)
        'tournament_name': _clip(tournamentName, 100),
      'category_count': categoryCount,
    });
  }

  /// Checkout started (Razorpay or offline UPI submit).
  Future<void> logPaymentInitiate({
    required String tournamentId,
    String method = 'razorpay',
    int? valueInr,
    int categoryCount = 0,
  }) async {
    final a = _analytics;
    if (a == null || !_ready) return;
    final params = <String, Object>{
      'tournament_id': _clip(tournamentId),
      'method': _clip(method, 40),
      'category_count': categoryCount,
      if (valueInr != null) 'value': valueInr,
      'currency': 'INR',
    };
    try {
      await a.logEvent(name: 'payment_initiate', parameters: params);
      await a.logBeginCheckout(
        currency: 'INR',
        value: valueInr?.toDouble(),
        parameters: {
          'tournament_id': _clip(tournamentId),
          'category_count': categoryCount,
        },
      );
    } catch (e) {
      debugPrint('sports1 analytics: payment_initiate failed → $e');
    }
  }

  /// Online payment succeeded (before registration write).
  Future<void> logPaymentSuccess({
    required String tournamentId,
    String? paymentId,
    int? valueInr,
  }) async {
    final a = _analytics;
    if (a == null || !_ready) return;
    final params = <String, Object>{
      'tournament_id': _clip(tournamentId),
      if (paymentId != null && paymentId.isNotEmpty)
        'transaction_id': _clip(paymentId, 100),
      if (valueInr != null) 'value': valueInr,
      'currency': 'INR',
    };
    try {
      await a.logEvent(name: 'payment_success', parameters: params);
      if (valueInr != null) {
        await a.logPurchase(
          currency: 'INR',
          value: valueInr.toDouble(),
          transactionId: paymentId,
        );
      }
    } catch (e) {
      debugPrint('sports1 analytics: payment_success failed → $e');
    }
  }

  static String _clip(String value, [int max = 100]) {
    final t = value.trim();
    if (t.length <= max) return t;
    return t.substring(0, max);
  }

  /// Collapse dynamic IDs so GA4 reports stay readable.
  static String _screenName(Uri uri) {
    var path = uri.path;
    if (path.isEmpty || path == '/') return 'home';
    path = path.replaceAll(RegExp(r'/+$'), '');
    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'home';

    if (parts.length >= 2) {
      switch (parts[0]) {
        case 'tournament':
          if (parts.length >= 3 && parts[2] == 'umpire') return 'umpire';
          return 'tournament_detail';
        case 'match':
          return 'match';
        case 'live':
          return 'live_tournament';
        case 'host':
          return 'host_profile';
        case 'player':
          return 'player_profile';
        case 'stats':
          return 'player_stats';
        case 'organizer':
          if (parts.length >= 2 && parts[1] == 'manage') {
            return 'organizer_manage';
          }
          if (parts.length >= 2 && parts[1] == 'create') {
            return 'organizer_create';
          }
          if (parts.length >= 2 && parts[1] == 'edit') {
            return 'organizer_edit';
          }
          if (parts.length >= 2 && parts[1] == 'spectator') {
            return 'spectator_screen';
          }
          return 'organizer';
        case 'search':
          return 'search';
      }
    }
    return parts.join('_');
  }
}
