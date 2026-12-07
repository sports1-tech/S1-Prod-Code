import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';
import '../models/tournament_models.dart';

/// Shared live data over Firebase Realtime Database.
///
/// RTDB rather than Firestore for the score hot path: it bills bandwidth
/// instead of per-document reads, so a point tapped courtside costs roughly
/// the same whether five or five hundred spectators are watching. Tournament
/// history and anything needing real queries can live in Firestore later.
class LiveBackend {
  LiveBackend._();
  static final LiveBackend instance = LiveBackend._();

  /// Bump when the payload shape changes so old clients can't corrupt new data.
  static const String schemaVersion = 'v1';

  DatabaseReference? _root;
  StreamSubscription<DatabaseEvent>? _connectionSub;

  bool get isReady => _root != null;

  /// True while the socket is up. Drives "reconnecting" hints for scorers.
  final ValueNotifier<bool> connected = ValueNotifier<bool>(false);

  Future<void> attach() async {
    if (_root != null) return;
    if (!DefaultFirebaseOptions.isRealtimeDbConfigured) {
      debugPrint(
        'sports1 live: Realtime Database URL not set — live scores stay '
        'local to this browser. See FIREBASE_SETUP.md.',
      );
      return;
    }

    try {
      final db = FirebaseDatabase.instance;
      // Venue wifi drops constantly; queue writes on mobile until it returns.
      if (!kIsWeb) {
        db.setPersistenceEnabled(true);
      }
      _root = db.ref(schemaVersion);

      _connectionSub = db.ref('.info/connected').onValue.listen((event) {
        connected.value = event.snapshot.value == true;
      });
      debugPrint(
          'sports1 live: attached to ${DefaultFirebaseOptions.databaseUrl}');
    } catch (e, st) {
      debugPrint('sports1 live: attach failed → $e\n$st');
      _root = null;
    }
  }

  /// Writes only the given paths. Scoped writes are what let two scorers on
  /// different courts update the same tournament without clobbering.
  Future<bool> update(Map<String, Object?> paths) async {
    final root = _root;
    if (paths.isEmpty) return true;
    if (root == null) return false;
    try {
      await root.update(paths);
      return true;
    } catch (e) {
      debugPrint('sports1 live: bulk write rejected → $e');
      // One invalid field used to abort the whole update, so live scores
      // never left this phone. Retry each path on its own.
      var ok = true;
      for (final entry in paths.entries) {
        try {
          await root.update({entry.key: entry.value});
        } catch (e2) {
          ok = false;
          debugPrint('sports1 live: write rejected ${entry.key} → $e2');
        }
      }
      return ok;
    }
  }

  String get _host {
    if (kIsWeb) {
      final host = Uri.base.host;
      return host.isEmpty ? 'web' : host;
    }
    return defaultTargetPlatform.name;
  }

  static String _clip(String value, int max) {
    final trimmed = value.trim();
    if (trimmed.length <= max) return trimmed;
    return trimmed.substring(0, max);
  }

  /// Upserts the Google user's profile. Call with [incrementLogin] only after
  /// a real credential sign-in, not on a restored session.
  Future<void> saveUser({
    required AppUser user,
    bool incrementLogin = false,
    bool emailVerified = false,
    String provider = 'google',
  }) async {
    final root = _root;
    if (root == null || user.id.isEmpty) return;
    final now = DateTime.now().toIso8601String();
    final path = 'users/${user.id}';
    try {
      final snap = await root.child(path).get();
      final existed = snap.exists;
      var loginCount = 0;
      String? firstSeenAt;
      if (snap.value is Map) {
        final data = Map<Object?, Object?>.from(snap.value as Map);
        loginCount = (data['loginCount'] as num?)?.toInt() ?? 0;
        final seen = data['firstSeenAt'];
        if (seen is String && seen.isNotEmpty) firstSeenAt = seen;
      }

      final existingPhoto =
          snap.value is Map ? (snap.value as Map)['photoUrl'] : null;
      final keepCustomPhoto =
          existingPhoto is String && existingPhoto.startsWith('data:');
      final updates = <String, Object?>{
        '$path/id': user.id,
        '$path/name': _clip(user.name, 120),
        '$path/email': _clip(user.email, 160),
        '$path/photoUrl': keepCustomPhoto ? existingPhoto : user.photoUrl,
        '$path/provider': _clip(provider, 40),
        '$path/emailVerified': emailVerified,
        '$path/lastSeenAt': now,
        '$path/host': _host,
      };
      if (!existed) {
        updates['$path/firstSeenAt'] = now;
        updates['$path/loginCount'] = incrementLogin ? 1 : 0;
      } else {
        updates['$path/firstSeenAt'] = firstSeenAt ?? now;
        if (incrementLogin) {
          updates['$path/loginCount'] = loginCount + 1;
          updates['$path/lastLoginAt'] = now;
        }
      }

      await root.update(updates);
      if (incrementLogin) {
        await logActivity(
          type: 'login',
          userId: user.id,
          extra: {'name': _clip(user.name, 120)},
        );
      }
    } catch (e) {
      debugPrint('sports1 live: saveUser failed → $e');
    }
  }

