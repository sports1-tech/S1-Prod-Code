import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';

/// Collapsible in-match controls on the umpire scoreboard.
/// Shuttle changes follow BWF Law 13.4.
class UmpireActionsPanel extends StatefulWidget {
  final LiveMatch match;
  final bool canAct;
  final bool canAwardWalkover;
  final VoidCallback onInjury;

  const UmpireActionsPanel({
    super.key,
    required this.match,
    required this.canAct,
    this.canAwardWalkover = false,
    required this.onInjury,
  });

  @override
  State<UmpireActionsPanel> createState() => _UmpireActionsPanelState();
}

class _UmpireActionsPanelState extends State<UmpireActionsPanel> {
  bool _open = false;

  LiveMatch get m => widget.match;

  int get _rallies => m.pointLog.length;

  @override
  Widget build(BuildContext context) {
    final tube = '${m.tubeNumber}/${m.tubesPerBox}';
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF12161C),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
              child: Row(
                children: [
                  const Icon(Icons.sports, color: Color(0xFF38BDF8), size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Umpire Actions',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Shuttle #${m.shuttleNumber}  ·  Tube $tube',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _open ? Icons.expand_less : Icons.expand_more,
                    color: Colors.white54,
                  ),
                ],
              ),
            ),
          ),
          if (_open) ...[
            const Divider(height: 1, color: Colors.white12),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
              child: Column(
                children: [
                  const Row(
                    children: [
                      Expanded(
                        child: Text(
                          'OFFICIAL IN-MATCH CONTROLS',
                          style: TextStyle(
                            color: Colors.white54,
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      Text(
                        'RULE 13.4 BWF',
                        style: TextStyle(
                          color: Color(0xFF4ADE80),
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _ActionTile(
                    icon: Icons.sports_tennis,
                    iconColor: const Color(0xFF38BDF8),
                    title: 'Change Shuttle',
                    subtitle:
                        'Current: Shuttle #${m.shuttleNumber} ($_rallies rallies logged)',
                    button: '+1 SHUTTLE',
                    buttonColor: const Color(0xFF0EA5E9),
                    enabled: widget.canAct,
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      AppState.instance.changeShuttle(m.id);
                    },
                  ),
                  const SizedBox(height: 8),
                  _ActionTile(
                    icon: Icons.inventory_2_outlined,
                    iconColor: const Color(0xFF4ADE80),
                    title: 'New Tube',
                    subtitle:
                        '${m.shuttleModel}  ·  Speed ${m.shuttleSpeed} (Tube $tube)',
                    button: 'LOG TUBE',
                    buttonColor: const Color(0xFF22C55E),
                    enabled: widget.canAct,
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      AppState.instance.logShuttleTube(m.id);
                    },
                    onSubtitleTap:
                        widget.canAct ? () => _editShuttle(context) : null,
                  ),
                  const SizedBox(height: 8),
                  _ActionTile(
                    icon: Icons.help_outline,
                    iconColor: const Color(0xFFF9A8D4),
                    title: 'Help / Summon Referee',
                    subtitle: m.refereeAssist.isEmpty
                        ? 'Court query, line dispute & instant review'
                        : 'Called: ${m.refereeAssist}',
                    button: 'ASSIST',
                    buttonColor: const Color(0xFF9F1239),
                    enabled: widget.canAct,
                    onPressed: () => _summonReferee(context),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _MiniAction(
                          icon: Icons.medical_services_outlined,
                          label: 'Injury (2m)',
                          color: const Color(0xFFFDA4AF),
                          enabled: widget.canAct,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            widget.onInjury();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MiniAction(
                          icon: Icons.style_outlined,
                          label: m.sanctionCount == 0
                              ? 'Sanction'
                              : 'Sanction (${m.sanctionCount})',
                          color: const Color(0xFF7DD3FC),
                          enabled: widget.canAct,
                          onTap: () => _sanction(context),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MiniAction(
                          icon: m.playSuspended
                              ? Icons.play_circle_outline
                              : Icons.pause_circle_outline,
                          label: m.playSuspended ? 'Resume' : 'Suspend',
                          color: const Color(0xFFFDA4AF),
                          enabled: widget.canAct || m.playSuspended,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            AppState.instance.setPlaySuspended(
                              m.id,
                              suspended: !m.playSuspended,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _ActionTile(
                    icon: Icons.flag,
                    iconColor: const Color(0xFFFBBF24),
                    title: 'Walkover',
                    subtitle:
                        'Award the match to one side. Spectators see the call.',
                    button: 'WALKOVER',
                    buttonColor: const Color(0xFFD97706),
                    enabled: widget.canAwardWalkover &&
                        m.status != LiveMatchStatus.finished,
                    onPressed: () => _walkover(context),
                  ),
                  if (m.lastSanction.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      m.lastSanction,
                      style:
                          const TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _editShuttle(BuildContext context) async {
    final model = TextEditingController(text: m.shuttleModel);
    final speed = TextEditingController(text: '${m.shuttleSpeed}');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Shuttle in use'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: model,
              decoration: const InputDecoration(labelText: 'Model'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: speed,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Speed (70–82)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) {
      AppState.instance.setShuttleSpec(
        m.id,
        model: model.text,
        speed: int.tryParse(speed.text) ?? m.shuttleSpeed,
      );
    }
    model.dispose();
    speed.dispose();
  }

  Future<void> _summonReferee(BuildContext context) async {
    const reasons = ['Court query', 'Line dispute', 'Instant review'];
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Summon referee'),
        children: [
          for (final reason in reasons)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, reason),
              child: Text(reason),
            ),
        ],
      ),
    );
    if (reason == null || !context.mounted) return;
    HapticFeedback.mediumImpact();
    AppState.instance.summonReferee(m.id, reason);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Referee called — $reason'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _sanction(BuildContext context) async {
    var side = m.teamA;
    var kind = 'Warning';
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Sanction'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: side,
                decoration: const InputDecoration(labelText: 'Player / side'),
                items: [
                  DropdownMenuItem(value: m.teamA, child: Text(m.teamA)),
                  DropdownMenuItem(value: m.teamB, child: Text(m.teamB)),
                ],
                onChanged: (v) {
                  if (v != null) setLocal(() => side = v);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: kind,
                decoration: const InputDecoration(labelText: 'Call'),
                items: const [
                  DropdownMenuItem(value: 'Warning', child: Text('Warning')),
                  DropdownMenuItem(value: 'Fault', child: Text('Fault')),
                  DropdownMenuItem(
                    value: 'Misconduct',
                    child: Text('Misconduct'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setLocal(() => kind = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Record'),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    HapticFeedback.mediumImpact();
    AppState.instance.recordSanction(m.id, side: side, kind: kind);
  }

  Future<void> _walkover(BuildContext context) async {
    final winner = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Award walkover'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Who wins the match by walkover? This ends the match and '
              'updates the draw.',
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'a'),
              child: Text(m.teamA),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'b'),
              child: Text(m.teamB),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (winner == null || !context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm walkover'),
        content: Text(
          'Award the match to ${winner == 'a' ? m.teamA : m.teamB}? '
          'This cannot be undone from the scoreboard.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Award walkover'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    HapticFeedback.heavyImpact();
    AppState.instance.awardWalkover(m.id, winnerIsA: winner == 'a');
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Walkover awarded to ${winner == 'a' ? m.teamA : m.teamB}',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final String button;
  final Color buttonColor;
  final bool enabled;
  final VoidCallback onPressed;
  final VoidCallback? onSubtitleTap;

  const _ActionTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.button,
    required this.buttonColor,
    required this.enabled,
    required this.onPressed,
    this.onSubtitleTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0C1016),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              onTap: onSubtitleTap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 11,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: enabled ? onPressed : null,
            style: TextButton.styleFrom(
              foregroundColor: buttonColor,
              backgroundColor: buttonColor.withValues(alpha: 0.14),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 10,
                letterSpacing: 0.3,
              ),
            ),
            child: Text(button),
          ),
        ],
      ),
    );
  }
}

class _MiniAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool enabled;
  final VoidCallback onTap;

  const _MiniAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF0C1016),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          child: Column(
            children: [
              Icon(icon, color: enabled ? color : Colors.white24, size: 22),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(
                  color: enabled ? Colors.white70 : Colors.white24,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
