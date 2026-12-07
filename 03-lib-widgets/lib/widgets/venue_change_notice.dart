import 'package:flutter/material.dart';

import '../models/tournament_models.dart';

/// Shown each time an affected tournament page opens.
class VenueChangeNotice extends StatefulWidget {
  final String tournamentId;
  final Widget child;

  const VenueChangeNotice({
    super.key,
    required this.tournamentId,
    required this.child,
  });

  @override
  State<VenueChangeNotice> createState() => _VenueChangeNoticeState();
}

class _VenueChangeNoticeState extends State<VenueChangeNotice> {
  @override
  void initState() {
    super.initState();
    if (!Tournament.registrationHoldIds.contains(widget.tournamentId)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => const _VenueChangeDialog(),
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _VenueChangeDialog extends StatelessWidget {
  const _VenueChangeDialog();

  static const _paragraphs = [
    'The venues and tournament dates for the current tournaments have been changed.',
    'For further clarification and updates, please keep checking the official Sports1 website.',
    "If you have already registered for a tournament, please don't worry. The Sports1 team will contact you shortly to provide further assistance.",
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 600;
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: wide ? 40 : 16,
        vertical: 24,
      ),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Important Notice',
                style: TextStyle(
                  color: Color(0xFF111111),
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 14),
              for (final paragraph in _paragraphs) ...[
                Text(
                  paragraph,
                  style: const TextStyle(
                    color: Color(0xFF1F2937),
                    fontSize: 15.5,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF111111),
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'OK',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