  /// Append-only activity (login, tournament create, registration, …).
  Future<void> logActivity({
    required String type,
    required String userId,
    Map<String, Object?> extra = const {},
  }) async {
    final root = _root;
    if (root == null || userId.isEmpty) return;
    try {
      final key = root.child('events').push().key;
      if (key == null) return;
      await root.update({
        'events/$key': {
          'type': _clip(type, 40),
          'userId': userId,
          'at': DateTime.now().toIso8601String(),
          'host': _host,
          for (final entry in extra.entries)
            if (entry.value != null) entry.key: entry.value,
        },
      });
    } catch (e) {
      debugPrint('sports1 live: logActivity failed → $e');
    }
  }

  /// Phone and a player-uploaded photo, kept on the user's own record.
  Future<({String? phone, String? photoUrl})> readOwnProfile(
      String userId) async {
    final root = _root;
    if (root == null || userId.isEmpty) return (phone: null, photoUrl: null);
    try {
      final snap = await root.child('users/$userId').get();
      if (snap.value is! Map) return (phone: null, photoUrl: null);
      final data = Map<Object?, Object?>.from(snap.value as Map);
      final phone = data['phone'];
      final photo = data['photoUrl'];
      return (
        phone: phone is String && phone.trim().isNotEmpty ? phone.trim() : null,
        photoUrl: photo is String && photo.isNotEmpty ? photo : null,
      );
    } catch (e) {
      debugPrint('sports1 live: readOwnProfile failed → $e');
      return (phone: null, photoUrl: null);
    }
  }

  Future<void> saveOwnProfile({
    required String userId,
    String? phone,
    String? photoUrl,
  }) async {
    final root = _root;
    if (root == null || userId.isEmpty) return;
    final updates = <String, Object?>{};
    if (phone != null) updates['users/$userId/phone'] = _clip(phone, 20);
    if (photoUrl != null) updates['users/$userId/photoUrl'] = photoUrl;
    if (updates.isEmpty) return;
    await root.update(updates);
  }

  /// Opt in/out of an email when this match goes live (bell on live page).
  Future<void> setMatchEmailAlert({
    required String matchId,
    required String tournamentId,
    required AppUser user,
    required bool enabled,
  }) async {
    final root = _root;
    if (root == null || matchId.isEmpty || user.id.isEmpty) return;
    final path = 'matchAlerts/$matchId/${user.id}';
    try {
      if (!enabled) {
        await root.child(path).remove();
        return;
      }
      await root.child(path).set({
        'userId': user.id,
        'email': _clip(user.email, 160),
        'name': _clip(user.name, 120),
        'tournamentId': _clip(tournamentId, 128),
        'matchId': _clip(matchId, 128),
        'createdAt': ServerValue.timestamp,
      });
    } catch (e) {
      debugPrint('sports1 live: match alert write failed → $e');
    }
  }

  /// Indexes an entity under the user record without clobbering other fields.
  Future<void> indexUserRecord({
    required String userId,
    required String folder,
    required String childId,
    required Map<String, Object?> data,
  }) async {
    final root = _root;
    if (root == null || userId.isEmpty || childId.isEmpty) return;
    try {
      await root.update({
        'users/$userId/$folder/$childId': {
          'at': DateTime.now().toIso8601String(),
          ...data,
        },
      });
    } catch (e) {
      debugPrint('sports1 live: indexUserRecord failed → $e');
    }
  }

