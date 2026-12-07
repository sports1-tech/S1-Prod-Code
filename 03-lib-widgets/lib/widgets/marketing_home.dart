import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/tournament_covers.dart';
import 'brand_logo.dart';
import 'sign_in_dialog.dart';
import 'social_links.dart';
import 'venue_photo_strip.dart';

/// Homepage that follows the sports1 desktop and phone designs.
class MarketingHome extends StatefulWidget {
  const MarketingHome({super.key});

  @override
  State<MarketingHome> createState() => _MarketingHomeState();
}

class _MarketingHomeState extends State<MarketingHome> {
  final _whyKey = GlobalKey<_WhyState>();
  final _sportKey = GlobalKey();
  final _upcomingKey = GlobalKey();
  final _scroll = ScrollController();
  final _solidHeader = ValueNotifier<bool>(false);
  String? _sport;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final solid = _scroll.offset > 28;
      if (solid != _solidHeader.value) {
        _solidHeader.value = solid;
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _solidHeader.dispose();
    super.dispose();
  }

  double get _headerClearance => 64 + MediaQuery.paddingOf(context).top;

  bool get _phoneScroll =>
      MediaQuery.sizeOf(context).width < 800;

  void _scrollToKey(GlobalKey key, {double alignment = 0}) {
    final target = key.currentContext;
    if (target == null || !_scroll.hasClients) return;
    final object = target.findRenderObject();
    if (object == null || !object.attached) return;
    final viewport = RenderAbstractViewport.maybeOf(object);
    if (viewport == null) return;
    final reveal = viewport.getOffsetToReveal(object, alignment).offset;
    final position = _scroll.position;
    final dest = (reveal - _headerClearance).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    position.animateTo(
      dest,
      duration: Duration(milliseconds: _phoneScroll ? 280 : 420),
      curve: Curves.easeOutCubic,
    );
  }

  /// Brings Choose Your Sport fully below the sticky header.
  void _scrollToChooseSport() => _scrollToKey(_sportKey);

