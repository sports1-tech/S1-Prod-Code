import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Opens the organizer first-round bracket editor. Returns `true` if applied.
Future<bool> openBracketEditor(
  BuildContext context, {
  required String tournamentId,
  required LeaderboardCategory category,
}) async {
  final block = AppState.instance.knockoutBracketEditBlockReason(
    tournamentId,
    category,
  );
  if (block != null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(block)),
      );
    }
    return false;
  }

  final applied = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => BracketEditorPage(
        tournamentId: tournamentId,
        category: category,
      ),
    ),
  );
  return applied == true;
}

/// Drag or tap-to-swap first-round draw positions, then apply.
class BracketEditorPage extends StatefulWidget {
  final String tournamentId;
  final LeaderboardCategory category;

  const BracketEditorPage({
    super.key,
    required this.tournamentId,
    required this.category,
  });

  @override
  State<BracketEditorPage> createState() => _BracketEditorPageState();
}

class _BracketEditorPageState extends State<BracketEditorPage> {
  late List<String> _slots;
  late List<String> _original;
  int? _selected;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final slots = AppState.instance.knockoutFirstRoundSlots(
          widget.tournamentId,
          widget.category,
        ) ??
        const <String>[];
    _slots = List<String>.from(slots);
    _original = List<String>.from(slots);
  }

  bool get _dirty {
    if (_slots.length != _original.length) return true;
    for (var i = 0; i < _slots.length; i++) {
      if (_slots[i] != _original[i]) return true;
    }
    return false;
  }

  void _onTapSlot(int index) {
    final selected = _selected;
    if (selected == null) {
      setState(() => _selected = index);
      return;
    }
    if (selected == index) {
      setState(() => _selected = null);
      return;
    }
    setState(() {
      final tmp = _slots[selected];
      _slots[selected] = _slots[index];
      _slots[index] = tmp;
      _selected = null;
    });
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final item = _slots.removeAt(oldIndex);
      _slots.insert(newIndex, item);
      _selected = null;
    });
  }

  Future<void> _apply() async {
    if (_saving) return;
    setState(() => _saving = true);
    final err = AppState.instance.applyKnockoutFirstRoundSlots(
      tournamentId: widget.tournamentId,
      category: widget.category,
      slots: _slots,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Bracket updated')),
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final tournament = AppState.instance.tournamentById(widget.tournamentId);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Edit bracket',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            Text(
              [
                if (tournament != null) tournament.name,
                widget.category.label,
              ].join(' · '),
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12,
                color: Colors.white70,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
            child: const Text('Cancel', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              'Drag the handle to reorder, or tap two names to swap. '
              'Position 1 is the top of the draw; Apply fix saves the new pairings.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (_selected != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Selected position ${_selected! + 1} — tap another to swap',
                style: TextStyle(
                  color: AppColors.courtDark,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
          Expanded(
            child: _slots.isEmpty
                ? const Center(child: Text('No draw slots to edit'))
                : ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                    buildDefaultDragHandles: false,
                    itemCount: _slots.length,
                    onReorder: _onReorder,
                    itemBuilder: (context, index) {
                      final name = _slots[index];
                      final selected = _selected == index;
                      final matchNo = (index ~/ 2) + 1;
                      final side = index.isEven ? 'A' : 'B';
                      return Material(
                        key: ValueKey('slot-$index-${name.hashCode}'),
                        color: Colors.transparent,
                        child: Padding(
                          padding: EdgeInsets.only(
                            bottom: index.isOdd ? 12 : 6,
                          ),
                          child: InkWell(
                            onTap: () => _onTapSlot(index),
                            borderRadius: BorderRadius.circular(12),
                            child: Ink(
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: selected
                                      ? AppColors.court
                                      : AppColors.divider,
                                  width: selected ? 2 : 1,
                                ),
                              ),
                              child: ListTile(
                                leading: CircleAvatar(
                                  radius: 16,
                                  backgroundColor: selected
                                      ? AppColors.court.withValues(alpha: 0.15)
                                      : AppColors.surfaceMuted,
                                  child: Text(
                                    '${index + 1}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                      color: selected
                                          ? AppColors.courtDark
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                subtitle: Text(
                                  index.isEven
                                      ? 'Match $matchNo · Side $side · plays position ${index + 2}'
                                      : 'Match $matchNo · Side $side · plays position $index',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                trailing: ReorderableDragStartListener(
                                  index: index,
                                  child: const Padding(
                                    padding: EdgeInsets.all(8),
                                    child: Icon(Icons.drag_handle),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).maybePop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _saving || !_dirty ? null : _apply,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check, size: 18),
                      label: Text(_saving ? 'Saving…' : 'Apply fix'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
