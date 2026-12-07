import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../config/app_config.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/browser_back.dart';
import '../utils/open_url.dart';
import 'brand_logo.dart';
import 'social_links.dart';

class _NavLink {
  final String label;
  final String path;
  final IconData icon;

  const _NavLink(this.label, this.path, this.icon);
}

const _navLinks = [
  _NavLink('Home', '/', Icons.home_outlined),
  _NavLink('Tournaments', '/tournaments', Icons.emoji_events_outlined),
  _NavLink('Leaderboard', '/leaderboard', Icons.leaderboard_outlined),
  _NavLink('Host', '/organizer', Icons.dashboard_outlined),
  _NavLink('Support', '/support', Icons.help_outline),
];

bool _isSelected(String location, _NavLink link) {
  if (link.path == '/') return location == '/';
  return location == link.path || location.startsWith('${link.path}/');
}

PopupMenuItem<String> _navMenuItem(_NavLink link, String location) {
  final selected = _isSelected(location, link);
  return PopupMenuItem(
    value: link.path,
    child: Row(
      children: [
        Icon(link.icon, size: 19),
        const SizedBox(width: 10),
        Text(
          link.label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}

class _GuestMenu extends StatelessWidget {
  final String location;

  const _GuestMenu({required this.location});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Menu',
      offset: const Offset(0, 48),
      icon: const Icon(Icons.menu, color: Colors.white),
      onSelected: (path) => context.go(path),
      itemBuilder: (_) => [
        for (final link in _navLinks) _navMenuItem(link, location),
      ],
    );
  }
}

class AppBackButton extends StatelessWidget {
  final Color color;
  final String? fallback;

  const AppBackButton({super.key, this.color = Colors.white, this.fallback});

  static DateTime? _lastTap;

  @visibleForTesting
  static void debugResetBackGuard() => _lastTap = null;

  /// Returns to the page the visitor came from. Pages opened from a shared
  /// link have no earlier sports1 page, so they go to [fallback] or the
  /// section the page belongs to.
  static void goBack(BuildContext context, {String? fallback}) {
    final now = DateTime.now();
    final last = _lastTap;
    // Double-fires from a slow tap + browser back used to skip a page.
    if (last != null && now.difference(last) < const Duration(milliseconds: 450)) {
      return;
    }
    _lastTap = now;

    final router = GoRouter.of(context);
    final before = GoRouterState.of(context).uri.toString();

    if (router.canPop()) {
      router.pop();
      // Some stacks report canPop but leave the URL unchanged (ghost routes /
      // already-dismissed overlays). Fall through on the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final after = GoRouterState.of(context).uri.toString();
        if (after == before) {
          _leavePage(context, fallback: fallback);
        }
      });
      return;
    }

    _leavePage(context, fallback: fallback);
  }

  static void _leavePage(BuildContext context, {String? fallback}) {
    if (browserBack()) return;
    if (!context.mounted) return;
    final path = GoRouterState.of(context).uri.path;
    final target = fallback ?? parentPath(path);
    if (target != path) {
      context.go(target);
      return;
    }
    if (path != '/') context.go('/');
  }

  static String parentPath(String path) {
    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '/';
    switch (parts.first) {
      case 'tournament':
        return parts.length > 2 ? '/tournament/${parts[1]}' : '/tournaments';
      case 'live':
        return parts.length > 1 ? '/live' : '/';
      case 'match':
        return '/live';
      case 'organizer':
        if (parts.length >= 2 && parts[1] == 'create') {
          return '/organizer/select-sport';
        }
        if (parts.length >= 2 && parts[1] == 'select-sport') {
          return '/organizer';
        }
        return parts.length > 1 ? '/organizer' : '/';
      case 'player':
        return '/players';
      case 'stats':
        return '/leaderboard';
      case 'login':
      case 'profile':
      case 'tournaments':
      case 'leaderboard':
      case 'support':
      case 'privacy':
      case 'terms':
      case 'payments':
      case 'community':
      case 'players':
      case 'help':
        return '/';
      default:
        return '/';
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Back',
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      onPressed: () => goBack(context, fallback: fallback),
      icon: Icon(Icons.arrow_back, color: color),
    );
  }
}

class AppNavbar extends StatelessWidget {
  const AppNavbar({super.key});

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;