  /// RTDB keys cannot contain `.`, so organizer emails are stored with `,`.
  static String organizerKey(String email) =>
      email.trim().toLowerCase().replaceAll('.', ',');

  /// Whether the signed-in account is on `v1/organizers`. Rules only let a
  /// user read their own entry (matched on the verified auth token email), so
  /// the list itself is never downloadable and a spoofed [email] just fails.
  Future<bool> isAuthorizedOrganizer(String email) async {
    final root = _root;
    if (root == null || email.trim().isEmpty) return false;
    try {
      final snap = await root.child('organizers/${organizerKey(email)}').get();
      return snap.value == true;
    } catch (e) {
      debugPrint('sports1 live: organizer check denied → $e');
      return false;
    }
  }

  /// One player’s conversation with the organiser of a tournament.
  Stream<List<HostChatMessage>> watchHostMessages({
    required String tournamentId,
    required String playerId,
  }) {
    final root = _root;
    if (root == null || tournamentId.isEmpty || playerId.isEmpty) {
      return const Stream.empty();
    }
    return root
        .child('hostThreads/$tournamentId/$playerId/messages')
        .onValue
        .map((event) {
      final map = _asEntityMap(event.snapshot.value);
      final messages = [
        for (final entry in map.entries)
          HostChatMessage.fromMap(entry.key, entry.value),
      ]..sort((a, b) => a.at.compareTo(b.at));
      return messages;
    });
  }

  /// True when the organiser has replied and the player has not opened it.
  Stream<bool> watchHostUnreadForPlayer({
    required String tournamentId,
    required String playerId,
  }) {
    final root = _root;
    if (root == null || tournamentId.isEmpty || playerId.isEmpty) {
      return const Stream.empty();
    }
    return root
        .child('hostThreads/$tournamentId/$playerId/unreadForPlayer')
        .onValue
        .map((event) => event.snapshot.value == true);
  }

  /// Threads waiting in one organiser’s inbox for a single tournament.
  Stream<List<HostThreadSummary>> watchOrganizerInbox({
    required String organizerId,
    required String tournamentId,
  }) {
    final root = _root;
    if (root == null || organizerId.isEmpty || tournamentId.isEmpty) {
      return const Stream.empty();
    }
    return root
        .child('organizerInbox/$organizerId/$tournamentId')
        .onValue
        .map((event) {
      final map = _asEntityMap(event.snapshot.value);
      final threads = [
        for (final entry in map.entries)
          HostThreadSummary.fromMap(entry.key, entry.value),
      ]..sort((a, b) => b.lastAt.compareTo(a.lastAt));
      return threads;
    });
  }

  /// Appends one message and refreshes the inbox preview. A Cloud Function
  /// emails the organiser when the sender is the player. Returns an error
  /// message, or null on success.
  Future<String?> sendHostMessage({
    required String tournamentId,
    required String playerId,
    required String organizerId,
    required String playerName,
    required String tournamentName,
    required String authorId,
    required String authorName,
    required String from,
    required String body,
  }) async {
    final root = _root;
    if (root == null) return 'Not connected — try again in a moment.';
    final text = _clip(body, 1000);
    if (text.isEmpty) return 'Write a message first.';
    if (from != 'player' && from != 'organizer') {
      return 'Could not send that message.';
    }
    final key =
        root.child('hostThreads/$tournamentId/$playerId/messages').push().key;
    if (key == null) return 'Could not send that message.';
    final clippedName = _clip(playerName, 120);
    final name = clippedName.isEmpty ? 'Player' : clippedName;
    final clippedAuthor = _clip(authorName, 120);
    final author = clippedAuthor.isEmpty ? name : clippedAuthor;
    final eventName = _clip(tournamentName, 120);
    try {
      await root.update({
        'hostThreads/$tournamentId/$playerId/organizerId': organizerId,
        'hostThreads/$tournamentId/$playerId/playerName': name,
        'hostThreads/$tournamentId/$playerId/tournamentName': eventName,
        'hostThreads/$tournamentId/$playerId/lastBody': text,
        'hostThreads/$tournamentId/$playerId/lastFrom': from,
        'hostThreads/$tournamentId/$playerId/lastAt': ServerValue.timestamp,
        'hostThreads/$tournamentId/$playerId/unreadForOrganizer':
            from == 'player',
        'hostThreads/$tournamentId/$playerId/unreadForPlayer':
            from == 'organizer',
        'hostThreads/$tournamentId/$playerId/messages/$key': {
          'from': from,
          'body': text,
          'authorId': authorId,
          'authorName': author,
          'at': ServerValue.timestamp,
        },
        'organizerInbox/$organizerId/$tournamentId/$playerId/playerName': name,
        'organizerInbox/$organizerId/$tournamentId/$playerId/tournamentName':
            eventName,
        'organizerInbox/$organizerId/$tournamentId/$playerId/lastBody': text,
        'organizerInbox/$organizerId/$tournamentId/$playerId/lastAt':
            ServerValue.timestamp,
        'organizerInbox/$organizerId/$tournamentId/$playerId/unread':
            from == 'player',
      });
      return null;
    } catch (e) {
      debugPrint('sports1 live: host message rejected → $e');
      return 'Could not send that message. Try again in a moment.';
    }
  }

