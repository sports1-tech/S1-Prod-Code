import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../firebase_options.dart';
import '../state/app_state.dart';
import 'analytics_service.dart';
import 'auth_service.dart';
import 'live_backend.dart';

Future<void>? _inFlight;

/// Initializes Firebase and finishes any pending Google redirect.
///
/// Concurrent callers share one attempt: the login button can retry this while
/// startup is still running, and injecting the Firebase SDK scripts twice can
/// deadlock the handshake. Once an attempt settles, a later call retries fresh.
///
/// Every failure path records a reason on [AppState.authError] — a silent
/// failure here used to leave the login button permanently dead.
Future<void> initFirebaseAuth() {
  return _inFlight ??= _initFirebaseAuth().whenComplete(() => _inFlight = null);
}

Future<void> _initFirebaseAuth() async {
  final app = AppState.instance;

  if (!AppConfig.useFirebase) {
    debugPrint('sports1 auth: AppConfig.useFirebase is false — skip Firebase');
    app.markAuthReady();
    return;
  }

  if (!DefaultFirebaseOptions.isConfigured) {
    app.recordAuthError(
      'Firebase is not configured yet. See FIREBASE_SETUP.md.',
    );
    app.markAuthReady();
    return;
  }

  try {
    // Generous: this no longer blocks first paint, and the SDK download can be
    // slow on venue wifi. Only a genuinely dead connection should hit this.
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)
        .timeout(const Duration(seconds: 90));
  } catch (e, st) {
    debugPrint('sports1 auth: initializeApp failed → $e\n$st');
    app.recordAuthError('Firebase did not start ($e). Reload to try again.');
    app.markAuthReady();
    return;
  }

  // GA4 — page views + login activity (production only; see AnalyticsService).
  unawaited(AnalyticsService.instance.start());

  // Opens the shared live-score connection. Spectators can read without
  // signing in; AppState still gates writes on a signed-in organizer.
  try {
    await LiveBackend.instance.attach();
    AppState.instance.attachRemote();
  } catch (e, st) {
    debugPrint('sports1 live: backend attach failed → $e\n$st');
  }

  final auth = AuthService.instance;

  // Wire sign-in FIRST. Resolving a redirect can stall on a stale
  // `pendingRedirect` marker, and doing that before wiring left the login
  // button permanently dead.
  try {
    await auth.prepareWebAuth();
    // GIS must be initialized before the login page can render the web button.
    if (!AppConfig.emailOnlySignIn) {
      try {
        await auth.ensureGoogleInitialized();
      } catch (e) {
        debugPrint('sports1 auth: GoogleSignIn.initialize deferred → $e');
      }
    }
    await app.bootstrapAuth(
      authStateChanges: auth.authStateChanges.map(auth.toAppUser),
      currentUser: () => auth.toAppUser(auth.firebaseUser),
      signIn: auth.signInWithGoogle,
      signOut: auth.signOut,
    );
    if (AppConfig.emailOnlySignIn && auth.firebaseUser == null) {
      final guest = await auth.signInAnonymously();
      if (guest != null) app.setCurrentUser(guest);
    }
    app.recordAuthError(null);
  } catch (e, st) {
    debugPrint('sports1 auth: bootstrap failed → $e\n$st');
    app.recordAuthError('Google Sign-In could not start ($e).');
    app.markAuthReady();
    return;
  }

  // Then settle a redirect returning from Google. Failing here only means we
  // don't restore that session early; the auth stream still picks it up.
  try {
    final user = await auth.completePendingRedirect();
    if (user != null) {
      app.setCurrentUser(auth.toAppUser(user));
    }
  } catch (e) {
    debugPrint('sports1 auth: redirect completion failed → $e');
  }
}
