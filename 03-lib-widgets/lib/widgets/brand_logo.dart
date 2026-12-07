import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// sports1 wordmark with the "Play. Compete. Connect." tagline under it.
/// [height] is the wordmark height; the tagline adds roughly 40% below.
class BrandLogo extends StatelessWidget {
  final double height;

  /// When true (dark header/footer), use the on-dark asset: white wordmark
  /// with the blue stylized "1" preserved from the brand file.
  final bool onDark;

  final bool showTagline;

  const BrandLogo({
    super.key,
    this.height = 36,
    this.onDark = false,
    this.showTagline = true,
  });

  static const assetPath = 'assets/images/sports1_logo.png';
  static const assetPathOnDark = 'assets/images/sports1_logo_on_dark.png';

  /// Width / height of the cropped wordmark PNGs (795 × 246).
  static const aspectRatio = 795 / 246;

  @override
  Widget build(BuildContext context) {
    final mark = _wordmark();
    if (!showTagline) return mark;
    final taglineSize = (height * 0.32).clamp(8.0, 16.0);
    return Semantics(
      label: 'sports1. ${BrandTagline.label}',
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            mark,
            SizedBox(height: (height * 0.08).clamp(2.0, 6.0)),
            Text(
              BrandTagline.label,
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: onDark
                    ? Colors.white.withValues(alpha: 0.9)
                    : AppColors.ink.withValues(alpha: 0.75),
                fontWeight: FontWeight.w700,
                fontSize: taglineSize,
                letterSpacing: taglineSize >= 13 ? 0.6 : 0.15,
                height: 1.05,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _wordmark() {
    return SizedBox(
      height: height,
      width: height * aspectRatio,
      child: Image.asset(
        onDark ? assetPathOnDark : assetPath,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'sports1',
            style: TextStyle(
              color: onDark ? Colors.white : const Color(0xFF0A162F),
              fontWeight: FontWeight.w900,
              fontSize: height * 0.8,
              fontStyle: FontStyle.italic,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

/// High-contrast tagline rendered as real type.
class BrandTagline extends StatelessWidget {
  static const label = 'Play. Compete. Connect.';

  final bool onDark;
  final double fontSize;
  final TextAlign textAlign;

  const BrandTagline({
    super.key,
    this.onDark = false,
    this.fontSize = 13,
    this.textAlign = TextAlign.center,
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      textAlign: textAlign,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: onDark ? Colors.white : AppColors.ink,
        fontWeight: FontWeight.w800,
        fontSize: fontSize,
        letterSpacing: fontSize >= 14 ? 1.1 : 0.6,
        height: 1.15,
      ),
    );
  }
}

/// Wordmark stacked with a readable tagline.
class BrandLockup extends StatelessWidget {
  final double logoHeight;
  final bool onDark;
  final double taglineSize;
  final bool compact;
  final CrossAxisAlignment alignment;

  const BrandLockup({
    super.key,
    this.logoHeight = 36,
    this.onDark = false,
    this.taglineSize = 13,
    this.compact = false,
    this.alignment = CrossAxisAlignment.center,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: alignment,
      children: [
        BrandLogo(height: logoHeight, onDark: onDark, showTagline: false),
        SizedBox(height: compact ? 4 : 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignment == CrossAxisAlignment.start
              ? Alignment.centerLeft
              : Alignment.center,
          child: BrandTagline(
            onDark: onDark,
            fontSize: taglineSize,
            textAlign: alignment == CrossAxisAlignment.start
                ? TextAlign.left
                : TextAlign.center,
          ),
        ),
      ],
    );
  }
}
