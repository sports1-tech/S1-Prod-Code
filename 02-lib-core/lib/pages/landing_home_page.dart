import 'package:flutter/material.dart';

import '../widgets/marketing_home.dart';

/// Public homepage. The marketing layout replaces the older hero carousel.
class LandingHomePage extends StatelessWidget {
  const LandingHomePage({super.key});

  @override
  Widget build(BuildContext context) => const MarketingHome();
}
