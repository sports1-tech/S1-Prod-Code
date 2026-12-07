import 'dart:async';

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../services/analytics_service.dart';
import '../theme/app_theme.dart';
import '../utils/help_center_content.dart';
import '../utils/open_url.dart';
import '../widgets/app_shell.dart';

/// Black-and-white palette for the Help Center.
abstract final class _Mono {
  static Color get bg => AppColors.pick(Colors.white, const Color(0xFF0A0A0A));
  static Color get ink => AppColors.pick(const Color(0xFF0A0A0A), Colors.white);
  static Color get onInk =>
      AppColors.pick(Colors.white, const Color(0xFF0A0A0A));
  static Color get muted =>
      AppColors.pick(const Color(0xFF6B6B6B), const Color(0xFFA3A3A3));
  static Color get line =>
      AppColors.pick(const Color(0xFFE8E8E8), const Color(0xFF262626));
  static Color get field =>
      AppColors.pick(const Color(0xFFF6F6F6), const Color(0xFF161616));
}

/// Help Center: instant answers from the FAQ, common questions, and the full
/// FAQ (refunds, cancellation, withdrawal, payments, registering, hosting).
class SupportPage extends StatefulWidget {
  final String? initialQuery;

  const SupportPage({super.key, this.initialQuery});

  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _open = <String>{};
  final _faqKeys = <String, GlobalKey>{
    for (final faq in allHelpFaqs) faq.id: GlobalKey(),
  };

  @override
  void initState() {
    super.initState();
    final q = widget.initialQuery?.trim() ?? '';
    if (q.isNotEmpty) _search.text = q;
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  String get _query => _search.text.trim();

  void _ask(String query) {
    _search.text = query;
    _search.selection = TextSelection.collapsed(offset: query.length);
    setState(() {});
    _logSearch();
  }

  void _logSearch() {
    if (_query.isEmpty) return;
    final results = searchHelp(_query);
    unawaited(AnalyticsService.instance.logEvent('support_search', {
      'result_count': results.length,
      if (results.isNotEmpty) 'top_faq': results.first.id,
    }));
  }

  void _toggle(String id) {
    setState(() {
      if (!_open.remove(id)) {
        _open.add(id);
        unawaited(AnalyticsService.instance
            .logEvent('support_faq_open', {'faq_id': id}));
      }
    });
  }

  /// Opens [id] in the FAQ list below and scrolls to it.
  void _jumpTo(String id) {
    setState(() => _open.add(id));
    unawaited(
        AnalyticsService.instance.logEvent('support_faq_open', {'faq_id': id}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _faqKeys[id]?.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        alignment: 0.12,
      );
    });
  }

