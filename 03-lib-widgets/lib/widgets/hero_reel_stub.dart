import 'package:flutter/widgets.dart';

/// Still frame used where a background video element is not available.
class HeroReel extends StatelessWidget {
  final bool active;
  const HeroReel({super.key, this.active = true});

  static void setPlaying(bool playing) {}

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/home/shuttle_color.jpg',
      fit: BoxFit.cover,
      alignment: Alignment.center,
      filterQuality: FilterQuality.medium,
    );
  }
}