    return Material(
      color: AppColors.ink,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 86,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ListenableBuilder(
              listenable: AppState.instance,
              builder: (context, _) {
                final user = AppState.instance.currentUser;
                return Row(
                  children: [
                    if (location != '/' && !location.startsWith('/live/')) ...[
                      const AppBackButton(),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InkWell(
                                onTap: () => context.go('/'),
                                borderRadius: BorderRadius.circular(10),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 4),
                                  child: BrandLogo(height: 34, onDark: true),
                                ),
                              ),
                              if (!AppConfig.useFirebase) ...[
                                const SizedBox(width: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFBBF24)
                                        .withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'LOCAL',
                                    style: TextStyle(
                                      color: Color(0xFFFBBF24),
                                      fontWeight: FontWeight.w900,
                                      fontSize: 10,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (MediaQuery.sizeOf(context).width >= 1180)
                      for (final link in _navLinks) ...[
                        _NavTextButton(link: link, location: location),
                      ]
                    else if (user == null)
                      _GuestMenu(location: location)
                    else
                      _AccountMenu(
                        name: user.name,
                        location: location,
                        linksInMenu: true,
                      ),
                    if (user == null && location != '/') ...[
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () => context.go('/login'),
                        child: const Text('Sign in'),
                      ),
                    ] else if (MediaQuery.sizeOf(context).width >= 1180 &&
                        user != null) ...[
                      const SizedBox(width: 8),
                      _AccountMenu(
                        name: user.name,
                        location: location,
                        linksInMenu: false,
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTextButton extends StatelessWidget {
  final _NavLink link;
  final String location;

  const _NavTextButton({required this.link, required this.location});

  @override
  Widget build(BuildContext context) {
    final selected = _isSelected(location, link);
    return TextButton(
      onPressed: () => context.go(link.path),
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
      child: Text(
        link.label,
        style: TextStyle(
          color: selected ? Colors.white : Colors.white70,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          fontSize: 13.5,
        ),
      ),
    );
  }
}

class _AccountMenu extends StatelessWidget {
  final String name;
  final String location;
  final bool linksInMenu;

  const _AccountMenu({
    required this.name,
    required this.location,
    required this.linksInMenu,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: name,
      offset: const Offset(0, 48),
      onSelected: (v) async {
        if (v == 'signout') {
          await AppState.instance.signOut();
          if (context.mounted) context.go('/');
        } else if (v == 'profile') {
          context.go('/profile');
        } else {
          context.go(v);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child:
              Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        if (linksInMenu) ...[
          const PopupMenuDivider(),
          for (final link in _navLinks) _navMenuItem(link, location),
          const PopupMenuDivider(),
        ] else
          const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'profile',
          child: Row(
            children: [
              Icon(Icons.person_outline, size: 19),
              SizedBox(width: 10),
              Text('My profile'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'signout',
          child: Row(
            children: [
              Icon(Icons.logout, size: 19),
              SizedBox(width: 10),
              Text('Sign out'),
            ],
          ),
        ),
      ],
      icon: const Icon(Icons.menu, color: Colors.white),
    );
  }
}

class AppFooter extends StatelessWidget {
  final bool showEmail;

  const AppFooter({super.key, this.showEmail = true});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.ink,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BrandLogo(height: 44, onDark: true),
              const SizedBox(height: 20),
              if (showEmail) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'Contact',
                      style: TextStyle(color: Colors.white54, fontSize: 13.5),
                    ),
                    InkWell(
                      onTap: () => openUrl(
                        'mailto:${AppConfig.organizerContactEmail}',
                      ),
                      child: Text(
                        AppConfig.organizerContactEmail,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              Wrap(
                spacing: 18,
                runSpacing: 8,
                children: [
                  for (final link in const [
                    ('Help & support', '/support'),
                    ('Privacy', '/privacy'),
                    ('Terms', '/terms'),
                    ('Payments & refunds', '/payments'),
                  ])
                    InkWell(
                      onTap: () => context.go(link.$2),
                      child: Text(
                        link.$1,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const SocialLinksRow(),
              const SizedBox(height: 20),
              const Divider(color: Colors.white12),
              const SizedBox(height: 12),
              const Text(
                '© 2026 sports1',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppScaffold extends StatelessWidget {
  final Widget body;
  final bool showFooter;

  /// Host page shows a phone number instead of the shared footer email.
  final bool showFooterEmail;

  /// Body fills the space under the navbar and scrolls itself. Used by the
  /// tournament page so the register bar stays on screen.
  final bool fillViewport;

  /// Optional controller for the shell [CustomScrollView].
  final ScrollController? scrollController;

  const AppScaffold({
    super.key,
    required this.body,
    this.showFooter = true,
    this.showFooterEmail = true,
    this.fillViewport = false,
    this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 80;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Column(
        children: [
          const AppNavbar(),
          Expanded(
            child: fillViewport
                ? body
                : CustomScrollView(
                    controller: scrollController,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      SliverToBoxAdapter(child: body),
                      if (showFooter && !keyboardOpen)
                        SliverToBoxAdapter(
                          child: AppFooter(showEmail: showFooterEmail),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class PageWidth extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  const PageWidth({
    super.key,
    required this.child,
    this.maxWidth = 1100,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox(
          width: double.infinity,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