  /// Clears the unread flag for whoever just opened the thread.
  Future<void> markHostRead({
    required String tournamentId,
    required String playerId,
    required String organizerId,
    required bool asOrganizer,
  }) async {
    final root = _root;
    if (root == null || tournamentId.isEmpty || playerId.isEmpty) return;
    try {
      if (asOrganizer) {
        await root.update({
          'hostThreads/$tournamentId/$playerId/unreadForOrganizer': false,
          'organizerInbox/$organizerId/$tournamentId/$playerId/unread': false,
        });
      } else {
        await root.update({
          'hostThreads/$tournamentId/$playerId/unreadForPlayer': false,
        });
      }
    } catch (e) {
      debugPrint('sports1 live: mark host read failed → $e');
    }
  }

  /// Posts an organizer announcement; a Cloud Function emails every
  /// registered player. Returns an error message, or null on success.
  Future<String?> postAnnouncement({
    required String tournamentId,
    required String authorId,
    required String title,
    required String body,
  }) async {
    final root = _root;
    if (root == null) return 'Not connected — try again in a moment.';
    try {
      await root.child('announcements/$tournamentId').push().set({
        'title': _clip(title, 120),
        'body': _clip(body, 2000),
        'authorId': authorId,
        'createdAt': ServerValue.timestamp,
      });
      return null;
    } catch (e) {
      debugPrint('sports1 live: announcement rejected → $e');
      return 'Could not send — only the tournament organizer can message players.';
    }
  }

  /// Queues an absence email for one player. A Cloud Function sends it.
  Future<String?> reportAbsence({
    required String tournamentId,
    required String authorId,
    required String playerId,
    required String playerName,
  }) async {
    final root = _root;
    if (root == null) return 'Not connected — try again in a moment.';
    try {
      await root.child('attendanceAbsences/$tournamentId').push().set({
        'authorId': authorId,
        'playerId': playerId,
        'playerName': _clip(playerName, 120),
        'createdAt': ServerValue.timestamp,
      });
      return null;
    } catch (e) {
      debugPrint('sports1 live: absence notice rejected → $e');
      return 'Could not email the player — check you are signed in as the organizer.';
    }
  }

  /// Records a player withdrawal and emails the organiser.
  Future<String?> reportWithdrawal({
    required String tournamentId,
    required String playerId,
    required String playerName,
    required String category,
    String phone = '',
    String email = '',
    int amountPaidPaise = 0,
    String paymentStatus = '',
  }) async {
    final root = _root;
    if (root == null) return 'Not connected — try again in a moment.';
    try {
      await root.child('withdrawalNotices').push().set({
        'tournamentId': tournamentId,
        'playerId': playerId,
        'playerName': _clip(playerName, 120),
        'category': category,
        'status': 'pending',
        if (phone.trim().isNotEmpty) 'phone': _clip(phone, 40),
        if (email.trim().isNotEmpty) 'email': _clip(email, 120),
        if (amountPaidPaise > 0) 'amountPaidPaise': amountPaidPaise,
        if (paymentStatus.trim().isNotEmpty)
          'paymentStatus': _clip(paymentStatus, 40),
        'createdAt': ServerValue.timestamp,
      });
      return null;
    } catch (e) {
      debugPrint('sports1 live: withdrawal notice rejected → $e');
      return 'Could not notify the organiser.';
    }
  }

