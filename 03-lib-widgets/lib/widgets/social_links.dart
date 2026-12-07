import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../config/app_config.dart';
import '../utils/open_url.dart';

/// Instagram and WhatsApp brand icons for the footer.
class SocialLinksRow extends StatelessWidget {
  const SocialLinksRow({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _SocialIconButton(
          tooltip: 'Instagram',
          icon: FontAwesomeIcons.instagram,
          color: const Color(0xFFE4405F),
          url: AppConfig.instagramUrl,
        ),
        const SizedBox(width: 16),
        _SocialIconButton(
          tooltip: 'WhatsApp',
          icon: FontAwesomeIcons.whatsapp,
          color: const Color(0xFF25D366),
          url: AppConfig.whatsAppUrl,
        ),
      ],
    );
  }
}

class _SocialIconButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final Color color;
  final String url;

  const _SocialIconButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.url,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: () => openUrl(url),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: FaIcon(icon, color: color, size: 22),
        ),
      ),
    );
  }
}