  /// After a sport tile is tapped, bring Upcoming Tournaments into view so
  /// laptop users do not think the click did nothing.
  void _scrollToUpcoming() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollToKey(_upcomingKey);
    });
  }

  void _selectSport(String name) {
    setState(() => _sport = _sport == name ? null : name);
    _scrollToUpcoming();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final phone = constraints.maxWidth < 800;
        final menu = constraints.maxWidth < 1180;
        return Scaffold(
          backgroundColor: const Color(0xFF07518A),
          body: Stack(
            children: [
              NotificationListener<ScrollEndNotification>(
                onNotification: (n) {
                  if (n.depth == 0) {
                    _whyKey.currentState?.snapToNearest();
                  }
                  return false;
                },
                child: ListView(
                  controller: _scroll,
                  padding: EdgeInsets.zero,
                  cacheExtent: 320,
                  children: [
                    _Hero(
                      mobile: phone,
                      viewport: constraints.maxHeight,
                      onExplore: _scrollToChooseSport,
                    ),
                    _SportFeatureFlow(
                      children: [
                        _ChooseSport(
                          key: _sportKey,
                          mobile: phone,
                          selected: _sport,
                          onSelect: _selectSport,
                        ),
                        _Upcoming(
                          key: _upcomingKey,
                          mobile: phone,
                          sport: _sport,
                        ),
                      ],
                    ),
                    _Why(
                      key: _whyKey,
                      mobile: phone,
                      scroll: _scroll,
                    ),
                    const _Impact(),
                    if (!phone) const _HomeFooter(),
                  ],
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: ValueListenableBuilder<bool>(
                  valueListenable: _solidHeader,
                  builder: (context, solid, _) => _Header(
                    compact: menu,
                    phone: phone,
                    solid: solid,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HeaderLink {
  final String label;
  final String path;
  const _HeaderLink(this.label, this.path);
}

/// Top bar on wide screens. Leaderboard and Live Scores live in the menu.
const _barLinks = [
  _HeaderLink('Home', '/'),
  _HeaderLink('Tournaments', '/tournaments'),
  _HeaderLink('Host', '/organizer'),
  _HeaderLink('Support', '/support'),
];

const _menuExtraLinks = [
  _HeaderLink('Leaderboard', '/leaderboard'),
  _HeaderLink('Live Scores', '/live'),
];

const _phoneLinks = [
  _HeaderLink('Home', '/'),
  _HeaderLink('Tournaments', '/tournaments'),
  _HeaderLink('Host', '/organizer'),
];

const _phoneMenuLinks = [
  _HeaderLink('Leaderboard', '/leaderboard'),
  _HeaderLink('Live Scores', '/live'),
  _HeaderLink('Support', '/support'),
];

class _Header extends StatelessWidget {
  final bool compact;
  final bool phone;
  final bool solid;

  const _Header({
    required this.compact,
    this.phone = false,
    this.solid = true,
  });

  @override
  Widget build(BuildContext context) {
    final links = phone
        ? _phoneLinks
        : compact
            ? const <_HeaderLink>[]
            : _barLinks;
    final menuLinks = phone
        ? _phoneMenuLinks
        : compact
            ? [..._barLinks, ..._menuExtraLinks]
            : _menuExtraLinks;
    final bar = SafeArea(
      bottom: false,
      child: SizedBox(
        height: 64,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 28),
          child: Row(
            children: [
              BrandLogo(
                  height: phone ? 26 : 32,
                  onDark: true,
                  showTagline: false),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: links.isEmpty
                      ? const SizedBox.shrink()
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final link in links)
                                _TopLink(
                                  link.label,
                                  link.path,
                                  selected: link.path == '/',
                                  dense: phone,
                                ),
                            ],
                          ),
                        ),
                ),
              ),
              ListenableBuilder(
                listenable: AppState.instance,
                builder: (context, _) => _AccountMenu(
                  userName: AppState.instance.currentUser?.name,
                  links: menuLinks,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // No BackdropFilter — blur on every scroll frame is a major web jank source.
    final fill = solid ? const Color(0xFF07518A) : const Color(0xE607518A);
    return ColoredBox(color: fill, child: bar);
  }
}

class _AccountMenu extends StatelessWidget {
  final String? userName;
  final List<_HeaderLink> links;

  const _AccountMenu({required this.userName, required this.links});

  @override
  Widget build(BuildContext context) {
    final signedIn = userName != null;
    return PopupMenuButton<String>(
      tooltip: 'Menu',
      offset: const Offset(0, 46),
      color: Colors.white,
      icon: const Icon(Icons.menu, color: Colors.white),
      onSelected: (value) async {
        if (value == 'profile') {
          if (AppState.instance.currentUser == null) {
            final ok = await showContinueWithGoogleDialog(context);
            if (!ok || !context.mounted) return;
          }
          context.go('/profile');
        } else if (value == 'signin') {
          await showContinueWithGoogleDialog(context);
        } else if (value == 'signout') {
          await AppState.instance.signOut();
          if (context.mounted) context.go('/');
        } else {
          context.go(value);
        }
      },
      itemBuilder: (_) => [
        if (links.isNotEmpty) ...[
          for (final link in links)
            PopupMenuItem(value: link.path, child: Text(link.label)),
          const PopupMenuDivider(),
        ],
        const PopupMenuItem(
          value: 'profile',
          child: Text('My profile'),
        ),
        PopupMenuItem(
          value: signedIn ? 'signout' : 'signin',
          child: Text(signedIn ? 'Sign out' : 'Sign in'),
        ),
      ],
    );
  }
}

class _TopLink extends StatelessWidget {
  final String label;
  final String? path;
  final bool selected;
  final bool dense;
  final VoidCallback? onTap;

  const _TopLink(this.label, this.path,
      {this.selected = false, this.dense = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: dense ? 6 : 10),
      child: InkWell(
        onTap: onTap ?? (path == null ? null : () => context.go(path!)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                fontSize: dense ? 13 : 14.5,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              height: 2,
              width: selected ? 28 : 0,
              color: Colors.white,
            ),
          ],
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final bool mobile;
  final double viewport;
  final VoidCallback onExplore;

  const _Hero({
    required this.mobile,
    required this.viewport,
    required this.onExplore,
  });

  @override
  Widget build(BuildContext context) {
    final copy = _HeroCopy(
      compact: mobile,
      onExplore: onExplore,
      onOrganize: () => context.go('/organizer'),
    );
    final top = mobile ? MediaQuery.paddingOf(context).top + 72 : 84.0;
    final height = mobile
        ? (viewport * 0.92).clamp(640.0, 760.0)
        : (viewport * 0.88).clamp(640.0, 800.0);
    return ColoredBox(
      color: const Color(0xFF07518A),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0xFF07518A)),
            Image.asset(
              'assets/images/home/hero_kick.jpg',
              fit: BoxFit.cover,
              filterQuality: FilterQuality.low,
              cacheWidth: mobile ? 960 : 1600,
              alignment: mobile
                  ? const Alignment(0.42, 0)
                  : const Alignment(0.15, 0),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    const Color(0xE607518A),
                    Color(mobile ? 0xB307518A : 0x5507518A),
                    const Color(0x0007518A),
                  ],
                  stops: mobile ? const [0, 0.55, 0.92] : const [0, 0.30, 0.56],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                mobile ? 20 : 48,
                top,
                mobile ? 20 : 48,
                mobile ? 24 : 40,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: mobile ? 520 : 640),
                  child: copy,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroCopy extends StatelessWidget {
  final bool compact;
  final VoidCallback onExplore;
  final VoidCallback onOrganize;
  const _HeroCopy({
    required this.compact,
    required this.onExplore,
    required this.onOrganize,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          'PLAY  ·  COMPETE  ·  CONNECT',
          style: TextStyle(
            color: Color(0xFFD1D5DB),
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Your Sports\nOur Platform',
          style: TextStyle(
            color: Colors.white,
            fontSize: compact ? 44 : 68,
            height: 0.98,
            fontWeight: FontWeight.w800,
            letterSpacing: -1.6,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
            'Your next tournament is just a click away',
            style: TextStyle(color: Color(0xFFE5E7EB), fontSize: 16, height: 1.45),
          ),
        const SizedBox(height: 22),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton(
              onPressed: onExplore,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF07518A),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                shape: const StadiumBorder(),
              ),
              child: const Text('Explore Tournaments  →',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ),
            OutlinedButton(
              onPressed: onOrganize,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white, width: 1.4),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                shape: const StadiumBorder(),
              ),
              child: const Text('Organize a tournament',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
        const SizedBox(height: 22),
        const _TrustLine(),
      ],
    );
        if (!constraints.maxHeight.isFinite) return column;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: column,
          ),
        );
      },
    );
  }
}

class _TrustLine extends StatelessWidget {
  const _TrustLine();

  static const _faces = [
    'assets/images/home/trust_1.jpg',
    'assets/images/home/trust_2.jpg',
    'assets/images/home/trust_3.jpg',
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 64,
          height: 28,
          child: Stack(
            children: [
              for (var i = 0; i < _faces.length; i++)
                Positioned(
                  left: i * 18,
                  child: _Face(_faces[i]),
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          'Trusted by 1000\nPlayers & teams',
          style: TextStyle(color: Colors.white, fontSize: 12.5, height: 1.25),
        ),
      ],
    );
  }
}

class _Face extends StatelessWidget {
  final String asset;
  const _Face(this.asset);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        image: DecorationImage(image: AssetImage(asset), fit: BoxFit.cover),
      ),
    );
  }
}

