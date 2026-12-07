import 'package:flutter/material.dart';

/// One homepage advertisement slot.
///
/// Dummy ads ship in [samplePromoAds]. Replace the catalog later by loading
/// the same fields from an admin panel or Realtime Database path such as
/// `/v1/promoAds`.
class PromoAd {
  final String id;
  final String brand;
  final String message;
  final String ctaLabel;
  final String? ctaUrl;
  final String? imageAsset;
  final String? imageUrl;
  final Color startColor;
  final Color endColor;
  final IconData icon;
  final bool active;

  const PromoAd({
    required this.id,
    required this.brand,
    required this.message,
    this.ctaLabel = 'Shop Now',
    this.ctaUrl,
    this.imageAsset,
    this.imageUrl,
    required this.startColor,
    required this.endColor,
    this.icon = Icons.sports_tennis,
    this.active = true,
  });

  factory PromoAd.fromJson(Map<String, dynamic> m) => PromoAd(
        id: m['id']?.toString() ?? '',
        brand: m['brand']?.toString() ?? '',
        message: m['message']?.toString() ?? '',
        ctaLabel: m['ctaLabel']?.toString() ?? 'Shop Now',
        ctaUrl: m['ctaUrl']?.toString(),
        imageAsset: m['imageAsset']?.toString(),
        imageUrl: m['imageUrl']?.toString(),
        startColor: _color(m['startColor'], const Color(0xFF0F172A)),
        endColor: _color(m['endColor'], const Color(0xFF111111)),
        active: m['active'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'brand': brand,
        'message': message,
        'ctaLabel': ctaLabel,
        if (ctaUrl != null) 'ctaUrl': ctaUrl,
        if (imageAsset != null) 'imageAsset': imageAsset,
        if (imageUrl != null) 'imageUrl': imageUrl,
        'startColor': startColor.toARGB32(),
        'endColor': endColor.toARGB32(),
        'active': active,
      };

  static Color _color(dynamic raw, Color fallback) {
    if (raw is int) return Color(raw);
    if (raw is String) {
      final hex = raw.replaceFirst('#', '');
      final value = int.tryParse(hex, radix: 16);
      if (value == null) return fallback;
      return Color(hex.length == 6 ? 0xFF000000 | value : value);
    }
    return fallback;
  }
}

/// Sample badminton-store ads until paid inventory is wired up.
const samplePromoAds = <PromoAd>[
  PromoAd(
    id: 'ad-yonex-store',
    brand: 'Yonex Badminton Store',
    message: 'Shop badminton gear',
    ctaLabel: 'Shop Now',
    imageAsset: 'assets/images/ads/ad_rackets.webp',
    startColor: Color(0xFF000000),
    endColor: Color(0xFF111111),
  ),
  PromoAd(
    id: 'ad-equipment',
    brand: 'Badminton Equipment Store',
    message: 'Get your rackets & shoes',
    ctaLabel: 'View Store',
    imageAsset: 'assets/images/ads/ad_shoes.webp',
    startColor: Color(0xFF000000),
    endColor: Color(0xFF404040),
    icon: Icons.shopping_bag_outlined,
  ),
  PromoAd(
    id: 'ad-accessories',
    brand: 'Badminton Accessories',
    message: 'Grips, shuttles & more',
    ctaLabel: 'Shop Now',
    imageAsset: 'assets/images/ads/ad_accessories.webp',
    startColor: Color(0xFF000000),
    endColor: Color(0xFF111111),
    icon: Icons.inventory_2_outlined,
  ),
];

/// Turn on once a real sponsor signs up; the slides above are placeholders.
const bool showSponsoredAds = false;

List<PromoAd> activePromoAds() => [
      if (showSponsoredAds)
        for (final ad in samplePromoAds)
          if (ad.active) ad,
    ];
