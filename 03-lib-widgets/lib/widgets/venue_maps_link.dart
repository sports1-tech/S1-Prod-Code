import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/open_url.dart';
import '../utils/venue_maps.dart';

/// Venue name with a tappable “Open in Maps” action.
class VenueMapsLink extends StatelessWidget {
  final String location;
  final String? mapsUrl;
  final bool compact;

  const VenueMapsLink({
    super.key,
    required this.location,
    this.mapsUrl,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final link = VenueMaps.resolve(location: location, mapsUrl: mapsUrl);

    if (compact) {
      return InkWell(
        onTap: () => openUrl(link),
        borderRadius: BorderRadius.circular(6),
        child: Row(
          children: [
            Icon(Icons.location_on_outlined, size: 15, color: AppColors.textSecondary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                location,
                style: TextStyle(
                  color: AppColors.blue,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.underline,
                  decorationColor: AppColors.blue,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.open_in_new, size: 13, color: AppColors.blue),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.location_on_outlined, size: 16, color: AppColors.textSecondary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                location,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        InkWell(
          onTap: () => openUrl(link),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.map_outlined, size: 15, color: AppColors.blue),
                SizedBox(width: 6),
                Text(
                  'Open in Google Maps',
                  style: TextStyle(
                    color: AppColors.blue,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                SizedBox(width: 4),
                Icon(Icons.open_in_new, size: 13, color: AppColors.blue),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
