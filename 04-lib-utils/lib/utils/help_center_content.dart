/// Help Center content and the instant-answer search behind
/// "How can we help?". Answers describe how the app actually behaves; keep
/// them in sync with withdrawal, payment and refund logic.
library;

class HelpFaq {
  final String id;
  final String question;
  final String answer;

  /// Extra words people type that do not appear in the question or answer.
  final List<String> keywords;

  const HelpFaq({
    required this.id,
    required this.question,
    required this.answer,
    this.keywords = const [],
  });
}

class HelpSection {
  final String id;
  final String title;
  final String subtitle;
  final List<HelpFaq> faqs;

  const HelpSection({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.faqs,
  });
}

/// "New to sports1? Start here" — each entry opens one FAQ.
const helpStartHere = <({String title, String subtitle, String faqId})>[
  (
    title: 'What is sports1 and how does it work?',
    subtitle: 'Who it is for, and the flow from finding a tournament to '
        'following live scores.',
    faqId: 'what-is-sports1',
  ),
  (
    title: 'How do I register for a tournament?',
    subtitle: 'Pick your categories, add your details, pay, and get confirmed.',
    faqId: 'how-register',
  ),
  (
    title: 'Fees and payments explained',
    subtitle: 'Entry fee, the 2.36% convenience fee, and how you pay.',
    faqId: 'what-fees',
  ),
  (
    title: 'How do I host a tournament?',
    subtitle: 'Get organiser access, publish your event, and run it live.',
    faqId: 'how-host',
  ),
];

/// Chips under the search box.
const helpCommonQuestions = <({String label, String query})>[
  (label: 'How do refunds work?', query: 'refund'),
  (label: 'Can I withdraw?', query: 'Can I withdraw after registering?'),
  (label: 'Tournament cancelled?', query: 'tournament cancelled'),
  (label: 'What are the fees?', query: 'fees'),
];

