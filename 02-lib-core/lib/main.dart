import 'dart:async';

import 'package:flutter/foundation.dart' show FlutterError, debugPrint, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';

import 'models/tournament_models.dart' show Sport, TournamentFormat, TournamentStatus;
import 'pages/home_page.dart';
import 'pages/host_profile_page.dart';
import 'pages/landing_home_page.dart';
import 'pages/leaderboard_page.dart';
import 'pages/legal_pages.dart';
import 'pages/live_scores_page.dart';
import 'pages/login_page.dart';
import 'pages/manage_tournament_page.dart';
import 'pages/organizer_contact_page.dart';
import 'pages/organizer_page.dart';
import 'pages/player_profile_page.dart';
import 'pages/player_stats_page.dart';
import 'pages/profile_page.dart';
import 'pages/scoreboard_page.dart';
import 'pages/search_page.dart';
import 'pages/spectator_screen_page.dart';
import 'pages/sport_select_page.dart';
import 'pages/create_cricket_tournament_page.dart';
import 'pages/support_page.dart';
import 'pages/tournament_detail_page.dart';
import 'pages/umpire_dashboard_page.dart';
import 'pages/tournaments_page.dart';
import 'services/analytics_service.dart';
import 'services/app_auth_bootstrap.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'utils/entity_id.dart';
import 'utils/return_to.dart';
import 'utils/seo_routes.dart';
import 'widgets/player_header.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('sports1: FlutterError → ${details.exceptionAsString()}');
  };
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    debugPrint('sports1: $error\n$stack');
    return true;
  };
  ErrorWidget.builder = (details) {
    return const SizedBox.shrink();
  };

  // Path URLs (no /#/) — hash routes break Firebase redirect return.
  if (kIsWeb) {
    usePathUrlStrategy();
  }

  // Local mode boots instantly (fake Google). Firebase mode is deferred so a
  // slow SDK download never blocks first paint — the router waits on
  // AppState.authReady either way.
  AppState.instance.setAuthRetry(bootstrapAppAuth);
  unawaited(bootstrapAppAuth());

  if (kIsWeb) {
    void sync() {
      final uri = _router.routerDelegate.currentConfiguration.uri;
      syncPageMeta(uri);
      unawaited(AnalyticsService.instance.logScreen(uri));
    }

    _router.routerDelegate.addListener(sync);
  }

  runApp(const SportsOneApp());
}

bool _isLoginPath(String path) => path == '/login';

/// Guests can browse tournaments, live scores, and the leaderboard.
/// Sign-in is required for a player's own profile and umpiring.
/// The testing site signs visitors in quietly, so Host opens with the link.
bool _requiresSignIn(String path) {
  return path == '/profile' || path.contains('/umpire');
}

String _webInitialLocation() {
  final path = Uri.base.path;
  if (path.isEmpty || path == '/' || path == '/index.html') return '/';
  final query = Uri.base.hasQuery ? '?${Uri.base.query}' : '';
  return '$path$query';
}

String _loginRedirect(GoRouterState state) {
  final dest = state.uri.toString();
  if (dest.isEmpty || dest == '/' || dest.startsWith('/login')) {
    return '/login';
  }
  ReturnTo.save(dest);
  return '/login?from=${Uri.encodeComponent(dest)}';
}

final _authRouterRefresh = _AuthRouterRefresh();

/// The router only needs to re-check redirects when sign-in changes.
/// Refreshing it on every live-score tick rebuilt the whole page and made
/// scrolling and taps hitch.
class _AuthRouterRefresh extends ChangeNotifier {
  _AuthRouterRefresh() {
    AppState.instance.addListener(_onState);
  }

  String? _userId;
  bool _ready = false;
  bool _seeded = false;

  void _onState() {
    final state = AppState.instance;
    final id = state.currentUser?.id;
    final ready = state.authReady;
    if (_seeded && id == _userId && ready == _ready) return;
    _seeded = true;
    _userId = id;
    _ready = ready;
    notifyListeners();
  }
}

