import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../theme/app_theme.dart';
import '../utils/open_url.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const _LegalPage(
      kicker: 'PRIVACY',
      title: 'Privacy',
      sections: [
        _LegalSection(
          'What you can do without an account',
          'You can browse tournaments, live scores, draws, and the leaderboard '
              'on sports1 without signing in. We do not ask for a Google account '
              'to watch.',
        ),
        _LegalSection(
          'Google sign-in',
          'Sign-in is only for registering, messaging an organiser, or hosting. '
              'We store the name, email, and photo Google shares so your '
              'registrations stay on one profile. We never post on your behalf.',
        ),
        _LegalSection(
          'What an organiser sees',
          'When you register, the details you enter (name, phone, and anything '
              'else that form asks for) are shared with that tournament’s '
              'organiser so they can run the event.',
        ),
        _LegalSection(
          'Payments',
          'Paid entries are checked out with Razorpay. sports1 does not store '
              'your card number. See Payments & refunds for the fee and refund rules.',
        ),
        _LegalSection(
          'Contact',
          'Privacy questions go to the sports1 contact email below.',
        ),
      ],
    );
  }
}

class TermsPage extends StatelessWidget {
  const TermsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const _LegalPage(
      kicker: 'TERMS',
      title: 'Terms',
      sections: [
        _LegalSection(
          'What sports1 is',
          'sports1 is where organisers '
              'publish events. Players register and follow live scores. Spectators '
              'can watch without an account.',
        ),
        _LegalSection(
          'Organisers',
          'The organiser of a tournament is responsible for the venue, the rules, '
              'the prizes, and the entry fee they set. sports1 provides the pages, '
              'registration, and the courtside scoreboard.',
        ),
        _LegalSection(
          'Players',
          'Registering joins you to that tournament. You can withdraw from your '
              'profile. Any money back follows the refund rule for that tournament, '
              'described on Payments & refunds.',
        ),
        _LegalSection(
          'Live scores',
          'The scoreboard shows the points the organiser taps courtside. Phones '
              'update from those taps.',
        ),
      ],
    );
  }
}

class PaymentsPage extends StatelessWidget {
  const PaymentsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const _LegalPage(
      kicker: 'PAYMENTS',
      title: 'Payments & refunds',
      sections: [
        _LegalSection(
          'Entry fee',
          'The organiser sets the entry fee. It is shown on the tournament page '
              'before you register. A free category is marked as free.',
        ),
        _LegalSection(
          'sports1 convenience fee',
          'A paid entry adds a convenience fee of 2.36% of the entry fee, rounded '
              'up to the next paisa. A ₹500 entry adds ₹11.80. The checkout total '
              'is the entry fee plus that fee.',
        ),
        _LegalSection(
          'How you pay',
          'Online checkout is Razorpay (card or UPI). sports1 does not store your '
              'card number.',
        ),
        _LegalSection(
          'Refunds',
          'Refunds are decided by the tournament organiser. When you withdraw '
              'from a paid entry, the organiser approves or declines the refund '
              'and you are told their decision by email and WhatsApp. Approved '
              'refunds are paid back by the organiser; sports1 does not send '
              'refunds automatically. The convenience fee is not refundable. '
              'If an organiser cancels a tournament, players who paid get a full '
              'refund of the entry fee (terms and conditions apply). The Help Center at sports1.co.in/support '
              'covers withdrawals, cancellations and failed payments in detail.',
        ),
      ],
    );
  }
}

class _LegalPage extends StatelessWidget {
  final String kicker;
  final String title;
  final List<_LegalSection> sections;

  const _LegalPage({
    required this.kicker,
    required this.title,
    required this.sections,
  });

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: PageWidth(
        maxWidth: 760,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SoftCard(
              padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    kicker,
                    style: TextStyle(
                      color: AppColors.court,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    title,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (final section in sections) ...[
              SoftCard(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      section.heading,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      section.body,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        height: 1.5,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            SoftCard(
              padding: const EdgeInsets.all(22),
              child: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'Contact',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  InkWell(
                    onTap: () => openUrl(
                      'mailto:${AppConfig.organizerContactEmail}',
                    ),
                    child: Text(
                      AppConfig.organizerContactEmail,
                      style: TextStyle(
                        color: AppColors.courtDark,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 36),
          ],
        ),
      ),
    );
  }
}

class _LegalSection {
  final String heading;
  final String body;

  const _LegalSection(this.heading, this.body);
}