  String _whatsAppLink([String? question]) {
    final text = (question == null || question.isEmpty)
        ? 'Hi sports1, I need help with '
        : 'Hi sports1, I need help: $question';
    return '${AppConfig.whatsAppUrl}?text=${Uri.encodeComponent(text)}';
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    return AppScaffold(
      body: ColoredBox(
        color: _Mono.bg,
        child: PageWidth(
          maxWidth: 920,
          padding: EdgeInsets.fromLTRB(20, wide ? 72 : 40, 20, 56),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _hero(wide),
              if (_query.isNotEmpty) ...[
                const SizedBox(height: 28),
                _answers(),
              ],
              SizedBox(height: wide ? 64 : 44),
              _startHere(wide),
              for (final section in helpSections) ...[
                SizedBox(height: wide ? 64 : 48),
                _section(section, wide),
              ],
              SizedBox(height: wide ? 72 : 52),
              _contact(wide),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hero(bool wide) {
    return Column(
      children: [
        Text(
          'HELP CENTER',
          style: TextStyle(
            color: _Mono.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 2.4,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'How can we help?',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _Mono.ink,
            fontSize: wide ? 52 : 34,
            fontWeight: FontWeight.w700,
            height: 1.05,
            letterSpacing: wide ? -1.6 : -0.8,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Search our answers, start with the basics, or ask us a question.',
          textAlign: TextAlign.center,
          style: TextStyle(color: _Mono.muted, fontSize: 15, height: 1.5),
        ),
        const SizedBox(height: 32),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: TextField(
            controller: _search,
            focusNode: _searchFocus,
            textInputAction: TextInputAction.search,
            cursorColor: _Mono.ink,
            style: TextStyle(color: _Mono.ink, fontSize: 15),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _logSearch(),
            decoration: InputDecoration(
              hintText: 'Ask or search anything… e.g. “refund after withdrawing”',
              hintStyle: TextStyle(color: _Mono.muted, fontSize: 14.5),
              prefixIcon: Icon(Icons.search, color: _Mono.ink, size: 20),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear',
                      icon: Icon(Icons.close, size: 18, color: _Mono.muted),
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      },
                    ),
              filled: true,
              fillColor: _Mono.field,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide(color: _Mono.field),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide(color: _Mono.ink, width: 1.2),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Text(
                'Common questions',
                style: TextStyle(color: _Mono.muted, fontSize: 13),
              ),
            ),
            for (final chip in helpCommonQuestions)
              _Pill(label: chip.label, onTap: () => _ask(chip.query)),
          ],
        ),
      ],
    );
  }

  Widget _answers() {
    final results = searchHelp(_query);
    if (results.isEmpty) {
      return _outlinedCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'We don’t have an answer for that yet',
              style: TextStyle(
                color: _Mono.ink,
                fontWeight: FontWeight.w700,
                fontSize: 17,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Send us your question and the team will reply on WhatsApp.',
              style: TextStyle(color: _Mono.muted, height: 1.5),
            ),
            const SizedBox(height: 18),
            _contactButtons(question: _query),
          ],
        ),
      );
    }
    final best = results.first;
    final related = results.skip(1).take(3).toList();
    return _outlinedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _kicker('BEST ANSWER'),
          const SizedBox(height: 12),
          Text(
            best.question,
            style: TextStyle(
              color: _Mono.ink,
              fontWeight: FontWeight.w700,
              fontSize: 19,
              height: 1.3,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            best.answer,
            style: TextStyle(color: _Mono.muted, fontSize: 15, height: 1.6),
          ),
          if (related.isNotEmpty) ...[
            const SizedBox(height: 22),
            _kicker('RELATED'),
            const SizedBox(height: 6),
            for (final faq in related)
              InkWell(
                onTap: () => _jumpTo(faq.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          faq.question,
                          style: TextStyle(
                            color: _Mono.ink,
                            fontWeight: FontWeight.w500,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                      Icon(Icons.arrow_outward, size: 16, color: _Mono.ink),
                    ],
                  ),
                ),
              ),
          ],
          const SizedBox(height: 16),
          Divider(color: _Mono.line, height: 1),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Didn’t answer your question?',
                style: TextStyle(color: _Mono.muted, fontSize: 13.5),
              ),
              TextButton(
                onPressed: () => openUrl(_whatsAppLink(_query)),
                style: TextButton.styleFrom(
                  foregroundColor: _Mono.ink,
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                  ),
                ),
                child: const Text('Ask us on WhatsApp'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _startHere(bool wide) {
    final items = [
      for (var i = 0; i < helpStartHere.length; i++)
        _startItem(i + 1, helpStartHere[i]),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('New to sports1? Start here', trailing: 'For everyone'),
        const SizedBox(height: 8),
        if (wide)
          for (var i = 0; i < items.length; i += 2)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: items[i]),
                const SizedBox(width: 40),
                Expanded(
                  child: i + 1 < items.length
                      ? items[i + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            )
        else
          ...items,
      ],
    );
  }

  Widget _startItem(
    int number,
    ({String title, String subtitle, String faqId}) item,
  ) {
    return InkWell(
      onTap: () => _jumpTo(item.faqId),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: _Mono.line)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 36,
              child: Text(
                number.toString().padLeft(2, '0'),
                style: TextStyle(
                  color: _Mono.muted,
                  fontSize: 12.5,
                  height: 1.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(
                      color: _Mono.ink,
                      fontWeight: FontWeight.w600,
                      fontSize: 15.5,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    item.subtitle,
                    style: TextStyle(
                      color: _Mono.muted,
                      fontSize: 13.5,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(Icons.arrow_forward, size: 16, color: _Mono.ink),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(HelpSection section, bool wide) {
    final faqs = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(color: _Mono.ink, height: 1, thickness: 1),
        for (final faq in section.faqs) _faqTile(faq),
      ],
    );
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          section.title,
          style: TextStyle(
            color: _Mono.ink,
            fontSize: wide ? 24 : 22,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          section.subtitle,
          style: TextStyle(color: _Mono.muted, fontSize: 13.5, height: 1.45),
        ),
      ],
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [header, const SizedBox(height: 16), faqs],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 260, child: header),
        const SizedBox(width: 48),
        Expanded(child: faqs),
      ],
    );
  }

  Widget _faqTile(HelpFaq faq) {
    final open = _open.contains(faq.id);
    return Container(
      key: _faqKeys[faq.id],
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: _Mono.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => _toggle(faq.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      faq.question,
                      style: TextStyle(
                        color: _Mono.ink,
                        fontWeight: open ? FontWeight.w700 : FontWeight.w500,
                        fontSize: 15.5,
                        height: 1.35,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  AnimatedRotation(
                    turns: open ? 0.125 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(Icons.add, size: 20, color: _Mono.ink),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: open
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 20, right: 36),
                    child: Text(
                      faq.answer,
                      style: TextStyle(
                        color: _Mono.muted,
                        fontSize: 14.5,
                        height: 1.65,
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _contact(bool wide) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Still need help?',
          style: TextStyle(
            color: _Mono.onInk,
            fontWeight: FontWeight.w700,
            fontSize: wide ? 28 : 24,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Message the sports1 team on WhatsApp or email us. Include the '
          'tournament name and your registered phone number so we can find '
          'your entry quickly.',
          style: TextStyle(
            color: _Mono.onInk.withValues(alpha: 0.7),
            height: 1.55,
            fontSize: 14.5,
          ),
        ),
      ],
    );
    return Container(
      padding: EdgeInsets.all(wide ? 40 : 26),
      decoration: BoxDecoration(
        color: _Mono.ink,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          text,
          const SizedBox(height: 24),
          _contactButtons(inverted: true),
        ],
      ),
    );
  }

  /// WhatsApp + email buttons. [inverted] is for use on the black contact card.
  Widget _contactButtons({String? question, bool inverted = false}) {
    final fill = inverted ? _Mono.onInk : _Mono.ink;
    final onFill = inverted ? _Mono.ink : _Mono.onInk;
    const shape = StadiumBorder();
    const padding = EdgeInsets.symmetric(horizontal: 20, vertical: 16);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        FilledButton.icon(
          onPressed: () => openUrl(_whatsAppLink(question)),
          style: FilledButton.styleFrom(
            backgroundColor: fill,
            foregroundColor: onFill,
            shape: shape,
            padding: padding,
          ),
          icon: const Icon(Icons.chat_bubble_outline, size: 18),
          label: const Text('WhatsApp +91 79778 69282'),
        ),
        OutlinedButton.icon(
          onPressed: () => openUrl('mailto:${AppConfig.organizerContactEmail}'),
          style: OutlinedButton.styleFrom(
            foregroundColor: fill,
            side: BorderSide(color: fill.withValues(alpha: 0.35)),
            shape: shape,
            padding: padding,
          ),
          icon: const Icon(Icons.mail_outline, size: 18),
          label: Text(AppConfig.organizerContactEmail),
        ),
      ],
    );
  }

  Widget _heading(String title, {String? trailing}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: _Mono.ink,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
            ),
          ),
        ),
        if (trailing != null)
          Text(trailing, style: TextStyle(color: _Mono.muted, fontSize: 12.5)),
      ],
    );
  }

  Widget _kicker(String text) {
    return Text(
      text,
      style: TextStyle(
        color: _Mono.muted,
        fontWeight: FontWeight.w600,
        fontSize: 11,
        letterSpacing: 1.8,
      ),
    );
  }

  Widget _outlinedCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: _Mono.bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _Mono.ink, width: 1.2),
      ),
      child: child,
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _Pill({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      shape: StadiumBorder(side: BorderSide(color: _Mono.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              color: _Mono.ink,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
