import 'dart:async';

import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../services/live_backend.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Opens the player ↔ organiser thread for one registration.
Future<void> showHostChat(
  BuildContext context, {
  required Tournament tournament,
  required String playerId,
  required String playerName,
  required bool asOrganizer,
}) {
  final user = AppState.instance.currentUser;
  if (user == null || playerId.isEmpty) return Future.value();
  return showDialog<void>(
    context: context,
    builder: (ctx) {
      final height = MediaQuery.sizeOf(ctx).height;
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: SizedBox(
          width: 480,
          height: height < 720 ? height - 48 : 640,
          child: _HostChatView(
            tournament: tournament,
            playerId: playerId,
            playerName: playerName,
            asOrganizer: asOrganizer,
            authorId: user.id,
            authorName: user.name,
          ),
        ),
      );
    },
  );
}

/// Booking-row action. Shown only after the signed-in player has registered.
class MessageOrganiserButton extends StatefulWidget {
  final Tournament tournament;

  const MessageOrganiserButton({super.key, required this.tournament});

  @override
  State<MessageOrganiserButton> createState() => _MessageOrganiserButtonState();
}

class _MessageOrganiserButtonState extends State<MessageOrganiserButton> {
  Stream<bool>? _unread;

  @override
  void initState() {
    super.initState();
    final user = AppState.instance.currentUser;
    if (user == null) return;
    _unread = LiveBackend.instance.watchHostUnreadForPlayer(
      tournamentId: widget.tournament.id,
      playerId: user.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = AppState.instance.currentUser;
    if (user == null || user.id == widget.tournament.organizerId) {
      return const SizedBox.shrink();
    }
    if (!AppState.instance.isRegistered(widget.tournament.id, user.id)) {
      return const SizedBox.shrink();
    }
    return StreamBuilder<bool>(
      stream: _unread,
      builder: (context, snap) {
        final unread = snap.data == true;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextButton.icon(
              onPressed: () => showHostChat(
                context,
                tournament: widget.tournament,
                playerId: user.id,
                playerName: user.name,
                asOrganizer: false,
              ),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.courtDark,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
              ),
              icon: Icon(
                unread
                    ? Icons.mark_chat_unread_outlined
                    : Icons.chat_bubble_outline,
                size: 18,
              ),
              label: Text(
                  unread ? 'New reply from organiser' : 'Message organiser'),
            ),
            Text(
              'The organiser replies when they are available.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
        );
      },
    );
  }
}

/// Inbox inside Manage. Lists every player who has written about this event.
class OrganizerInboxPanel extends StatefulWidget {
  final Tournament tournament;
  final String organizerId;

  const OrganizerInboxPanel({
    super.key,
    required this.tournament,
    required this.organizerId,
  });

  @override
  State<OrganizerInboxPanel> createState() => _OrganizerInboxPanelState();
}

class _OrganizerInboxPanelState extends State<OrganizerInboxPanel> {
  late final Stream<List<HostThreadSummary>> _threads;

