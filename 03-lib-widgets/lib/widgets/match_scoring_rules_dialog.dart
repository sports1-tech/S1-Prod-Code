import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/tournament_models.dart';
import '../theme/app_theme.dart';
import 'keyboard_safe.dart';

class MatchScoringRules {
  final int bestOf;
  final int pointsToWin;
  final bool deuceEnabled;
  final int deuceCap;
  /// Who serves first in game 1.
  final bool serverSideA;
  final String? servingPlayerA;
  final String? receivingPlayerB;

  const MatchScoringRules({
    required this.bestOf,
    required this.pointsToWin,
    required this.deuceEnabled,
    required this.deuceCap,
    this.serverSideA = true,
    this.servingPlayerA,
    this.receivingPlayerB,
  });
}

/// Start-match sheet: scoring for this match sits above the keyboard.
Future<MatchScoringRules?> showMatchScoringStartDialog(
  BuildContext context, {
  LiveMatch? match,
  int initialBestOf = 3,
  int initialPointsToWin = 21,
  bool initialDeuceEnabled = true,
  int initialDeuceCap = 30,
}) {
  return showModalBottomSheet<MatchScoringRules>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _MatchScoringStartSheet(
      match: match,
      initialBestOf: match?.bestOf ?? initialBestOf,
      initialPointsToWin: match?.pointsToWin ?? initialPointsToWin,
      initialDeuceEnabled: match?.deuceEnabled ?? initialDeuceEnabled,
      initialDeuceCap: match?.deuceCap ?? initialDeuceCap,
    ),
  );
}

class _MatchScoringStartSheet extends StatefulWidget {
  final LiveMatch? match;
  final int initialBestOf;
  final int initialPointsToWin;
  final bool initialDeuceEnabled;
  final int initialDeuceCap;

  const _MatchScoringStartSheet({
    required this.match,
    required this.initialBestOf,
    required this.initialPointsToWin,
    required this.initialDeuceEnabled,
    required this.initialDeuceCap,
  });

  @override
  State<_MatchScoringStartSheet> createState() =>
      _MatchScoringStartSheetState();
}

class _MatchScoringStartSheetState extends State<_MatchScoringStartSheet> {
  late final TextEditingController _sets;
  late final TextEditingController _points;
  late final TextEditingController _deuceCap;
  late bool _deuceEnabled;
  late bool _serverSideA;
  String? _server;
  String? _receiver;

  bool get _doubles => widget.match?.isDoublesMatch ?? false;
  List<String> get _aPlayers => widget.match?.sideAPlayers ?? const [];
  List<String> get _bPlayers => widget.match?.sideBPlayers ?? const [];
  String get _labelA => widget.match?.teamA ?? 'Team A';
  String get _labelB => widget.match?.teamB ?? 'Team B';

  List<String> get _serverOptions => _serverSideA ? _aPlayers : _bPlayers;
  List<String> get _receiverOptions => _serverSideA ? _bPlayers : _aPlayers;

  @override
  void initState() {
    super.initState();
    _sets = TextEditingController(text: '${widget.initialBestOf}');
    _points = TextEditingController(text: '${widget.initialPointsToWin}');
    _deuceEnabled = widget.initialDeuceEnabled;
    final cap = widget.initialDeuceCap < widget.initialPointsToWin
        ? widget.initialPointsToWin
        : widget.initialDeuceCap;
    _deuceCap = TextEditingController(text: '$cap');
    _serverSideA = widget.match?.serverSideAInitial ?? true;
    if (_doubles) {
      _syncServeDefaults();
    }
  }

  void _syncServeDefaults() {
    final servers = _serverOptions;
    final receivers = _receiverOptions;
    if (servers.isEmpty) {
      _server = null;
    } else if (_server == null || !servers.contains(_server)) {
      _server = servers.first;
    }
    if (receivers.isEmpty) {
      _receiver = null;
    } else if (_receiver == null || !receivers.contains(_receiver)) {
      _receiver = receivers.first;
    }
  }

  @override
  void dispose() {
    _sets.dispose();
    _points.dispose();
    _deuceCap.dispose();
    super.dispose();
  }

  int get _parsedPoints =>
      (int.tryParse(_points.text) ?? widget.initialPointsToWin).clamp(1, 99);

  void _confirm() {
    final bestOf =
        (int.tryParse(_sets.text) ?? widget.initialBestOf).clamp(1, 7);
    final points = _parsedPoints;
    var cap = (int.tryParse(_deuceCap.text) ?? points).clamp(1, 99);
    if (_deuceEnabled && cap < points) cap = points;
    Navigator.pop(
      context,
      MatchScoringRules(
        bestOf: bestOf,
        pointsToWin: points,
        deuceEnabled: _deuceEnabled,
        deuceCap: cap,
        serverSideA: _serverSideA,
        servingPlayerA: _doubles ? _server : null,
        receivingPlayerB: _doubles ? _receiver : null,
      ),
    );
  }

  InputDecoration _dec(String label, {String? hint, String? helper}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helper,
      border: const OutlineInputBorder(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final maxH = MediaQuery.sizeOf(context).height * 0.92;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Start match',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                  FilledButton(
                    onPressed: _confirm,
                    child: const Text('Start'),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _sets,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      scrollPadding: keyboardScrollPadding(context),
                      onTap: () => scrollFocusedFieldIntoView(context),
                      decoration: _dec('Best of (sets)', hint: '3'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _points,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      scrollPadding: keyboardScrollPadding(context),
                      onTap: () => scrollFocusedFieldIntoView(context),
                      decoration: _dec('Points to win a set', hint: '21'),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Deuce (must win by 2)'),
                      value: _deuceEnabled,
                      onChanged: (v) => setState(() => _deuceEnabled = v),
                    ),
                    if (_deuceEnabled)
                      TextField(
                        controller: _deuceCap,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        scrollPadding: keyboardScrollPadding(context),
                        onTap: () => scrollFocusedFieldIntoView(context),
                        decoration: _dec(
                          'Deuce cap',
                          hint: '${_parsedPoints < 21 ? 21 : 30}',
                          helper: 'Example: 15 points, deuce till 21 → enter 21',
                        ),
                      ),
                    const SizedBox(height: 16),
                    const Text(
                      'Who serves first?',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'BWF rule: server keeps serve if they win the rally; '
                      'if the receiver wins, serve changes side.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: true,
                          label: Text(
                            _short(_labelA),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ButtonSegment(
                          value: false,
                          label: Text(
                            _short(_labelB),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      selected: {_serverSideA},
                      onSelectionChanged: (s) {
                        setState(() {
                          _serverSideA = s.first;
                          if (_doubles) _syncServeDefaults();
                        });
                      },
                    ),
                    if (_doubles) ...[
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        value: _server,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Server',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final p in _serverOptions)
                            DropdownMenuItem(value: p, child: Text(p)),
                        ],
                        onChanged: (v) => setState(() => _server = v),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: _receiver,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Receiver',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final p in _receiverOptions)
                            DropdownMenuItem(value: p, child: Text(p)),
                        ],
                        onChanged: (v) => setState(() => _receiver = v),
                      ),
                    ],
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _short(String name) {
    final n = name.trim();
    if (n.length <= 18) return n;
    return '${n.substring(0, 17)}…';
  }
}
