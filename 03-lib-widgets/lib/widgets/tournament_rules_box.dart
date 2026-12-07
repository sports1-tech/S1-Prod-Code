import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/tournament_rules_text.dart';
import 'common.dart';
import 'keyboard_safe.dart';

/// Public / preview card for organizer rules and regulations.
class TournamentRulesCard extends StatelessWidget {
  final String rules;
  final String title;

  const TournamentRulesCard({
    super.key,
    required this.rules,
    this.title = 'Rules and regulations',
  });

  @override
  Widget build(BuildContext context) {
    final text = organiserRulesText(rules);
    if (text.isEmpty) return const SizedBox.shrink();

    return SoftCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.menu_book_outlined,
                  color: AppColors.navy, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.navyFill.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.navy.withValues(alpha: 0.12),
              ),
            ),
            child: Text(
              text,
              style: TextStyle(
                color: AppColors.textSecondary,
                height: 1.5,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Organizer editor so rules can be updated after the event is created.
class TournamentRulesEditor extends StatefulWidget {
  final Tournament tournament;

  const TournamentRulesEditor({super.key, required this.tournament});

  @override
  State<TournamentRulesEditor> createState() => _TournamentRulesEditorState();
}

class _TournamentRulesEditorState extends State<TournamentRulesEditor> {
  late final TextEditingController _rules;
  var _dirty = false;

  Tournament get t => widget.tournament;

  @override
  void initState() {
    super.initState();
    _rules = TextEditingController(text: organiserRulesText(t.rules));
    _rules.addListener(_markDirty);
  }

  @override
  void didUpdateWidget(covariant TournamentRulesEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    final cleaned = organiserRulesText(t.rules);
    if (!_dirty && _rules.text != cleaned) {
      _rules.text = cleaned;
    }
  }

  @override
  void dispose() {
    _rules.dispose();
    super.dispose();
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  void _save() {
    AppState.instance.updateTournamentRules(t.id, _rules.text);
    setState(() => _dirty = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Rules and regulations saved'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.menu_book_outlined,
                  color: AppColors.navy, size: 22),
              const SizedBox(width: 8),
              Text(
                'Rules and regulations',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Published on the tournament page so participants can read them '
            'before they register.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _rules,
            minLines: 5,
            maxLines: 12,
            textInputAction: TextInputAction.newline,
            onTap: () => scrollFocusedFieldIntoView(context),
            decoration: const InputDecoration(
              hintText:
                  'Eligibility, scoring, walkovers, code of conduct, prizes…',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: _dirty ? _save : null,
              child: const Text('Save rules'),
            ),
          ),
        ],
      ),
    );
  }
}
