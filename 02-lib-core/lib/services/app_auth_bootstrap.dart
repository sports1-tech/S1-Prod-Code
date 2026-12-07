import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../state/app_state.dart';
import 'firebase_bootstrap.dart';
import 'local_auth_service.dart';

/// Boots auth for the current mode.
///
/// Local mode wires a one-click fake Google user and never touches Firebase.
/// Flip [AppConfig.useFirebase] when a live project is ready.
Future<void> bootstrapAppAuth() async {
  if (!AppConfig.useFirebase) {
    await _bootstrapLocalAuth();
    return;
  }
  await initFirebaseAuth();
}

Future<void> _bootstrapLocalAuth() async {
  final app = AppState.instance;
  final auth = LocalAuthService.instance;

  try {
    await auth.restore();
    // Skip the login screen while Google Sign-In is disabled.
    if (auth.currentUser == null) {
      await auth.signInWithGoogle();
    }
    await app.bootstrapAuth(
      authStateChanges: auth.authStateChanges,
      currentUser: () => auth.currentUser,
      signIn: auth.signInWithGoogle,
      signOut: auth.signOut,
    );
    app.recordAuthError(null);
    debugPrint('sports1 auth: local mode — one-click fake Google sign-in');
  } catch (e, st) {
    debugPrint('sports1 auth: local bootstrap failed → $e\n$st');
    app.recordAuthError('Local sign-in could not start ($e).');
    app.markAuthReady();
  }
}