  /// Organiser Accept / Reject on a withdrawal (refund decision).
  Future<String?> resolveWithdrawal({
    required String noticeId,
    required String status,
    required String resolvedBy,
  }) async {
    final root = _root;
    if (root == null) return 'Not connected — try again in a moment.';
    if (status != 'accepted' && status != 'rejected') {
      return 'Invalid withdrawal decision.';
    }
    try {
      await root.child('withdrawalNotices/$noticeId').update({
        'status': status,
        'resolvedAt': ServerValue.timestamp,
        'resolvedBy': _clip(resolvedBy, 128),
      });
      return null;
    } catch (e) {
      debugPrint('sports1 live: withdrawal resolve rejected → $e');
      return 'Could not save the decision. Check you are signed in as the organiser.';
    }
  }

  /// Streams one collection as `{entityId: fields}`.
  Stream<Map<String, Map<String, dynamic>>> collection(String name) {
    final root = _root;
    if (root == null) return const Stream.empty();
    return root
        .child(name)
        .onValue
        .map((event) => _asEntityMap(event.snapshot.value));
  }

  /// One record by path (`tournaments/T123`). Used by share links so a
  /// recipient does not wait on the full collection snapshot.
  Future<Map<String, dynamic>?> fetchEntity(String path) async {
    final root = _root;
    if (root == null) return null;
    try {
      final snap = await root.child(path).get();
      if (!snap.exists) return null;
      final normalized = _normalize(snap.value);
      if (normalized is Map<String, dynamic>) return normalized;
      if (normalized is Map) {
        return {
          for (final entry in normalized.entries)
            entry.key.toString(): entry.value,
        };
      }
    } catch (e) {
      debugPrint('sports1 live: fetch $path failed → $e');
    }
    return null;
  }

  /// RTDB returns `Map<Object?, Object?>`. Nested maps must be string-keyed
  /// or tournament decode throws and the new event disappears from Manage.
  static Object? _normalize(Object? value) {
    if (value is Map) {
      return <String, dynamic>{
        for (final field in value.entries)
          field.key.toString(): _normalize(field.value),
      };
    }
    if (value is List) {
      return [for (final item in value) _normalize(item)];
    }
    return value;
  }

  static Map<String, Map<String, dynamic>> _asEntityMap(Object? value) {
    if (value is! Map) return const {};
    final out = <String, Map<String, dynamic>>{};
    value.forEach((key, entity) {
      final id = key?.toString() ?? '';
      if (id.isEmpty) return;
      final normalized = _normalize(entity);
      if (normalized is! Map<String, dynamic>) return;
      out[id] = normalized;
    });
    return out;
  }

  Future<void> dispose() async {
    await _connectionSub?.cancel();
    _connectionSub = null;
    _root = null;
  }
}

/// Preview row in the organiser’s inbox for one registered player.
class HostThreadSummary {
  final String playerId;
  final String playerName;
  final String lastBody;
  final int lastAt;
  final bool unread;

  const HostThreadSummary({
    required this.playerId,
    required this.playerName,
    required this.lastBody,
    required this.lastAt,
    required this.unread,
  });

  factory HostThreadSummary.fromMap(
      String playerId, Map<String, dynamic> data) {
    final at = data['lastAt'];
    return HostThreadSummary(
      playerId: playerId,
      playerName: (data['playerName'] as String?)?.trim().isNotEmpty == true
          ? (data['playerName'] as String).trim()
          : 'Player',
      lastBody: (data['lastBody'] as String?)?.trim() ?? '',
      lastAt: at is num ? at.toInt() : 0,
      unread: data['unread'] == true,
    );
  }
}

/// One line in a player–organiser thread.
class HostChatMessage {
  final String id;
  final String from;
  final String body;
  final String authorName;
  final int at;

  const HostChatMessage({
    required this.id,
    required this.from,
    required this.body,
    required this.authorName,
    required this.at,
  });

  bool get isPlayer => from == 'player';

  factory HostChatMessage.fromMap(String id, Map<String, dynamic> data) {
    final at = data['at'];
    return HostChatMessage(
      id: id,
      from: (data['from'] as String?) ?? 'player',
      body: (data['body'] as String?) ?? '',
      authorName: (data['authorName'] as String?)?.trim().isNotEmpty == true
          ? (data['authorName'] as String).trim()
          : 'sports1',
      at: at is num ? at.toInt() : 0,
    );
  }
}
