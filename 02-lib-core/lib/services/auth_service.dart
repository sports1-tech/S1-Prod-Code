import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../firebase_options.dart';
import '../models/tournament_models.dart';
import 'live_backend.dart';

/// Google Sign-In via Firebase Auth.
///
/// * **Web:** use [GoogleSignIn.renderButton] (via `google_sign_in_web`) and
///   listen to [authenticationEvents], then call [signInFromGoogleAccount].
///   `authenticate()` is not supported on web.
/// * **Mobile:** call [signInWithGoogle] which uses `authenticate()`.
///
/// Session is kept with [Persistence.LOCAL] on web.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  /// Kept for login UI compatibility (web uses GIS button, not redirect).
  static bool webRedirectInProgress = false;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  bool _googleReady = false;
  StreamSubscription<GoogleSignInAuthenticationEvent>? _googleEventsSub;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get firebaseUser => _auth.currentUser;

  /// True when custom UI may call [signInWithGoogle] (not web).
  bool get supportsAuthenticate =>
      _googleReady && GoogleSignIn.instance.supportsAuthenticate();

  AppUser? toAppUser(User? user) {
    if (user == null) return null;
    final name = (user.displayName?.trim().isNotEmpty ?? false)
        ? user.displayName!.trim()
        : (user.email?.split('@').first ?? 'Player');
    return AppUser(
      id: user.uid,
      name: name,
      email: user.email ?? '',
      photoUrl: user.photoURL,
    );
  }

  Future<void> prepareWebAuth() async {
    if (!kIsWeb) return;
    try {
      await _auth
          .setPersistence(Persistence.LOCAL)
          .timeout(const Duration(seconds: 8));
      debugPrint('sports1 auth: Persistence.LOCAL ready');
    } catch (e) {
      debugPrint('sports1 auth: setPersistence failed → $e');
    }
  }

  /// Initialize the Google Sign-In SDK (required before button / authenticate).
  Future<void> ensureGoogleInitialized() async {
    if (_googleReady) return;
    if (kIsWeb) {
      await GoogleSignIn.instance.initialize(
        clientId: DefaultFirebaseOptions.googleWebClientId,
      );
    } else {
      await GoogleSignIn.instance.initialize();
    }
    _googleReady = true;
  }

  /// Stream of Google authentication events (web button + lightweight auth).
  Stream<GoogleSignInAuthenticationEvent> get googleAuthenticationEvents =>
      GoogleSignIn.instance.authenticationEvents;

  /// Hydrates a persisted Firebase session (and any legacy redirect result).
  Future<User?> completePendingRedirect() async {
    if (!kIsWeb) return _auth.currentUser;

    User? user;
    var fromRedirect = false;
    try {
      final result =
          await _auth.getRedirectResult().timeout(const Duration(seconds: 10));
      user = result.user;
      fromRedirect = user != null;
      debugPrint('sports1 auth: getRedirectResult uid=${user?.uid}');
    } on TimeoutException {
      debugPrint(
        'sports1 auth: getRedirectResult stalled — ignoring stale pending redirect.',
      );
    } on FirebaseAuthException catch (e) {
      debugPrint('sports1 auth: redirect error ${e.code} — ${e.message}');
    } catch (e) {
      debugPrint('sports1 auth: redirect error → $e');
    }

    user ??= _auth.currentUser;
    if (user != null) {
      unawaited(_persistUser(user, freshLogin: fromRedirect));
      debugPrint('sports1 auth: restored uid=${user.uid}');
      return user;
    }

    try {
      user = await _auth
          .authStateChanges()
          .timeout(const Duration(seconds: 4))
          .firstWhere((u) => u != null, orElse: () => null);
    } catch (_) {
      user = _auth.currentUser;
    }
    if (user != null) {
      unawaited(_persistUser(user, freshLogin: false));
    }
    debugPrint('sports1 auth: restored uid=${user?.uid}');
    return user;
  }

  /// Mobile / desktop interactive Google Sign-In → Firebase user.
  Future<AppUser?> signInWithGoogle() async {
    if (!DefaultFirebaseOptions.isConfigured) {
      throw StateError('Firebase is not configured. See FIREBASE_SETUP.md.');
    }

    webRedirectInProgress = false;
    await ensureGoogleInitialized();

    if (!GoogleSignIn.instance.supportsAuthenticate()) {
      throw StateError(
        'On web, use the Google Sign-In button (authenticate is not supported).',
      );
    }

    try {
      final googleUser = await GoogleSignIn.instance.authenticate(
        scopeHint: const ['email', 'profile'],
      );
      return signInFromGoogleAccount(googleUser);
    } on TimeoutException {
      throw StateError(
        'Google Sign-In timed out. Check your connection and try again.',
      );
    } on GoogleSignInException catch (e) {
      if (_isGoogleCancel(e)) {
        debugPrint('sports1 auth: Google Sign-In cancelled (${e.code})');
        return null;
      }
      throw StateError(
        e.description?.trim().isNotEmpty == true
            ? e.description!.trim()
            : 'Google Sign-In failed (${e.code.name}).',
      );
    } on FirebaseAuthException catch (e) {
      throw StateError(_mapFirebaseError(e));
    } catch (e) {
      if (e is StateError) rethrow;
      final text = e.toString().toLowerCase();
      if (text.contains('cancel') || text.contains('closed')) return null;
      debugPrint('sports1 auth: sign-in failed → ${e.runtimeType}: $e');
      throw StateError('Google Sign-In failed. Try again.');
    }
  }

  /// Completes Firebase Auth from a [GoogleSignInAccount] (web button path).
  Future<AppUser?> signInFromGoogleAccount(GoogleSignInAccount account) async {
    if (!DefaultFirebaseOptions.isConfigured) {
      throw StateError('Firebase is not configured. See FIREBASE_SETUP.md.');
    }

    try {
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw StateError('Google Sign-In did not return an ID token.');
      }

      final credential = await _auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
      final user = credential.user;
      if (user == null) {
        throw StateError('Google Sign-In succeeded but no user was returned.');
      }
      debugPrint('sports1 auth: credential sign-in uid=${user.uid}');
      unawaited(_persistUser(user, freshLogin: true));
      return toAppUser(user)!;
    } on FirebaseAuthException catch (e) {
      throw StateError(_mapFirebaseError(e));
    }
  }

  static final _emailPattern = RegExp(r'^[^\s@<>,;]+@[^\s@<>,;]+\.[^\s@<>,;]+$');

  /// Testing site only. A visitor with the link is signed in quietly, with no
  /// email form, so Host and registration work. The same browser keeps the
  /// same account.
  Future<AppUser?> signInAnonymously() async {
    if (!DefaultFirebaseOptions.isStaging) {
      throw StateError('Guest sign-in is only available on the testing site.');
    }
    try {
      final cred = await _auth.signInAnonymously();
      final user = cred.user;
      if (user == null) {
        throw StateError('Sign-in didn’t complete. Try again.');
      }
      debugPrint('sports1 auth: anonymous sign-in uid=${user.uid}');
      unawaited(_persistUser(user, freshLogin: true));
      return toAppUser(user);
    } on FirebaseAuthException catch (e) {
      throw StateError(switch (e.code) {
        'operation-not-allowed' || 'auth/operation-not-allowed' =>
          'Guest sign-in is not enabled for the testing site yet.',
        'network-request-failed' =>
          'Network error. Check your connection and try again.',
        _ => e.message?.trim().isNotEmpty == true
            ? e.message!.trim()
            : 'Sign-in failed (${e.code}).',
      });
    }
  }

  /// Testing site only ([AppConfig.emailOnlySignIn]): any email signs in with
  /// no password and no inbox check. The Firebase password is derived from the
  /// email, so the same address maps to the same account on every device.
  /// Never enable this on production.
  Future<AppUser?> signInWithEmailOnly(String rawEmail) async {
    if (!DefaultFirebaseOptions.isStaging) {
      throw StateError('Email sign-in is only available on the testing site.');
    }
    final email = rawEmail.trim().toLowerCase();
    if (!_emailPattern.hasMatch(email) || email.length > 160) {
      throw StateError('Enter a valid email address.');
    }
    final password = 'sports1-testing:$email';
    try {
      User? user;
      try {
        final cred = await _auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
        user = cred.user;
      } on FirebaseAuthException catch (e) {
        const missing = {
          'user-not-found',
          'invalid-credential',
          'invalid-login-credentials',
          'wrong-password',
        };
        if (!missing.contains(e.code)) rethrow;
        final cred = await _auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        user = cred.user;
      }
      if (user == null) {
        throw StateError('Sign-in didn’t complete. Try again.');
      }
      debugPrint('sports1 auth: email sign-in uid=${user.uid}');
      unawaited(_persistUser(user, freshLogin: true));
      return toAppUser(user);
    } on FirebaseAuthException catch (e) {
      throw StateError(switch (e.code) {
        'operation-not-allowed' || 'auth/operation-not-allowed' =>
          'Email sign-in is not enabled for the testing site yet. In Firebase '
              'Console → sportsone-testing → Authentication → Sign-in method, '
              'enable Email/Password and save.',
        'email-already-in-use' =>
          'This email is already linked to a different sign-in method.',
        'network-request-failed' =>
          'Network error. Check your connection and try again.',
        _ => e.message?.trim().isNotEmpty == true
            ? e.message!.trim()
            : 'Sign-in failed (${e.code}).',
      });
    }
  }

  static bool _isGoogleCancel(GoogleSignInException e) {
    return e.code == GoogleSignInExceptionCode.canceled ||
        e.code == GoogleSignInExceptionCode.interrupted ||
        e.code == GoogleSignInExceptionCode.uiUnavailable;
  }

  /// Closed picker, no prior Google session, or a popup the browser blocked
  /// before the visitor tapped anything. These must not surface in the UI.
  static bool isQuietAuthFailure(Object error) {
    if (error is GoogleSignInException) return _isGoogleCancel(error);
    final text = error.toString().toLowerCase();
    return text.contains('cancel') ||
        text.contains('interrupted') ||
        text.contains('uiunavailable');
  }

  /// A sentence safe to show, or null when the failure should stay silent.
  static String? userFacingAuthError(Object error) {
    if (isQuietAuthFailure(error)) return null;
    if (error is StateError) {
      final message = error.message.trim();
      if (message.isEmpty || _looksInternal(message)) {
        return 'Sign-in didn’t complete. Try again.';
      }
      return message;
    }
    if (error is GoogleSignInException) {
      final description = error.description?.trim();
      if (description != null &&
          description.isNotEmpty &&
          !_looksInternal(description)) {
        return description;
      }
      return 'Sign-in didn’t complete. Try again.';
    }
    final text = error.toString().trim();
    for (final prefix in const [
      'Bad state: ',
      'StateError: ',
      'Exception: ',
    ]) {
      if (text.startsWith(prefix)) {
        final rest = text.substring(prefix.length).trim();
        if (rest.isEmpty || _looksInternal(rest)) {
          return 'Sign-in didn’t complete. Try again.';
        }
        return rest;
      }
    }
    if (text.isEmpty || _looksInternal(text)) {
      return 'Sign-in didn’t complete. Try again.';
    }
    return text;
  }

  static bool _looksInternal(String text) {
    final t = text.toLowerCase();
    return t.contains('exception') ||
        t.contains('googlesignin') ||
        t.contains('null, null') ||
        t.contains('code:');
  }

  static String _mapFirebaseError(FirebaseAuthException e) {
    return switch (e.code) {
      'auth/unauthorized-domain' ||
      'unauthorized-domain' =>
        'This domain is not authorized for Google Sign-In. '
            'Add it under Firebase Console → Authentication → Settings → '
            'Authorized domains.',
      'auth/operation-not-allowed' ||
      'operation-not-allowed' =>
        'Google Sign-In is not enabled. In Firebase Console → Authentication → '
            'Sign-in method, enable Google and save.',
      'auth/network-request-failed' ||
      'network-request-failed' =>
        'Network error during Google Sign-In. Check your connection and try again.',
      'auth/account-exists-with-different-credential' ||
      'account-exists-with-different-credential' =>
        'An account already exists with the same email but a different sign-in method.',
      'auth/invalid-credential' ||
      'invalid-credential' =>
        'Google credential was rejected. Try again, or check that the Web '
            'client ID matches Firebase Authentication → Google.',
      _ => e.message?.trim().isNotEmpty == true
          ? e.message!.trim()
          : 'Google Sign-In failed (${e.code}).',
    };
  }

  Future<void> _persistUser(User user, {required bool freshLogin}) async {
    final appUser = toAppUser(user);
    if (appUser == null) return;
    final provider = user.providerData.isNotEmpty
        ? user.providerData.first.providerId
        : 'google';
    await LiveBackend.instance.saveUser(
      user: appUser,
      incrementLogin: freshLogin,
      emailVerified: user.emailVerified,
      provider: provider,
    );
  }

  Future<void> signOut() async {
    try {
      if (_googleReady) {
        await GoogleSignIn.instance.signOut();
      }
    } catch (_) {}
    await _auth.signOut();
  }

  void disposeGoogleListeners() {
    _googleEventsSub?.cancel();
    _googleEventsSub = null;
  }
}
