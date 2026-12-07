import 'dart:async';

import 'package:flutter/material.dart';

import '../models/promo_ad.dart';
import '../theme/app_theme.dart';
import '../utils/open_url.dart';

/// Compact auto-rotating homepage ad banner. Swap [ads] for live inventory later.
class PromoAdCarousel extends StatefulWidget {
  final List<PromoAd> ads;

  const PromoAdCarousel({super.key, required this.ads});

  @override
  State<PromoAdCarousel> createState() => _PromoAdCarouselState();
}

class _PromoAdCarouselState extends State<PromoAdCarousel> {
  static const _rotateEvery = Duration(seconds: 5);

  late final PageController _pageController;
  Timer? _timer;
  int _index = 0;

  List<PromoAd> get _ads => widget.ads;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _restartTimer();
  }

  @override
  void didUpdateWidget(covariant PromoAdCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ads.length != widget.ads.length) {
      _index = _ads.isEmpty ? 0 : _index.clamp(0, _ads.length - 1);
      _restartTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _restartTimer() {
    _timer?.cancel();
    if (_ads.length <= 1) return;
    _timer = Timer.periodic(_rotateEvery, (_) {
      if (!mounted || !_pageController.hasClients) return;
      final next = (_index + 1) % _ads.length;
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 480),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  void _openAd(PromoAd ad) {
    final url = ad.ctaUrl?.trim();
    if (url != null && url.isNotEmpty) {
      openUrl(url);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Sample advertisement — paid listings can be added later.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ads = _ads;
    if (ads.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Sponsored',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w800,
            fontSize: 11,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            final height = compact ? 132.0 : 148.0;
            return SizedBox(
              height: height,
              child: PageView.builder(
                controller: _pageController,
                itemCount: ads.length,
                onPageChanged: (i) {
                  setState(() => _index = i);
                  _restartTimer();
                },
                itemBuilder: (context, i) {
                  return _PromoAdSlide(
                    ad: ads[i],
                    compact: compact,
                    onCta: () => _openAd(ads[i]),
                  );
                },
              ),
            );
          },
        ),
        if (ads.length > 1) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < ads.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _index ? 18 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: i == _index
                        ? AppColors.court
                        : AppColors.court.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _PromoAdSlide extends StatelessWidget {
  final PromoAd ad;
  final bool compact;
  final VoidCallback onCta;

  const _PromoAdSlide({
    required this.ad,
    required this.compact,
    required this.onCta,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [ad.startColor, ad.endColor],
              ),
            ),
          ),
          if (ad.imageAsset != null || ad.imageUrl != null)
            Align(
              alignment: Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: compact ? 0.48 : 0.42,
                child: _AdImage(ad: ad),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Colors.black.withValues(alpha: 0.62),
                  Colors.black.withValues(alpha: compact ? 0.28 : 0.18),
                  Colors.transparent,
                ],
                stops: const [0, 0.48, 1],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 16 : 22,
              compact ? 14 : 16,
              compact ? 16 : 22,
              compact ? 12 : 14,
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 7,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(ad.icon, color: Colors.white70, size: 16),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              ad.brand,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        ad.message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.92),
                          fontWeight: FontWeight.w700,
                          fontSize: compact ? 16 : 18,
                          height: 1.2,
                        ),
                      ),
                      const Spacer(),
                      if (ad.ctaLabel.trim().isNotEmpty)
                        TextButton(
                          onPressed: onCta,
                          style: TextButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.ink,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                          child: Text(
                            ad.ctaLabel,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(width: compact ? 8 : 24),
                const Spacer(flex: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdImage extends StatelessWidget {
  final PromoAd ad;

  const _AdImage({required this.ad});

  @override
  Widget build(BuildContext context) {
    final asset = ad.imageAsset;
    final url = ad.imageUrl;
    Widget image;
    if (asset != null && asset.isNotEmpty) {
      image = Image.asset(
        asset,
        fit: BoxFit.cover,
        alignment: Alignment.centerRight,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    } else if (url != null && url.isNotEmpty) {
      image = Image.network(
        url,
        fit: BoxFit.cover,
        alignment: Alignment.centerRight,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    } else {
      return const SizedBox.shrink();
    }
    return image;
  }
}