const helpSections = <HelpSection>[
  HelpSection(
    id: 'refunds',
    title: 'Refunds',
    subtitle: 'Money back after a withdrawal, failed payments, and fees',
    faqs: [
      HelpFaq(
        id: 'refund-how',
        question: 'How do refunds work on sports1?',
        answer: 'Each tournament is run by its organiser, who sets the entry '
            'fee and decides refunds. When you withdraw from a paid entry, the '
            'organiser gets your request and either approves or declines the '
            'refund. You get an email (and a WhatsApp message if you opted in) '
            'with their decision.\n\n'
            'An approved refund is paid back by the organiser through their '
            'payment method. sports1 does not send refunds automatically.',
        keywords: ['money back', 'return', 'returns', 'reimburse', 'refund policy'],
      ),
      HelpFaq(
        id: 'refund-time',
        question: 'My refund was approved. When will I get the money?',
        answer: 'The organiser pays approved refunds, so the timing depends on '
            'their payment method. If it has not reached you within 7 days of '
            'the approval message, message us on WhatsApp with the tournament '
            'name and your registered phone number and we will follow up with '
            'the organiser.',
        keywords: ['refund status', 'not received', 'pending refund', 'how long'],
      ),
      HelpFaq(
        id: 'refund-declined',
        question: 'My refund was declined. What can I do?',
        answer: 'The organiser makes the final refund decision for their '
            'tournament. If you think it was declined by mistake, reply to the '
            'organiser or contact us with the tournament name and we will help '
            'you reach them.',
        keywords: ['rejected', 'not approved', 'denied'],
      ),
      HelpFaq(
        id: 'refund-convenience-fee',
        question: 'Is the convenience fee refunded?',
        answer: 'No. The 2.36% convenience fee covers online payment processing '
            'and is not refundable, even when the organiser approves a refund '
            'of your entry fee.',
        keywords: ['2.36', 'processing fee', 'gateway fee'],
      ),
      HelpFaq(
        id: 'refund-failed-payment',
        question: 'My payment failed but money was deducted. What now?',
        answer: 'If a payment fails after money leaves your account, Razorpay '
            'returns it to the same account automatically, usually within 5–7 '
            'working days. You are not registered for a failed payment, so you '
            'can try again. If the money has not come back after 7 working '
            'days, send us the payment ID from your bank or UPI app.',
        keywords: ['deducted', 'debited', 'payment failed', 'stuck', 'upi failed'],
      ),
      HelpFaq(
        id: 'refund-double-charge',
        question: 'I was charged twice for the same entry.',
        answer: 'Send us both payment IDs on WhatsApp or by email. We check them '
            'against your registration and the duplicate payment is refunded '
            'to the same account.',
        keywords: ['duplicate', 'double', 'twice', 'two payments'],
      ),
    ],
  ),
  HelpSection(
    id: 'cancellation',
    title: 'Tournament & match cancellation',
    subtitle: 'Cancelled or postponed events, no-shows, and walkovers',
    faqs: [
      HelpFaq(
        id: 'cancel-tournament',
        question: 'What happens if a tournament is cancelled?',
        answer: 'If the organiser cancels the whole tournament, players who paid '
            'get a full refund of their entry fee (terms and conditions '
            'apply). The organiser or sports1 will contact registered players '
            'on the email and phone number used to register.',
        keywords: ['called off', 'cancelled event', 'cancellation', 'cancel'],
      ),
      HelpFaq(
        id: 'cancel-postponed',
        question: 'What if the tournament is postponed or the dates change?',
        answer: 'Your registration stays valid for the new dates. If you cannot '
            'play on the new dates, contact the organiser to withdraw and ask '
            'for a refund.',
        keywords: ['rescheduled', 'date change', 'moved', 'delay', 'postpone'],
      ),
      HelpFaq(
        id: 'cancel-opponent-no-show',
        question: 'My opponent did not turn up. What happens to my match?',
        answer: 'The organiser or umpire can award you a walkover. The match is '
            'recorded as a win for you and you move to the next round in the '
            'draw.',
        keywords: ['walkover', 'no show', 'absent', 'opponent missing'],
      ),
      HelpFaq(
        id: 'cancel-i-cannot-play',
        question: 'I cannot make it to my match. What should I do?',
        answer: 'Tell the organiser as early as possible. Once the draw is made '
            'you can no longer withdraw from the app. If you do not turn up, '
            'your opponent is awarded a walkover. Entry fees are not refunded '
            'for a no-show.',
        keywords: ['miss my match', 'late', 'injured', 'injury', 'no show', 'absent'],
      ),
      HelpFaq(
        id: 'cancel-match-delayed',
        question: 'My match is running late. Where do I check the new time?',
        answer: 'Open the tournament’s live page. Court times update when '
            'earlier matches run long, so the court and time shown there are '
            'the latest.',
        keywords: ['delay', 'delayed', 'court time', 'schedule', 'timing'],
      ),
    ],
  ),
  HelpSection(
    id: 'withdrawal',
    title: 'Withdrawal policy',
    subtitle: 'Leaving a tournament or waitlist after you register',
    faqs: [
      HelpFaq(
        id: 'withdraw-can-i',
        question: 'Can I withdraw after registering?',
        answer: 'Yes, if all of these are true:\n'
            '• The organiser allows withdrawals for that tournament.\n'
            '• It is before the organiser’s withdrawal deadline. If they did '
            'not set one, you have 2 days from when you registered.\n'
            '• The tournament has not started.\n'
            '• The draw does not already include you in a match.',
        keywords: [
          'withdraw',
          'withdrawal',
          'leave',
          'quit',
          'pull out',
          'drop out',
          'unregister',
        ],
      ),
      HelpFaq(
        id: 'withdraw-how',
        question: 'How do I withdraw?',
        answer: 'Sign in, open your Profile, find the tournament, and tap '
            'Withdraw next to the category you want to leave. The organiser is '
            'told straight away and decides any refund.',
        keywords: ['steps', 'where', 'leave tournament'],
      ),
      HelpFaq(
        id: 'withdraw-missing',
        question: 'Why can’t I see the Withdraw button?',
        answer: 'Withdrawal has closed for that entry. That happens when the '
            'deadline has passed, the tournament has started, the draw already '
            'includes you, or the organiser turned withdrawals off. Contact '
            'the organiser if you still cannot play.',
        keywords: ['withdraw not showing', 'cannot withdraw', 'closed'],
      ),
      HelpFaq(
        id: 'withdraw-refund',
        question: 'Do I get my money back if I withdraw?',
        answer: 'Withdrawing sends a refund request to the organiser. They '
            'approve or decline it, and you are told their decision by email '
            'and WhatsApp. See “How do refunds work on sports1?” for the rest.',
        keywords: ['refund after withdraw'],
      ),
      HelpFaq(
        id: 'withdraw-waitlist',
        question: 'Can I leave a waitlist?',
        answer: 'Yes. You can leave a waitlist any time before the tournament '
            'starts, even after the normal withdrawal deadline.',
        keywords: ['waiting list', 'waitlisted'],
      ),
      HelpFaq(
        id: 'withdraw-spot',
        question: 'What happens to my spot when I withdraw?',
        answer: 'Your spot opens up. If the category has a waitlist, the first '
            'player on it is moved into your place.',
        keywords: ['slot', 'place', 'waitlist promotion'],
      ),
    ],
  ),
  HelpSection(
    id: 'payments',
    title: 'Payments & fees',
    subtitle: 'What you pay and how',
    faqs: [
      HelpFaq(
        id: 'what-fees',
        question: 'What fees do I pay?',
        answer: 'You pay the entry fee set by the organiser, plus a 2.36% '
            'convenience fee for online payment. For a ₹500 entry the '
            'convenience fee is ₹11.80, so you pay ₹511.80. The sports1 '
            'platform fee is free during launch. Free categories cost nothing.',
        keywords: ['price', 'cost', 'charges', 'platform fee', 'entry fee', 'fee'],
      ),
      HelpFaq(
        id: 'how-pay',
        question: 'How can I pay?',
        answer: 'Checkout is through Razorpay, so you can pay with UPI, debit '
            'or credit card, or netbanking. sports1 never sees or stores your '
            'card number.',
        keywords: ['upi', 'card', 'razorpay', 'gpay', 'phonepe', 'paytm', 'netbanking'],
      ),
      HelpFaq(
        id: 'payment-confirmation',
        question: 'How do I know my registration is confirmed?',
        answer: 'After payment you see a confirmation screen and get an email '
            '(and a WhatsApp message if you opted in). Your Profile also lists '
            'every tournament and category you are registered for. Check your '
            'spam folder if the email has not arrived.',
        keywords: ['confirmation', 'receipt', 'email not received', 'registered'],
      ),
    ],
  ),
  HelpSection(
    id: 'getting-started',
    title: 'Registering & playing',
    subtitle: 'Accounts, registration, and live scores',
    faqs: [
      HelpFaq(
        id: 'what-is-sports1',
        question: 'What is sports1 and how does it work?',
        answer: 'sports1 is where badminton organisers publish tournaments and '
            'players register and pay online. On the day, the organiser scores '
            'each match courtside and everyone follows the live scores, draws '
            'and results on their phone. Anyone can browse and watch without '
            'an account.',
        keywords: ['about', 'what is', 'how it works', 'sports1'],
      ),
      HelpFaq(
        id: 'how-register',
        question: 'How do I register for a tournament?',
        answer: 'Open the tournament and tap Register. Choose your categories, '
            'enter your details (and your partner’s for doubles), review the '
            'total, and pay. You sign in with Google only at this step.',
        keywords: ['sign up', 'join', 'enter', 'registration', 'entry'],
      ),
      HelpFaq(
        id: 'doubles-partner',
        question: 'What do I need for a doubles entry?',
        answer: 'Your partner’s first and last name, 10-digit phone number, '
            'and email. You register and pay once for the pair.',
        keywords: ['partner', 'doubles', 'mixed', 'pair'],
      ),
      HelpFaq(
        id: 'category-full',
        question: 'The category is full. Can I still get in?',
        answer: 'If the organiser has turned on a waitlist, you can join it. '
            'When a registered player withdraws, the first player on the '
            'waitlist is moved in.',
        keywords: ['full', 'sold out', 'no slots', 'waitlist'],
      ),
      HelpFaq(
        id: 'watch-without-account',
        question: 'Do I need an account to watch live scores?',
        answer: 'No. Tournaments, live scores, draws, results and the '
            'leaderboard are open to everyone. You only sign in to register, '
            'message an organiser, or host.',
        keywords: ['spectator', 'watch', 'live score', 'login', 'sign in'],
      ),
    ],
  ),
  HelpSection(
    id: 'hosting',
    title: 'Hosting a tournament',
    subtitle: 'For organisers',
    faqs: [
      HelpFaq(
        id: 'how-host',
        question: 'How do I host a tournament on sports1?',
        answer: 'Hosting needs an organiser account. Message us on WhatsApp or '
            'email us with your name, club or venue, and city, and we will '
            'enable it. You can then create the tournament, take registrations '
            'and payments online, generate draws, and score matches live.',
        keywords: ['organiser', 'organizer', 'create tournament', 'host access'],
      ),
      HelpFaq(
        id: 'host-withdrawals',
        question: 'As an organiser, how do I handle withdrawals and refunds?',
        answer: 'Open your tournament’s Manage page and go to Withdrawals. For '
            'each request, tap Accept to approve the refund or Reject to '
            'decline it. The player is told your decision by email and '
            'WhatsApp. Pay approved refunds back to the player yourself.',
        keywords: ['accept', 'reject', 'organiser refund', 'withdrawals desk'],
      ),
    ],
  ),
];

