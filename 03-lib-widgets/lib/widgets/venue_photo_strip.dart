import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

/// Draws a stored photo: a data URL, an asset path, or a network link.
class HostedImage extends StatelessWidget {
  final String source;
  final BoxFit fit;
  final Alignment alignment;
  final double? height;

  /// Fill a parent that already has a width and a height.
  final bool expand;

  /// Decode at this width so a list cover is not the full photo.
  final int? cacheWidth;

  const HostedImage({
    super.key,
    required this.source,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.height,
    this.expand = false,
    this.cacheWidth,
  });

  @override
  Widget build(BuildContext context) {
    final provider = _provider();
    if (provider == null) return const ColoredBox(color: Color(0xFF1C1917));
    final decoration = DecorationImage(
      image: provider,
      fit: fit,
      alignment: alignment,
    );
    if (expand) {
      return SizedBox.expand(
        child: DecoratedBox(decoration: BoxDecoration(image: decoration)),
      );
    }
    return Image(
      image: provider,
      height: height,
      fit: fit,
      alignment: alignment,
      errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF1C1917)),
    );
  }

  static final Map<String, MemoryImage> _decoded = {};

  ImageProvider? _provider() {
    final src = source.trim();
    if (src.isEmpty) return null;
    ImageProvider? provider;
    if (src.startsWith('data:')) {
      final cached = _decoded[src];
      if (cached != null) {
        provider = cached;
      } else {
        final comma = src.indexOf(',');
        if (comma < 0) return null;
        try {
          provider = _decoded[src] =
              MemoryImage(base64Decode(src.substring(comma + 1)));
        } catch (_) {
          return null;
        }
      }
    } else if (src.startsWith('assets/')) {
      provider = AssetImage(src);
    } else {
      provider = NetworkImage(src);
    }
    final width = cacheWidth;
    if (width == null) return provider;
    return ResizeImage(provider, width: width);
  }
}

/// Venue photos. One or two stay still. More than two advance on their own.
class VenuePhotoStrip extends StatefulWidget {
  final List<String> urls;
  final double height;
  final String fallbackAsset;

  const VenuePhotoStrip({
    super.key,
    required this.urls,
    required this.height,
    required this.fallbackAsset,
  });

  @override
  State<VenuePhotoStrip> createState() => _VenuePhotoStripState();
}

class _VenuePhotoStripState extends State<VenuePhotoStrip> {
  static const _every = Duration(seconds: 4);

  PageController? _pages;
  Timer? _timer;
  int _index = 0;

  bool get _slides => widget.urls.length > 2;

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(covariant VenuePhotoStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.urls.length != widget.urls.length ||
        (_slides && _pages == null)) {
      _index =
          widget.urls.isEmpty ? 0 : _index.clamp(0, widget.urls.length - 1);
      _bind();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages?.dispose();
    super.dispose();
  }

  void _bind() {
    _timer?.cancel();
    if (!_slides) {
      _pages?.dispose();
      _pages = null;
      return;
    }
    _pages ??= PageController();
    _timer = Timer.periodic(_every, (_) {
      final pages = _pages;
      if (!mounted || pages == null || !pages.hasClients) return;
      final next = (_index + 1) % widget.urls.length;
      pages.animateToPage(
        next,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final urls = widget.urls;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: switch (urls.length) {
          0 => HostedImage(source: widget.fallbackAsset, expand: true),
          1 => HostedImage(source: urls.first, expand: true),
          2 => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: HostedImage(source: urls[0], expand: true)),
                const SizedBox(width: 4),
                Expanded(child: HostedImage(source: urls[1], expand: true)),
              ],
            ),
          _ => _slideshow(urls),
        },
      ),
    );
  }

  Widget _slideshow(List<String> urls) {
    final pages = _pages;
    if (pages == null) return HostedImage(source: urls.first, expand: true);
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: pages,
          itemCount: urls.length,
          onPageChanged: (i) {
            setState(() => _index = i);
            _bind();
          },
          itemBuilder: (context, i) =>
              HostedImage(source: urls[i], expand: true),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 10,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < urls.length; i++)
                Container(
                  width: i == _index ? 16 : 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: i == _index
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