class _SportChoice {
  final String name;
  final IconData icon;
  final String? image;
  const _SportChoice(this.name, this.icon, [this.image]);
}

const _sports = [
  _SportChoice('Badminton', Icons.sports_tennis, 'assets/images/home/shuttle_color.jpg'),
  _SportChoice('Cricket', Icons.sports_cricket, 'assets/images/home/cricket.jpg'),
  _SportChoice('Football', Icons.sports_soccer, 'assets/images/home/football.jpg'),
  _SportChoice('Basketball', Icons.sports_basketball, 'assets/images/home/basketball_color.jpg'),
  _SportChoice('Tennis', Icons.sports_tennis, 'assets/images/home/tennis.jpg'),
  _SportChoice('Table Tennis', Icons.sports_baseball, 'assets/images/home/table_tennis_choice.jpg'),
  _SportChoice('Pickleball', Icons.sports_volleyball, 'assets/images/home/pickleball.jpg'),
  _SportChoice('Chess', Icons.grid_view, 'assets/images/home/chess.jpg'),
  _SportChoice('Others', Icons.more_horiz),
];

/// One black-and-white field behind Choose Your Sport and Featured
/// Tournaments. The tone stays light through the sport tiles and dark
/// through the tournament cards, and the change between them is a single
/// gradient centered on the join.
class _SportFeatureFlow extends MultiChildRenderObjectWidget {
  const _SportFeatureFlow({required super.children});

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderSportFeatureFlow();
  }
}

class _ToneParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderSportFeatureFlow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ToneParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ToneParentData> {
  static const double _fade = 200;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ToneParentData) {
      child.parentData = _ToneParentData();
    }
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    var y = 0.0;
    var child = firstChild;
    while (child != null) {
      child.layout(
        BoxConstraints(minWidth: width, maxWidth: width),
        parentUsesSize: true,
      );
      final data = child.parentData! as _ToneParentData;
      data.offset = Offset(0, y);
      y += child.size.height;
      child = data.nextSibling;
    }
    size = constraints.constrain(Size(width, y));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final height = size.height;
    if (height > 0) {
      final split = firstChild?.size.height ?? height / 2;
      final half = _fade / 2;
      final start = (split - half).clamp(0.0, height);
      final end = (split + half).clamp(0.0, height);
      final colors = <Color>[];
      final stops = <double>[];
      void add(double t, Color color) {
        final stop = t.clamp(0.0, 1.0);
        if (stops.isNotEmpty && (stop - stops.last).abs() < 0.001) {
          colors[colors.length - 1] = color;
          return;
        }
        stops.add(stop);
        colors.add(color);
      }

      add(0, const Color(0xFFFFFFFF));
      add(start / height, const Color(0xFFF7F7F7));
      const fade = <Color>[
        Color(0xFFF7F7F7),
        Color(0xFFE7F1F8),
        Color(0xFFC5D9EA),
        Color(0xFF7EABCC),
        Color(0xFF3D7EAE),
        Color(0xFF14629A),
        Color(0xFF07518A),
      ];
      for (var i = 0; i < fade.length; i++) {
        final y = start + (end - start) * (i / (fade.length - 1));
        add(y / height, fade[i]);
      }
      add(1, const Color(0xFF07518A));
      final shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
        stops: stops,
      ).createShader(offset & size);
      context.canvas.drawRect(offset & size, Paint()..shader = shader);
    }
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}