/// Mouse clicks must not enter the scroll gesture arena. On the web that
/// wait is what made every tap feel late. Wheel and trackpad scrolling
/// still work.
class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.unknown,
      };
}

final GoRouter _router = GoRouter(
  initialLocation: kIsWeb ? _webInitialLocation() : '/',
  refreshListenable: _authRouterRefresh,
  redirect: (context, state) {
    final path = state.uri.path;
    final signedIn = AppState.instance.currentUser != null;

    if (signedIn && _isLoginPath(path)) {
      final from = state.uri.queryParameters['from'];
      final dest = (from != null && from.isNotEmpty && from != '/login')
          ? from
          : ReturnTo.take();
      if (dest != null && dest.isNotEmpty && dest != '/login') {
        ReturnTo.take();
        return dest;
      }
      return '/';
    }

    if (!signedIn && AppState.instance.authReady && _requiresSignIn(path)) {
      return _loginRedirect(state);
    }

    return null;
  },
  routes: [
    GoRoute(path: '/login', builder: (_, __) => const LoginPage()),
    GoRoute(path: '/', builder: (_, __) => const LandingHomePage()),
    GoRoute(path: '/about', redirect: (_, __) => '/'),
    GoRoute(path: '/privacy', builder: (_, __) => const PrivacyPage()),
    GoRoute(path: '/terms', builder: (_, __) => const TermsPage()),
    GoRoute(path: '/payments', builder: (_, __) => const PaymentsPage()),
    GoRoute(
      path: '/support',
      builder: (_, state) =>
          SupportPage(initialQuery: state.uri.queryParameters['q']),
    ),
    GoRoute(path: '/help', redirect: (_, __) => '/support'),
    GoRoute(
      path: '/tournaments',
      builder: (_, state) {
        final status = state.uri.queryParameters['status'];
        return TournamentsPage(
          key: ValueKey('tournaments-$status'),
          initialSection: TournamentStatus.values
              .where((s) => s.name == status)
              .firstOrNull,
        );
      },
    ),
    GoRoute(
      path: '/community',
      redirect: (_, __) => '/',
    ),
    GoRoute(
      path: '/leaderboard',
      builder: (_, __) => const LeaderboardPage(),
    ),
    GoRoute(path: '/live', builder: (_, __) => const LiveScoresPage()),
    GoRoute(
      path: '/live/:tid',
      builder: (_, state) => LiveScoresPage(
        tournamentId: state.pathParameters['tid'],
        initialTab: state.uri.queryParameters['tab'],
      ),
    ),
    GoRoute(
      path: '/match/:mid',
      builder: (_, state) {
        final mid = state.pathParameters['mid']!;
        return ScoreboardPage(
          key: ValueKey(mid),
          matchId: mid,
        );
      },
    ),
    GoRoute(path: '/profile', builder: (_, __) => const ProfilePage()),
    GoRoute(
      path: '/host/:id',
      builder: (_, state) => HostProfilePage(
        organizerId: state.pathParameters['id'] ?? '',
      ),
    ),
    GoRoute(
      path: '/organizer',
      builder: (_, __) => const OrganizerGate(child: OrganizerPage()),
    ),
    GoRoute(
      path: '/organizer/host',
      redirect: (_, __) => '/organizer/select-sport',
    ),
    GoRoute(
      path: '/organizer/select-sport',
      builder: (_, state) {
        final raw = state.uri.queryParameters['format'];
        final format =
            TournamentFormat.values.where((f) => f.name == raw).firstOrNull;
        return OrganizerGate(
          child: SportSelectPage(initialFormat: format),
        );
      },
    ),
    GoRoute(
      path: '/organizer/friendly',
      redirect: (_, __) => '/organizer',
    ),
    GoRoute(
      path: '/organizer/friendly/matches',
      redirect: (_, __) => '/organizer',
    ),
    GoRoute(
      path: '/organizer/create',
      redirect: (_, state) {
        final rawSport = state.uri.queryParameters['sport'];
        final sport = Sport.values
            .where((s) => s.name == rawSport && s.available)
            .firstOrNull;
        if (sport == null) {
          final format = state.uri.queryParameters['format'];
          final q = (format == null || format.isEmpty) ? '' : '?format=$format';
          return '/organizer/select-sport$q';
        }
        return null;
      },
      builder: (_, state) {
        final raw = state.uri.queryParameters['format'];
        final format =
            TournamentFormat.values.where((f) => f.name == raw).firstOrNull;
        final rawSport = state.uri.queryParameters['sport'];
        final sport = Sport.values
            .where((s) => s.name == rawSport && s.available)
            .firstOrNull;
        if (sport == Sport.cricket) {
          return OrganizerGate(
            child: CreateCricketTournamentPage(initialFormat: format),
          );
        }
        return OrganizerGate(
          child: CreateTournamentPage(initialFormat: format),
        );
      },
    ),
    GoRoute(
      path: '/organizer/edit/:tid',
      builder: (_, state) => OrganizerGate(
        child: CreateTournamentPage(
          editingTournamentId: state.pathParameters['tid'],
        ),
      ),
    ),
    GoRoute(
      path: '/organizer/manage/:tid',
      builder: (_, state) => OrganizerGate(
        child: ManageTournamentPage(
          tournamentId: state.pathParameters['tid']!,
        ),
      ),
    ),
    GoRoute(
      path: '/organizer/spectator',
      builder: (_, __) => const OrganizerGate(child: SpectatorScreenPage()),
    ),
    GoRoute(
      path: '/organizer/spectator/:tid',
      builder: (_, state) => OrganizerGate(
        child: SpectatorScreenPage(tournamentId: state.pathParameters['tid']!),
      ),
    ),
    GoRoute(
      path: '/tournament/:tid/umpire/:uid',
      builder: (_, state) => UmpireDashboardPage(
        tournamentId: normalizeEntityId(state.pathParameters['tid']),
        umpireId: normalizeEntityId(state.pathParameters['uid']),
      ),
    ),
    GoRoute(
      path: '/tournament/:tid',
      builder: (_, state) => TournamentDetailPage(
        tournamentId: normalizeEntityId(state.pathParameters['tid']),
        initialTab: state.uri.queryParameters['tab'],
        initialCategory: state.uri.queryParameters['category'],
      ),
    ),
    GoRoute(path: '/players', builder: (_, __) => const HomePage()),
    GoRoute(
      path: '/stats/:key',
      builder: (_, state) {
        final key = state.pathParameters['key'] ?? '';
        return PlayerStatsPage(key: ValueKey(key), playerKey: key);
      },
    ),
    GoRoute(
      path: '/search',
      builder: (_, state) =>
          SearchPage(query: state.uri.queryParameters['q'] ?? ''),
    ),
    GoRoute(
      path: '/player/:id/:slug/:tab',
      builder: (_, state) {
        final id = state.pathParameters['id']!;
        final tabName = state.pathParameters['tab'] ?? 'info';
        final tab = PlayerTab.values.firstWhere(
          (t) => t.name == tabName.toLowerCase(),
          orElse: () => PlayerTab.info,
        );
        return PlayerProfilePage(playerId: id, tab: tab);
      },
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('404',
              style: TextStyle(fontSize: 64, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          const Text('Page not found'),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => context.go('/'),
            child: const Text('Home'),
          ),
        ],
      ),
    ),
  ),
);

class SportsOneApp extends StatelessWidget {
  const SportsOneApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Sports1 - Play.Compete.Connect',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      scrollBehavior: const _AppScrollBehavior(),
      routerConfig: _router,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(textScaler: TextScaler.noScaling),
          child: ValueListenableBuilder<String>(
            valueListenable: pageTitle,
            builder: (context, title, _) => Title(
              title: title,
              color: const Color(0xFF0F1A16),
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }
}