Iterable<HelpFaq> get allHelpFaqs =>
    helpSections.expand((section) => section.faqs);

HelpFaq? helpFaqById(String id) {
  for (final faq in allHelpFaqs) {
    if (faq.id == id) return faq;
  }
  return null;
}

const _stopWords = {
  'a', 'an', 'the', 'i', 'my', 'me', 'is', 'are', 'am', 'do', 'does', 'can',
  'how', 'what', 'when', 'why', 'will', 'to', 'for', 'of', 'in', 'on', 'it',
  'and', 'or', 'if', 'get', 'be', 'was', 'with', 'this', 'that', 'there',
  'you', 'your', 'from', 'at', 'have', 'has', 'should', 'please',
};

List<String> _tokens(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9.%₹ ]+'), ' ')
    .split(RegExp(r'\s+'))
    .where((t) => t.isNotEmpty && !_stopWords.contains(t))
    .toList();

/// Crude stem so "refunds", "refunded" and "withdrawing" match their roots.
String _stem(String word) {
  for (final suffix in const ['ing', 'ed', 'es', 's']) {
    if (word.length > suffix.length + 3 && word.endsWith(suffix)) {
      return word.substring(0, word.length - suffix.length);
    }
  }
  return word;
}

/// Ranks FAQs for [query]: question and keyword hits weigh more than answer
/// hits, and whole-phrase keyword matches weigh most. Ties keep page order.
/// Returns best first.
List<HelpFaq> searchHelp(String query, {int limit = 5}) {
  final q = query.trim().toLowerCase();
  final words = _tokens(q).map(_stem).toSet();
  if (words.isEmpty) return const [];

  final scored = <({HelpFaq faq, double score, int order})>[];
  var order = 0;
  for (final faq in allHelpFaqs) {
    order++;
    final question = _tokens(faq.question).map(_stem).toSet();
    final answer = _tokens(faq.answer).map(_stem).toSet();
    final keywordWords =
        faq.keywords.expand(_tokens).map(_stem).toSet();
    var score = 0.0;
    for (final w in words) {
      if (question.contains(w)) score += 3;
      if (keywordWords.contains(w)) score += 2.5;
      if (answer.contains(w)) score += 1;
    }
    for (final phrase in faq.keywords) {
      if (phrase.contains(' ') && q.contains(phrase)) score += 4;
    }
    if (score > 0) scored.add((faq: faq, score: score, order: order));
  }
  scored.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    return byScore != 0 ? byScore : a.order.compareTo(b.order);
  });
  return [for (final s in scored.take(limit)) s.faq];
}
