import '../firebase_options.dart';

/// App-wide switches.
///
/// Production builds use real Google Sign-In via Firebase. For offline UI work
/// without OAuth, build with `--dart-define=USE_FIREBASE=false`.
class AppConfig {
  AppConfig._();

  /// When false: no Firebase SDK, no Google OAuth, no Realtime Database.
  /// Sign-in is a one-click local test user; data stays in browser localStorage.
  ///
  /// When true: real Google Sign-In (+ RTDB once [DefaultFirebaseOptions.databaseUrl]
  /// is set). Requires Google provider enabled and authorized domains in Firebase.
  ///
  /// Override: `--dart-define=USE_FIREBASE=false` for local fake sign-in.
  static const bool useFirebase = bool.fromEnvironment(
    'USE_FIREBASE',
    defaultValue: true,
  );

  /// The testing site signs in with any email address instead of Google, and
  /// every signed-in account may host. Production keeps Google Sign-In and the
  /// `v1/organizers` allowlist.
  static bool get emailOnlySignIn =>
      useFirebase && DefaultFirebaseOptions.isStaging;

  /// Razorpay Key ID (public) — empty means offline UPI + UTR payments.
  ///
  /// Set at build time with `--dart-define=RAZORPAY_KEY_ID=...`; `tools/deploy.sh`
  /// reads it from `functions/.env`. The Key Secret never ships in the app.
  static const String razorpayKeyId = String.fromEnvironment(
    'RAZORPAY_KEY_ID',
    defaultValue: '',
  );

  static bool get useOfflinePayments => razorpayKeyId.isEmpty;

  /// Base URL for the payment API. Empty means same origin — Firebase Hosting
  /// rewrites `/api/*` to Cloud Functions.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  /// Convenience fee added on top of the entry fee, shown to the player.
  /// Must match `CONVENIENCE_FEE_PERCENT` in `functions/.env` and
  /// `convenienceFeePaise` in `functions/payments.js`. The server computes
  /// the amount actually charged.
  static const double convenienceFeePercent = 2.36;

  /// Fee in paise, rounded up to the next paisa (₹1 → 3 paise, ₹500 → ₹11.80).
  static int convenienceFeePaise(int entryFeeRupees) {
    if (entryFeeRupees <= 0) return 0;
    final rate = (convenienceFeePercent * 100).round();
    final numerator = entryFeeRupees * 100 * rate;
    return (numerator + 9999) ~/ 10000;
  }

  /// Sports1 platform fee shown on checkout for transparency. Waived during
  /// launch — never added to the Razorpay charge (entry + convenience only).
  static const double platformFeePercent = 7.0;

  /// When true, checkout shows the 7% as FREE and does not charge it.
  static const bool platformFeeWaived = true;

  /// Reference platform fee in paise (same rounding as convenience fee).
  static int platformFeePaise(int entryFeeRupees) {
    if (entryFeeRupees <= 0) return 0;
    final rate = (platformFeePercent * 100).round();
    final numerator = entryFeeRupees * 100 * rate;
    return (numerator + 9999) ~/ 10000;
  }

  /// Google Maps JavaScript API key (Places Autocomplete for venue search).
  ///
  /// Override at build time with `--dart-define=GOOGLE_MAPS_API_KEY=...`.
  /// If that is empty, the Firebase web API key is used (same Google Cloud
  /// project). Enable **Maps JavaScript API** and **Places API** (or Places
  /// API New) and allow `https://localhost:8443/*` plus your live domain on
  /// the key's HTTP referrers.
  static const String _mapsKeyFromDefine = String.fromEnvironment(
    'GOOGLE_MAPS_API_KEY',
    defaultValue: '',
  );

  static String get googleMapsApiKey {
    if (_mapsKeyFromDefine.trim().isNotEmpty) return _mapsKeyFromDefine.trim();
    return DefaultFirebaseOptions.web.apiKey.trim();
  }

  /// Shown to anyone who wants to host but is not an authorized organizer.
  /// Authorized organizers live in Realtime Database under `v1/organizers`.
  static const String organizerContactEmail = 'Sports190531@gmail.com';

  /// Footer social links — update with your real profiles.
  /// Share link for @sportsone.ind (include igsh so Instagram opens the profile reliably).
  static const String instagramUrl =
      'https://www.instagram.com/sportsone.ind?igsh=Ym1vajZwbWwyanl0';
  static const String whatsAppUrl = 'https://wa.me/917977869282';
}
