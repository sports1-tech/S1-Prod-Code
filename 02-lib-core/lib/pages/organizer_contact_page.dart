import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../state/app_state.dart';
import '../utils/open_url.dart';
import '../widgets/app_shell.dart';
import '../widgets/host_tour.dart';

/// Shows [child] only to authorized organizers; everyone else gets the
/// sports1 host tour. Wraps every `/organizer/*` route so typing a URL
/// never reaches the create / manage screens.
class OrganizerGate extends StatelessWidget {
  final Widget child;

  const OrganizerGate({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final access = AppState.instance.organizerAccess;
        if (access == true) return child;
        if (AppConfig.emailOnlySignIn ||
            (access == null && AppState.instance.currentUser != null)) {
          return const AppScaffold(
            showFooter: false,
            body: Padding(
              padding: EdgeInsets.symmetric(vertical: 120),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        return const OrganizerContactPage();
      },
    );
  }
}

class OrganizerContactPage extends StatelessWidget {
  const OrganizerContactPage({super.key});

  static const phoneIntl = '917977869282';

  static void _whatsapp() {
    final text = Uri.encodeComponent(
      'Hi sports1, I want to organise a tournament.',
    );
    openUrl('https://wa.me/$phoneIntl?text=$text');
  }

  static void _call() => openUrl('tel:+$phoneIntl');

  static void _gmail() =>
      openUrl('mailto:${AppConfig.organizerContactEmail}');

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      showFooter: false,
      fillViewport: true,
      body: HostTour(
        onWhatsApp: _whatsapp,
        onCall: _call,
        onGmail: _gmail,
      ),
    );
  }
}