class _ChooseSport extends StatelessWidget {
  final bool mobile;
  final String? selected;
  final ValueChanged<String> onSelect;
  const _ChooseSport({
    super.key,
    required this.mobile,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(mobile ? 16 : 48, 36, mobile ? 16 : 48, 12),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHead(
              kicker: 'ALL SPORTS',
              title: 'Choose Your Sport',
              action: 'View All',
              onAction: () => context.go('/tournaments'),
              dark: false,
            ),
            const SizedBox(height: 26),
            if (mobile)
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.72,
                children: [
                  for (final s in _sports)
                    _SportTile(
                      sport: s,
                      boxed: true,
                      selected: selected == s.name,
                      onTap: () => onSelect(s.name),
                    ),
                ],
              )
            else
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final s in _sports)
                    _SportTile(
                      sport: s,
                      boxed: false,
                      selected: selected == s.name,
                      onTap: () => onSelect(s.name),
                    ),
                ],
              ),
          ],
        ),
    );
  }
}

class _SportTile extends StatelessWidget {
  final _SportChoice sport;
  final bool boxed;
  final bool selected;
  final VoidCallback onTap;
  const _SportTile({
    required this.sport,
    required this.boxed,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final image = sport.image;
    if (image != null) {
      final tile = _photoTile(image);
      if (boxed) return tile;
      return SizedBox(width: 168, height: 196, child: tile);
    }
    final fg = selected ? Colors.white : const Color(0xFF0C2340);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: selected ? const Color(0xFF07518A) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? const Color(0xFF07518A) : const Color(0xFFE5E7EB),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: boxed
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(sport.icon, size: 28, color: fg),
                  const SizedBox(height: 8),
                  Text(
                    sport.name,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: fg,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              )
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(sport.icon, size: 20, color: fg),
                    const SizedBox(width: 8),
                    Text(sport.name,
                        style: TextStyle(color: fg, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _photoTile(String image) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? const Color(0xFF07518A) : const Color(0xFFE5E7EB),
          width: selected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Image.asset(
                image,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.low,
                cacheWidth: 360,
              ),
            ),
            ColoredBox(
              color: selected ? const Color(0xFF07518A) : Colors.white,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                child: Text(
                  sport.name,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Colors.white : const Color(0xFF0C2340),
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShowCard {
  final String id;
  final String sport;
  final String title;
  final String dates;
  final String place;
  final String image;
  final bool live;
  const _ShowCard(
    this.id,
    this.sport,
    this.title,
    this.dates,
    this.place,
    this.image, {
    this.live = false,
  });
}

const _featuredSports = {
  'Badminton',
  'Cricket',
  'Football',
  'Basketball',
  'Tennis',
  'Table Tennis',
  'Pickleball',
  'Chess',
};

/// Live first, then upcoming, four banners at most. View All opens the rest.
List<_ShowCard> _featuredCards(String? sport) {
  final events = AppState.instance.tournaments.where((t) {
    if (t.isFriendly) return false;
    if (t.status != TournamentStatus.live &&
        t.status != TournamentStatus.upcoming) {
      return false;
    }
    if (sport == null) return true;
    if (sport == 'Others') return !_featuredSports.contains(t.sport.label);
    return t.sport.label == sport;
  }).toList()
    ..sort((a, b) {
      final liveA = a.status == TournamentStatus.live ? 0 : 1;
      final liveB = b.status == TournamentStatus.live ? 0 : 1;
      final byStatus = liveA.compareTo(liveB);
      if (byStatus != 0) return byStatus;
      return a.start.compareTo(b.start);
    });
  return [
    for (final t in events.take(4))
      _ShowCard(
        t.id,
        t.sport.label.toUpperCase(),
        t.name,
        _featuredWhen(t),
        t.location.trim(),
        _featuredImage(t),
        live: t.status == TournamentStatus.live,
      ),
  ];
}

String _featuredWhen(Tournament t) {
  final sameDay = t.start.year == t.end.year &&
      t.start.month == t.end.month &&
      t.start.day == t.end.day;
  return sameDay ? Fmt.date(t.start) : Fmt.range(t.start, t.end);
}

String _featuredImage(Tournament t) {
  final banner = t.bannerImageUrl?.trim() ?? '';
  if (banner.isNotEmpty) return banner;
  for (final url in t.venueImageUrls) {
    if (url.trim().isNotEmpty) return url.trim();
  }
  return TournamentCovers.forTournament(t.id);
}

class _Upcoming extends StatelessWidget {
  final bool mobile;
  final String? sport;
  const _Upcoming({super.key, required this.mobile, required this.sport});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final head = _SectionHead(
          kicker: 'FEATURED TOURNAMENTS',
          title: 'Upcoming Tournaments',
          action: 'View All',
          onAction: () => context.go('/tournaments'),
          dark: true,
        );
        final cards = _featuredCards(sport);
        // Same sideways row on phone and laptop — overlay cards, not stacked banners.
        final cardWidth = mobile ? 250.0 : 360.0;
        final body = cards.isEmpty
            ? const _NoUpcoming()
            : SizedBox(
                height: mobile ? 300 : 320,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.only(right: mobile ? 16 : 48),
                  itemCount: cards.length,
                  separatorBuilder: (_, __) =>
                      SizedBox(width: mobile ? 12 : 16),
                  itemBuilder: (_, i) => SizedBox(
                    width: cardWidth,
                    child: _TournamentCard(card: cards[i]),
                  ),
                ),
              );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            mobile ? 16 : 48,
            mobile ? 28 : 42,
            0,
            mobile ? 8 : 42,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(right: mobile ? 16 : 48),
                child: head,
              ),
              SizedBox(height: mobile ? 16 : 20),
              body,
            ],
          ),
        );
      },
    );
  }
}

