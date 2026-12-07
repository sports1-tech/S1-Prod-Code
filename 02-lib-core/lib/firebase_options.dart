// File generated manually for sports1.
// Production: sportsone-f3648 / sports1.co.in
// Staging:    sportsone-testing / sportsone-testing.web.app
// Select staging at build time with: --dart-define=S1_ENV=staging

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  /// `prod` (default) or `staging` via `--dart-define=S1_ENV=…`.
  static const String env =
      String.fromEnvironment('S1_ENV', defaultValue: 'prod');

  static bool get isStaging => env == 'staging';

  /// Returns true once you replace the YOUR_* placeholders below.
  static bool get isConfigured {
    return !_isPlaceholder(web.apiKey) &&
        !_isPlaceholder(web.appId) &&
        !_isPlaceholder(web.projectId);
  }

  static bool _isPlaceholder(String value) =>
      value.isEmpty || value.startsWith('YOUR_');

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        return web;
    }
  }

  /// Origins that may use themselves as [authDomain] (must serve `/__/auth/*`).
  ///
  /// Do **not** include localhost here. Local popup sign-in must use the real
  /// Firebase Hosting authDomain ([fallbackAuthDomain]); otherwise Google
  /// returns to `https://localhost:8443/__/auth/handler` and the user sees a
  /// blank page (handler HTML has an empty `<body>` and the helper never
  /// finishes against the proxy).
  static Set<String> get selfHostedAuthOrigins => isStaging
      ? const {
          'sportsone-testing.web.app',
          'sportsone-testing.firebaseapp.com',
        }
      : const {
          'sportsone-f3648.web.app',
          'sportsone-f3648.firebaseapp.com',
          'sports1.co.in',
          'www.sports1.co.in',
        };

  static String get fallbackAuthDomain => isStaging
      ? 'sportsone-testing.firebaseapp.com'
      : 'sportsone-f3648.firebaseapp.com';

  /// Web OAuth client ID (Firebase Console → Authentication → Google →
  /// Web SDK configuration). Used by `google_sign_in` on web so we never
  /// depend on the fragile `/__/auth/handler` popup relay.
  ///
  /// Override staging client at build time if needed:
  /// `--dart-define=S1_GOOGLE_WEB_CLIENT_ID=…`
  static const String _googleWebClientIdOverride =
      String.fromEnvironment('S1_GOOGLE_WEB_CLIENT_ID');

  static String get googleWebClientId {
    if (_googleWebClientIdOverride.isNotEmpty) {
      return _googleWebClientIdOverride;
    }
    return isStaging
        ? _stagingGoogleWebClientId
        : '284403742253-jvoqkbo9k319bldd7dk08044r49ibf1f.apps.googleusercontent.com';
  }

  /// Filled after first Auth deploy / Console → Google provider → Web client ID.
  static const String _stagingGoogleWebClientId =
      String.fromEnvironment('S1_STAGING_GOOGLE_WEB_CLIENT_ID');

  /// Realtime Database URL — live scores stream through this.
  static String get databaseUrl => isStaging
      ? 'https://sportsone-testing-default-rtdb.firebaseio.com'
      : 'https://sportsone-f3648-default-rtdb.asia-southeast1.firebasedatabase.app';

  /// True once [databaseUrl] points at a real database instance.
  static bool get isRealtimeDbConfigured =>
      !_isPlaceholder(databaseUrl) && databaseUrl.startsWith('https://');

  /// Resolved from the live origin rather than the build mode, because local
  /// runs use `--release` too (see tools/dev.sh).
  static String get resolvedAuthDomain {
    if (!kIsWeb) return fallbackAuthDomain;
    final host = Uri.base.host;
    final hostWithPort = '$host:${Uri.base.port}';
    if (selfHostedAuthOrigins.contains(hostWithPort)) return hostWithPort;
    if (selfHostedAuthOrigins.contains(host)) return host;
    return fallbackAuthDomain;
  }

  static FirebaseOptions get web => isStaging ? _webStaging : _webProd;

  static FirebaseOptions get _webProd => FirebaseOptions(
        apiKey: 'AIzaSyAkknxX6YN6vsZcA0CeXzKmZh9723Fjesw',
        appId: '1:284403742253:web:e1bd63c4acfbf50751eaa4',
        messagingSenderId: '284403742253',
        projectId: 'sportsone-f3648',
        authDomain: resolvedAuthDomain,
        databaseURL: isRealtimeDbConfigured ? databaseUrl : null,
        storageBucket: 'sportsone-f3648.firebasestorage.app',
        measurementId: 'G-5KMGT2208H',
      );

  static FirebaseOptions get _webStaging => FirebaseOptions(
        apiKey: 'AIzaSyCrf2hZCcXtLmpB-vvKe5h-iZGAdVP-V8w',
        appId: '1:133424482016:web:b7bb51fc800e83f7883285',
        messagingSenderId: '133424482016',
        projectId: 'sportsone-testing',
        authDomain: resolvedAuthDomain,
        databaseURL: isRealtimeDbConfigured ? databaseUrl : null,
        storageBucket: 'sportsone-testing.firebasestorage.app',
      );

  // Optional — fill these when you add Android / iOS apps in Firebase.
  static FirebaseOptions get android => FirebaseOptions(
        apiKey: 'AIzaSyAkknxX6YN6vsZcA0CeXzKmZh9723Fjesw',
        appId: '1:284403742253:web:e1bd63c4acfbf50751eaa4',
        messagingSenderId: '284403742253',
        projectId: 'sportsone-f3648',
        databaseURL: isRealtimeDbConfigured ? databaseUrl : null,
        storageBucket: 'sportsone-f3648.firebasestorage.app',
      );

  static FirebaseOptions get ios => FirebaseOptions(
        apiKey: 'AIzaSyAkknxX6YN6vsZcA0CeXzKmZh9723Fjesw',
        appId: '1:284403742253:web:e1bd63c4acfbf50751eaa4',
        messagingSenderId: '284403742253',
        projectId: 'sportsone-f3648',
        databaseURL: isRealtimeDbConfigured ? databaseUrl : null,
        storageBucket: 'sportsone-f3648.firebasestorage.app',
        iosBundleId: 'com.sportsone.sportsone',
      );
}