  @override
  void initState() {
    super.initState();
    _threads = LiveBackend.instance.watchOrganizerInbox(
      organizerId: widget.organizerId,
      tournamentId: widget.tournament.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<HostThreadSummary>>(
      stream: _threads,
      builder: (context, snap) {
        if (snap.hasError) {
          return Text(
            'The inbox could not be opened. Refresh and try again.',
            style: TextStyle(color: AppColors.textSecondary),
          );
        }
        final threads = snap.data ?? const <HostThreadSummary>[];
        if (snap.connectionState == ConnectionState.waiting &&
            threads.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        if (threads.isEmpty) {
          return Text(
            'No messages yet. After a player registers, they can message you '
            'from their booking on sports1. You reply when you are available, '
            'and we email you when something is waiting.',
            style: TextStyle(color: AppColors.textSecondary, height: 1.4),
          );
        }
        return Column(
          children: [
            for (var i = 0; i < threads.length; i++) ...[
              _InboxTile(
                thread: threads[i],
                onTap: () => showHostChat(
                  context,
                  tournament: widget.tournament,
                  playerId: threads[i].playerId,
                  playerName: threads[i].playerName,
                  asOrganizer: true,
                ),
              ),
              if (i != threads.length - 1) const Divider(height: 1),
            ],
          ],
        );
      },
    );
  }
}

class _InboxTile extends StatelessWidget {
  final HostThreadSummary thread;
  final VoidCallback onTap;

  const _InboxTile({required this.thread, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final when = thread.lastAt > 0
        ? Fmt.dateTime(DateTime.fromMillisecondsSinceEpoch(thread.lastAt))
        : '';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: thread.unread
                    ? AppColors.court.withValues(alpha: 0.14)
                    : AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                thread.unread
                    ? Icons.mark_chat_unread_outlined
                    : Icons.chat_bubble_outline,
                color: thread.unread ? AppColors.courtDark : AppColors.textPrimary,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    thread.playerName,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    thread.lastBody,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (when.isNotEmpty)
                  Text(
                    when,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                if (thread.unread) ...[
                  const SizedBox(height: 4),
                  Text(
                    'New',
                    style: TextStyle(
                      color: AppColors.courtDark,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HostChatView extends StatefulWidget {
  final Tournament tournament;
  final String playerId;
  final String playerName;
  final bool asOrganizer;
  final String authorId;
  final String authorName;

  const _HostChatView({
    required this.tournament,
    required this.playerId,
    required this.playerName,
    required this.asOrganizer,
    required this.authorId,
    required this.authorName,
  });

  @override
  State<_HostChatView> createState() => _HostChatViewState();
}

class _HostChatViewState extends State<_HostChatView> {
  final _body = TextEditingController();
  StreamSubscription<List<HostChatMessage>>? _sub;
  List<HostChatMessage> _messages = const [];
  var _waiting = true;
  var _sending = false;
  var _marked = false;

  @override
  void initState() {
    super.initState();
    _sub = LiveBackend.instance
        .watchHostMessages(
      tournamentId: widget.tournament.id,
      playerId: widget.playerId,
    )
        .listen((messages) {
      if (!mounted) return;
      setState(() {
        _messages = messages;
        _waiting = false;
      });
      if (!_marked && messages.isNotEmpty) {
        _marked = true;
        LiveBackend.instance.markHostRead(
          tournamentId: widget.tournament.id,
          playerId: widget.playerId,
          organizerId: widget.tournament.organizerId,
          asOrganizer: widget.asOrganizer,
        );
      }
    }, onError: (Object e) {
      debugPrint('sports1 host chat: $e');
      if (!mounted) return;
      setState(() => _waiting = false);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _body.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final error = await LiveBackend.instance.sendHostMessage(
      tournamentId: widget.tournament.id,
      playerId: widget.playerId,
      organizerId: widget.tournament.organizerId,
      playerName: widget.playerName,
      tournamentName: widget.tournament.name,
      authorId: widget.authorId,
      authorName: widget.authorName,
      from: widget.asOrganizer ? 'organizer' : 'player',
      body: text,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    _body.clear();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.asOrganizer ? widget.playerName : 'Message organiser';
    final subtitle = widget.asOrganizer
        ? widget.tournament.name
        : widget.tournament.organizerName.trim().isEmpty
            ? widget.tournament.name
            : widget.tournament.organizerName;
    final note = widget.asOrganizer
        ? 'Reply when you are available. The player reads this on sports1.'
        : 'The organiser replies when they are available. This conversation stays on sports1.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.court.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              note,
              style: TextStyle(
                color: AppColors.courtDark,
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _waiting
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : _messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          widget.asOrganizer
                              ? 'This player has not sent a message yet.'
                              : 'Ask about the venue, your category, or anything else about this tournament.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      itemCount: _messages.length,
                      itemBuilder: (context, index) {
                        final message = _messages[_messages.length - 1 - index];
                        final mine = widget.asOrganizer
                            ? !message.isPlayer
                            : message.isPlayer;
                        return _Bubble(message: message, mine: mine);
                      },
                    ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _body,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 1000,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(
                    hintText: 'Write a message',
                    counterText: '',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Send',
                onPressed: _sending ? null : _send,
                color: AppColors.court,
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  final HostChatMessage message;
  final bool mine;

  const _Bubble({required this.message, required this.mine});

  @override
  Widget build(BuildContext context) {
    final when = message.at > 0
        ? Fmt.dateTime(DateTime.fromMillisecondsSinceEpoch(message.at))
        : '';
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 340),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(
          color: mine ? AppColors.court : AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message.body,
              style: TextStyle(
                color: mine ? Colors.white : AppColors.textPrimary,
                height: 1.35,
              ),
            ),
            if (when.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                when,
                style: TextStyle(
                  color: mine ? Colors.white70 : AppColors.textSecondary,
                  fontSize: 10.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
