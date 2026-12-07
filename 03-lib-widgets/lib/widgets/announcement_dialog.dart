import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../services/live_backend.dart';
import '../theme/app_theme.dart';

/// Organizer → all registered players. The email itself is sent by the
/// `emailAnnouncement` Cloud Function once the announcement is written.
Future<void> showAnnouncementDialog(
  BuildContext context, {
  required Tournament tournament,
  required String authorId,
  required int recipientCount,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _AnnouncementDialog(
      tournament: tournament,
      authorId: authorId,
      recipientCount: recipientCount,
    ),
  );
}

class _AnnouncementDialog extends StatefulWidget {
  final Tournament tournament;
  final String authorId;
  final int recipientCount;

  const _AnnouncementDialog({
    required this.tournament,
    required this.authorId,
    required this.recipientCount,
  });

  @override
  State<_AnnouncementDialog> createState() => _AnnouncementDialogState();
}

class _AnnouncementDialogState extends State<_AnnouncementDialog> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _body.text.trim();
    if (body.isEmpty) {
      setState(() => _error = 'Write a message for your players.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final error = await LiveBackend.instance.postAnnouncement(
      tournamentId: widget.tournament.id,
      authorId: widget.authorId,
      title: _title.text.trim().isEmpty
          ? 'Update from the organizer'
          : _title.text.trim(),
      body: body,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _sending = false;
        _error = error;
      });
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Announcement sent — emailing ${widget.recipientCount} registered '
          'player${widget.recipientCount == 1 ? '' : 's'}.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.recipientCount;
    return AlertDialog(
      title: const Text('Message all players'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              count == 0
                  ? 'No confirmed players yet — nobody will receive this email.'
                  : 'Emailed to $count confirmed player${count == 1 ? '' : 's'} '
                      '(and doubles partners with an email).',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              maxLength: 120,
              enabled: !_sending,
              decoration: const InputDecoration(
                labelText: 'Subject',
                hintText: 'e.g. Reporting time moved to 8:30 AM',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _body,
              maxLength: 2000,
              minLines: 4,
              maxLines: 8,
              enabled: !_sending,
              decoration: const InputDecoration(
                labelText: 'Message',
                alignLabelWithHint: true,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppColors.red)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          onPressed: _sending || count == 0 ? null : _send,
          icon: _sending
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.send, size: 18),
          label: const Text('Send email'),
        ),
      ],
    );
  }
}
