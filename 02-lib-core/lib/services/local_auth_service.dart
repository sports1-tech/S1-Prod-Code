import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/tournament_models.dart';
import '../sync/session_store.dart';

/// One-click fake Google sign-in for local testing.
///
/// Persists the session in browser storage so a reload keeps you signed in.
/// Swap out for [AuthService] once [AppConfig.useFirebase] is flipped on.
class LocalAuthService {
  LocalAuthService._();
  static final LocalAuthService instance = LocalAuthService._();

  static const _sessionKey = 'sportsone_local_user_v1';

  /// The one-click fake Google account used in local mode.
  static const AppUser fakeUser = AppUser(
    id: 'local-google-user',
    name: 'Yash Devloper Dubal',
    email: 'yash.dubal@sports1.local',
    photoUrl: null,
  );

  final _controller = StreamController<AppUser?>.broadcast();
  AppUser? _user;

  AppUser? get currentUser => _user;

  Stream<AppUser?> get authStateChanges => _controller.stream;

  /// Restores a previous local session, if any.
  Future<void> restore() async {
    final raw = SessionStore.read(_sessionKey);
    if (raw == null || raw.isEmpty) {
      _user = null;
      return;
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final id = map['id'] as String? ?? fakeUser.id;
      // Keep the in-code fake profile as source of truth so name changes apply
      // without forcing a sign-out.
      if (id == fakeUser.id) {
        _persist(fakeUser);
        debugPrint('sports1 auth: restored local user ${fakeUser.email}');
        return;
      }
      _user = AppUser(
        id: id,
        name: map['name'] as String? ?? fakeUser.name,
        email: map['email'] as String? ?? fakeUser.email,
        photoUrl: map['photoUrl'] as String?,
      );
      debugPrint('sports1 auth: restored local user ${_user!.email}');
    } catch (e) {
      debugPrint('sports1 auth: corrupt local session → $e');
      SessionStore.clear(_sessionKey);
      _user = null;
    }
  }

  Future<AppUser?> signInWithGoogle() async {
    _persist(fakeUser);
    return fakeUser;
  }

  Future<void> signOut() async {
    _user = null;
    SessionStore.clear(_sessionKey);
    _controller.add(null);
  }

  void _persist(AppUser user) {
    _user = user;
    SessionStore.write(
      _sessionKey,
      jsonEncode({
        'id': user.id,
        'name': user.name,
        'email': user.email,
        'photoUrl': user.photoUrl,
      }),
    );
    _controller.add(user);
  }
}
