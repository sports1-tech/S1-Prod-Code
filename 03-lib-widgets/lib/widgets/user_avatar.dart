import 'dart:convert';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Avatar that prefers a Google profile photo, then falls back to initials.
class UserAvatar extends StatelessWidget {
  final String initials;
  final String? photoUrl;
  final double radius;

  const UserAvatar({
    super.key,
    required this.initials,
    this.photoUrl,
    this.radius = 16,
  });

  @override
  Widget build(BuildContext context) {
    final url = photoUrl?.trim();
    final hasPhoto = url != null && url.isNotEmpty;
    ImageProvider? image;
    if (hasPhoto && url.startsWith('data:')) {
      final encoded = url.split(',').last;
      try {
        image = MemoryImage(base64Decode(encoded));
      } catch (_) {}
    } else if (hasPhoto) {
      image = NetworkImage(url);
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.court,
      backgroundImage: image,
      child: image != null
          ? null
          : Text(
              initials,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: radius * 0.7,
              ),
            ),
    );
  }
}
