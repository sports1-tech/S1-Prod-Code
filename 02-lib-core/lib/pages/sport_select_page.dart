import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';

/// First step before create: pick Badminton or Cricket.
class SportSelectPage extends StatelessWidget {
  final TournamentFormat? initialFormat;

  const SportSelectPage({super.key, this.initialFormat});

  void _go(BuildContext context, Sport sport) {
    final q = <String, String>{'sport': sport.name};
    if (initialFormat != null) q['format'] = initialFormat!.name;
    final qs = q.entries.map((e) => '${e.key}=${e.value}').join('&');
    context.go('/organizer/create?$qs');
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return AppScaffold(
      showFooter: false,
      body: ColoredBox(
        color: const Color(0xFFF7FAFC),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: SizedBox(
              width: double.infinity,
              child: Padding(
              padding: EdgeInsets.fromLTRB(
                wide ? 28 : 16,
                wide ? 36 : 22,
                wide ? 28 : 16,
                40,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Host a tournament',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          letterSpacing: -0.6,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Choose the sport first. Badminton and Cricket each get their own setup — formats, entries, and scoring.',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: AppColors.textSecondary,
                          height: 1.45,
                        ),
                  ),
                  const SizedBox(height: 28),
                  _SportCard(
                    sport: Sport.badminton,
                    imageAsset: 'assets/images/home/shuttle_color.jpg',
                    subtitle: 'Singles, doubles & mixed draws',
                    onTap: () => _go(context, Sport.badminton),
                  ),
                  const SizedBox(height: 16),
                  _SportCard(
                    sport: Sport.cricket,
                    imageAsset: 'assets/images/home/cricket.jpg',
                    subtitle: 'ODI, Test, T20, T10 & T5',
                    onTap: () => _go(context, Sport.cricket),
                  ),
                  const SizedBox(height: 24),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => AppBackButton.goBack(
                        context,
                        fallback: '/organizer',
                      ),
                      icon: const Icon(Icons.arrow_back, size: 18),
                      label: const Text('Back to Host'),
                    ),
                  ),
                ],
              ),
            ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SportCard extends StatefulWidget {
  final Sport sport;
  final String imageAsset;
  final String subtitle;
  final VoidCallback onTap;

  const _SportCard({
    required this.sport,
    required this.imageAsset,
    required this.subtitle,
    required this.onTap,
  });

  @override
  State<_SportCard> createState() => _SportCardState();
}

class _SportCardState extends State<_SportCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(18),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            width: double.infinity,
            height: 280,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: _hover ? AppColors.brand : AppColors.divider,
                width: _hover ? 2 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.brand.withValues(alpha: _hover ? 0.16 : 0.06),
                  blurRadius: _hover ? 28 : 12,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  widget.imageAsset,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    color: AppColors.surfaceMuted,
                    alignment: Alignment.center,
                    child: Icon(
                      widget.sport.icon,
                      size: 64,
                      color: AppColors.brand,
                    ),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x33000000),
                        Color(0xE007518A),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 18,
                  top: 18,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'LIVE ON SPORTS1',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 18,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(widget.sport.icon, color: Colors.white, size: 28),
                      const SizedBox(height: 8),
                      Text(
                        widget.sport.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Colors.white.withValues(alpha: 0.92),
                            ),
                      ),
                      const SizedBox(height: 12),
                      const FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Continue',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(width: 6),
                            Icon(
                              Icons.arrow_forward,
                              color: Colors.white,
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