class _NoUpcoming extends StatelessWidget {
  const _NoUpcoming();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 28),
      child: Text(
        'No Upcoming Tournament',
        style: TextStyle(
          color: Color(0xFF9CA3AF),
          fontWeight: FontWeight.w700,
          fontSize: 16,
        ),
      ),
    );
  }
}

class _TournamentCard extends StatelessWidget {
  final _ShowCard card;
  final bool wide;
  const _TournamentCard({required this.card, this.wide = false});

  @override
  Widget build(BuildContext context) {
    if (wide) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: ColoredBox(
          color: Colors.white,
          child: SizedBox(
            height: 280,
            child: Row(
              children: [
                Expanded(flex: 5, child: _cover()),
                Expanded(
                  flex: 4,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                    child: _copy(context, onDark: false),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 300,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _cover(),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x22000000), Color(0xE6000000)],
                  stops: [0.35, 1],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: _copy(context, onDark: true),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bannerImage(String source) {
    if (source.startsWith('assets/')) {
      return Image.asset(
        source,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.low,
        cacheWidth: wide ? 900 : 500,
      );
    }
    return HostedImage(
      source: source,
      expand: true,
      cacheWidth: wide ? 900 : 500,
    );
  }

  Widget _cover() {
    return Stack(
      fit: StackFit.expand,
      children: [
        _bannerImage(card.image),
        Positioned(
          left: 12,
          top: 12,
          child: Row(
            children: [
              Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF07518A).withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white24),
            ),
            child: Text(
              card.sport,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
              if (card.live) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'LIVE',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _copy(BuildContext context, {required bool onDark}) {
    final title = onDark ? Colors.white : const Color(0xFF0C2340);
    final meta = onDark ? Colors.white70 : const Color(0xFF6B7280);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!onDark) const Spacer(),
        if (onDark) const Spacer(),
        Text(
          card.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: title,
            fontWeight: FontWeight.w800,
            fontSize: onDark ? 22 : 28,
            height: 1.1,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          card.place.isEmpty ? card.dates : '${card.dates}   ·   ${card.place}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: meta, fontSize: 13.5),
        ),
        const SizedBox(height: 16),
        onDark
            ? OutlinedButton(
                onPressed: () => context.go('/tournament/${card.id}'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                  shape: const StadiumBorder(),
                ),
                child: const Text('View Tournament  →',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              )
            : FilledButton(
                onPressed: () => context.go('/tournament/${card.id}'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF07518A),
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                ),
                child: const Text('View Tournament  →',
                    style: TextStyle(fontWeight: FontWeight.w800)),
              ),
      ],
    );
  }
}

class _Why extends StatefulWidget {
  final bool mobile;
  final ScrollController scroll;

  const _Why({
    super.key,
    required this.mobile,
    required this.scroll,
  });

  static const items = [
    (
      'Tournament Overview',
      'Dates, venue, fee, and categories on one page.',
      'assets/images/home/journey_tournament.png',
    ),
    (
      'Tournament Details',
      'Players, courts, and how the event is set up.',
      'assets/images/home/journey_matches.png',
    ),
    (
      'Player Registration',
      'Name, phone, and email in one short form.',
      'assets/images/home/journey_register.png',
    ),
    (
      'Secure Payment',
      'Category fee plus a small convenience charge.',
      'assets/images/home/journey_pay.png',
    ),
    (
      'Registration Confirmation',
      'You are in as soon as you finish.',
      'assets/images/home/journey_confirmed.png',
    ),
    (
      'Draws & Standings',
      'The bracket from the first round to the final.',
      'assets/images/home/journey_draw.png',
    ),
    (
      'Tournament Matches',
      'Court, time, and who you play.',
      'assets/images/home/journey_live.png',
    ),
    (
      'Umpire Roster',
      'The referees on the roster, ready to be allotted.',
      'assets/images/home/journey_umpires.png',
    ),
  ];

  @override
  State<_Why> createState() => _WhyState();
}

class _WhyState extends State<_Why> {
  bool _snapping = false;
  // Sticky offset and slide index are split so Explore/home scrolling far
  // above this section does not rebuild the heavy slide tree every frame.
  final ValueNotifier<double> _into = ValueNotifier<double>(0);
  final ValueNotifier<int> _index = ValueNotifier<int>(0);
  double? _cachedOrigin;
  double? _cachedBandH;
  ScrollController? _boundScroll;

  int get _count => _Why.items.length;

  @override
  void initState() {
    super.initState();
    _bindScroll(widget.scroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncFromScroll();
    });
  }

  @override
  void didUpdateWidget(covariant _Why oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scroll != widget.scroll) {
      _bindScroll(widget.scroll);
      _cachedOrigin = null;
      _cachedBandH = null;
      _syncFromScroll();
    } else if (oldWidget.mobile != widget.mobile) {
      _cachedOrigin = null;
      _cachedBandH = null;
      _syncFromScroll();
    }
  }

  @override
  void dispose() {
    _boundScroll?.removeListener(_syncFromScroll);
    _into.dispose();
    _index.dispose();
    super.dispose();
  }

  void _bindScroll(ScrollController scroll) {
    _boundScroll?.removeListener(_syncFromScroll);
    _boundScroll = scroll;
    scroll.addListener(_syncFromScroll);
  }

  double _bandHeight(BuildContext context) {
    final view = MediaQuery.sizeOf(context).height;
    if (widget.mobile) {
      return view.clamp(560.0, 760.0);
    }
    return (view * 0.92).clamp(620.0, 900.0);
  }

  double? _sectionOrigin({bool force = false}) {
    final bandH = _bandHeight(context);
    if (!force &&
        _cachedOrigin != null &&
        _cachedBandH != null &&
        (_cachedBandH! - bandH).abs() < 0.5) {
      return _cachedOrigin;
    }
    final object = context.findRenderObject();
    if (object == null || !object.attached) return null;
    final viewport = RenderAbstractViewport.maybeOf(object);
    if (viewport == null) return null;
    final origin = viewport.getOffsetToReveal(object, 0).offset;
    _cachedOrigin = origin;
    _cachedBandH = bandH;
    return origin;
  }

  /// True when this tall section can affect the viewport. Explore Tournaments
  /// only scrolls to Choose Your Sport, which is far above — skip work there.
  bool _nearViewport(RenderBox box) {
    final top = box.localToGlobal(Offset.zero).dy;
    final viewH = MediaQuery.sizeOf(context).height;
    const margin = 120.0;
    return top < viewH + margin && top + box.size.height > -margin;
  }

  void _syncFromScroll() {
    if (!mounted || !widget.scroll.hasClients) return;
    final object = context.findRenderObject();
    if (object is! RenderBox || !object.hasSize) return;
    if (!_nearViewport(object)) return;

    final bandH = _bandHeight(context);
    final origin = _sectionOrigin(force: true);
    if (origin == null) return;
    final maxInto = (_count - 1) * bandH;
    final into = (widget.scroll.offset - origin).clamp(0.0, maxInto);
    final index = (into / bandH).round().clamp(0, _count - 1);
    if ((into - _into.value).abs() >= 0.5) {
      _into.value = into;
    }
    if (index != _index.value) {
      _index.value = index;
    }
  }

  void snapToNearest() {
    if (_snapping || !widget.scroll.hasClients || !mounted) return;
    final bandH = _bandHeight(context);
    final origin = _sectionOrigin(force: true);
    if (origin == null) return;
    final raw = widget.scroll.offset - origin;
    // Only snap while the user is inside this section.
    if (raw < -bandH * 0.35 || raw > _count * bandH + bandH * 0.2) return;
    final i = (raw / bandH).round().clamp(0, _count - 1);
    final target = (origin + i * bandH).clamp(
      widget.scroll.position.minScrollExtent,
      widget.scroll.position.maxScrollExtent,
    );
    if ((widget.scroll.offset - target).abs() < 10) return;
    _snapping = true;
    widget.scroll
        .animateTo(
          target,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
        )
        .whenComplete(() {
      _snapping = false;
    });
  }

  Future<void> _go(int next) async {
    if (!widget.scroll.hasClients || !mounted) return;
    final bandH = _bandHeight(context);
    final origin = _sectionOrigin(force: true);
    if (origin == null) return;
    final i = next.clamp(0, _count - 1);
    final target = (origin + i * bandH).clamp(
      widget.scroll.position.minScrollExtent,
      widget.scroll.position.maxScrollExtent,
    );
    _snapping = true;
    await widget.scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeInOutCubic,
    );
    _snapping = false;
  }

  @override
  Widget build(BuildContext context) {
    final mobile = widget.mobile;
    final bandH = _bandHeight(context);
    final totalH = bandH * _count;

    // Offset notifier only moves Positioned; slide content is the child and
    // rebuilds only when the step index changes.
    return ColoredBox(
      color: const Color(0xFF07518A),
      child: SizedBox(
        height: totalH,
        child: ValueListenableBuilder<double>(
          valueListenable: _into,
          child: ValueListenableBuilder<int>(
            valueListenable: _index,
            builder: (context, index, _) {
              final item = _Why.items[index];
              return RepaintBoundary(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    mobile ? 16 : 56,
                    mobile ? 24 : 40,
                    mobile ? 16 : 56,
                    mobile ? 20 : 28,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _WhyIntro(mobile: mobile),
                      SizedBox(height: mobile ? 14 : 18),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 420),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) {
                            final offset = Tween<Offset>(
                              begin: const Offset(0, 0.08),
                              end: Offset.zero,
                            ).animate(animation);
                            return FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: offset,
                                child: child,
                              ),
                            );
                          },
                          child: KeyedSubtree(
                            key: ValueKey<int>(index),
                            child: _WhySlide(
                              index: index,
                              title: item.$1,
                              body: item.$2,
                              image: item.$3,
                              mobile: mobile,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: mobile ? 12 : 16),
                      _WhyPager(
                        index: index,
                        count: _count,
                        onPrev: () => _go(index - 1),
                        onNext: () => _go(index + 1),
                        onDot: _go,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          builder: (context, into, child) {
            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned(
                  top: into,
                  left: 0,
                  right: 0,
                  height: bandH,
                  child: child!,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _WhyIntro extends StatelessWidget {
  final bool mobile;
  const _WhyIntro({required this.mobile});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'WHY CHOOSE SPORTS1',
          style: TextStyle(
            color: Color(0xFF9CA3AF),
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.4,
          ),
        ),
        SizedBox(height: mobile ? 10 : 12),
        Text(
          'Built for Every Player',
          style: TextStyle(
            color: Colors.white,
            fontSize: mobile ? 34 : 58,
            fontWeight: FontWeight.w800,
            letterSpacing: mobile ? -1 : -1.6,
            height: 0.95,
          ),
        ),
      ],
    );
  }
}

class _WhySlide extends StatelessWidget {
  final int index;
  final String title;
  final String body;
  final String image;
  final bool mobile;

  const _WhySlide({
    required this.index,
    required this.title,
    required this.body,
    required this.image,
    required this.mobile,
  });

  @override
  Widget build(BuildContext context) {
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _WhyNode(index: index),
        SizedBox(height: mobile ? 14 : 18),
        Text(
          title,
          style: TextStyle(
            color: Colors.white,
            fontSize: mobile ? 26 : 36,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            height: 1.05,
          ),
        ),
        SizedBox(height: mobile ? 8 : 12),
        Text(
          body,
          style: TextStyle(
            color: const Color(0xFFE5E7EB),
            fontSize: mobile ? 15 : 17,
            height: 1.4,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (!mobile) ...[
          const SizedBox(height: 18),
          Text(
            'Step ${index + 1} of ${_Why.items.length}',
            style: const TextStyle(
              color: Color(0xFF9CA3AF),
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ],
    );

    final phone = DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF08132F),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.55), width: 1.4),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26.5),
        child: Image.asset(
          image,
          fit: BoxFit.contain,
          alignment: Alignment.center,
          filterQuality: FilterQuality.medium,
          cacheWidth: mobile ? 720 : 960,
        ),
      ),
    );

    if (mobile) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            copy,
            const SizedBox(height: 16),
            Expanded(child: phone),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Expanded(flex: 5, child: copy),
          const SizedBox(width: 36),
          Expanded(
            flex: 6,
            child: Align(
              alignment: Alignment.center,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: phone,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WhyPager extends StatelessWidget {
  final int index;
  final int count;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final ValueChanged<int> onDot;

  const _WhyPager({
    required this.index,
    required this.count,
    required this.onPrev,
    required this.onNext,
    required this.onDot,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _WhyArrow(
          icon: Icons.chevron_left,
          enabled: index > 0,
          onTap: onPrev,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < count; i++)
                GestureDetector(
                  onTap: () => onDot(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: i == index ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == index
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        _WhyArrow(
          icon: Icons.chevron_right,
          enabled: index < count - 1,
          onTap: onNext,
        ),
      ],
    );
  }
}

class _WhyArrow extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _WhyArrow({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: enabled
          ? Colors.white.withValues(alpha: 0.14)
          : Colors.white.withValues(alpha: 0.06),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: enabled ? onTap : null,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(
            icon,
            color: enabled ? Colors.white : Colors.white38,
            size: 26,
          ),
        ),
      ),
    );
  }
}

class _WhyNode extends StatelessWidget {
  final int index;
  const _WhyNode({required this.index});

  @override
  Widget build(BuildContext context) {
    final label = (index + 1).toString().padLeft(2, '0');
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF07518A),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _ImpactStat {
  final int target;
  final String suffix;
  final String label;
  const _ImpactStat(this.target, this.suffix, this.label);
}

class _Impact extends StatelessWidget {
  const _Impact();

  static const _stats = [
    _ImpactStat(2, '+', 'Tournaments Hosted'),
    _ImpactStat(1, 'k+', 'Players Registered'),
    _ImpactStat(8, '+', 'Sports Covered'),
    _ImpactStat(15, '+', 'Cities Reached'),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final mobile = c.maxWidth < 900;
        final pad = mobile ? 16.0 : 48.0;
        return ColoredBox(
          color: const Color(0xFF07518A),
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, 36, pad, mobile ? 28 : 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'OUR IMPACT',
                  style: TextStyle(
                    color: Color(0xFF9CA3AF),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Growing the Sports Community',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  "From local tournaments to a larger sporting ecosystem, we're building a platform that brings players, fans and communities together.",
                  style: TextStyle(color: Color(0xFFD1D5DB), height: 1.45),
                ),
                const SizedBox(height: 22),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF053A63),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0x33FFFFFF)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: mobile ? 8 : 20,
                      vertical: mobile ? 18 : 26,
                    ),
                    child: mobile
                        ? Column(
                            children: [
                              for (var i = 0; i < _stats.length; i++) ...[
                                if (i > 0)
                                  const Divider(
                                    height: 22,
                                    color: Color(0x33FFFFFF),
                                  ),
                                _ImpactFigure(stat: _stats[i], mobile: true),
                              ],
                            ],
                          )
                        : Row(
                            children: [
                              for (var i = 0; i < _stats.length; i++) ...[
                                if (i > 0)
                                  Container(
                                    width: 1,
                                    height: 48,
                                    color: const Color(0x33FFFFFF),
                                  ),
                                Expanded(
                                  child: _ImpactFigure(
                                    stat: _stats[i],
                                    mobile: false,
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ImpactFigure extends StatelessWidget {
  final _ImpactStat stat;
  final bool mobile;
  const _ImpactFigure({required this.stat, required this.mobile});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          '${stat.target}${stat.suffix}',
          style: TextStyle(
            color: Colors.white,
            fontSize: mobile ? 28 : 40,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          stat.label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xFFD1D5DB),
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}

class _HomeFooter extends StatelessWidget {
  const _HomeFooter();

  @override
  Widget build(BuildContext context) {
    Widget link(String label, String path) => InkWell(
          onTap: () => context.go(path),
          child: Text(label,
              style: const TextStyle(
                  color: Color(0xFFE5E7EB),
                  fontSize: 15,
                  fontWeight: FontWeight.w600)),
        );
    return ColoredBox(
      color: const Color(0xFF07518A),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(48, 56, 48, 28),
        child: Column(
          children: [
            Wrap(
              spacing: 28,
              runSpacing: 16,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BrandLogo(height: 36, onDark: true, showTagline: false),
                    SizedBox(height: 6),
                    Text('Play. Compete. Connect.',
                        style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13)),
                  ],
                ),
                link('Home', '/'),
                link('Tournaments', '/tournaments'),
                link('Live Scores', '/live'),
                link('About', '/support'),
                link('Contact', '/support'),
                const SocialLinksRow(),
              ],
            ),
            const SizedBox(height: 18),
            const Row(
              children: [
                Text('© 2026 Sports1. All rights reserved.',
                    style: TextStyle(color: Color(0xFF6B7280), fontSize: 12)),
                Spacer(),
                Text('Made for the Sports Community',
                    style: TextStyle(color: Color(0xFF6B7280), fontSize: 12)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHead extends StatelessWidget {
  final String kicker;
  final String title;
  final String action;
  final VoidCallback onAction;
  final bool dark;

  const _SectionHead({
    required this.kicker,
    required this.title,
    required this.action,
    required this.onAction,
    required this.dark,
  });

  @override
  Widget build(BuildContext context) {
    final titleColor = dark ? Colors.white : const Color(0xFF0C2340);
    final mute = dark ? Colors.white : const Color(0xFF6B7280);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                kicker,
                style: TextStyle(
                  color: mute,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                title,
                style: TextStyle(
                  color: titleColor,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(foregroundColor: mute),
          child: Text(
            '$action  →',
            style: TextStyle(color: mute, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}
