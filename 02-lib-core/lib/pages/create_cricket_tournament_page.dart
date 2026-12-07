import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/tournament_rules_text.dart';
import '../utils/venue_maps.dart';
import '../utils/venue_text.dart';
import '../widgets/app_shell.dart';
import '../widgets/venue_places_field.dart';

enum _Step { basic, venue, categories, squad, pricing, review }

/// Cricket-specific host wizard (parallel to badminton create flow).
class CreateCricketTournamentPage extends StatefulWidget {
  final TournamentFormat? initialFormat;

  const CreateCricketTournamentPage({super.key, this.initialFormat});

  @override
  State<CreateCricketTournamentPage> createState() =>
      _CreateCricketTournamentPageState();
}

class _CreateCricketTournamentPageState
    extends State<CreateCricketTournamentPage> {
  _Step _step = _Step.basic;
  late TournamentFormat _format;
  CricketMatchFormat _matchFormat = CricketMatchFormat.t20;
  final _overs = TextEditingController(text: '20');
  final _name = TextEditingController();
  final _organizer = TextEditingController();
  final _description = TextEditingController();
  final _venueName = TextEditingController();
  final _venueAddress = TextEditingController();
  final _mapsUrl = TextEditingController();
  final _rules = TextEditingController();
  int _pitchCount = 2;
  int _playersPerSide = 11;
  int _maxSquadSize = 15;
  bool _waitlist = true;
  bool _allowWithdraw = true;
  bool _manualAddress = false;
  DateTime _startDate = DateTime.now().add(const Duration(days: 14));
  DateTime _endDate = DateTime.now().add(const Duration(days: 16));
  TimeOfDay _matchStart = const TimeOfDay(hour: 9, minute: 0);
  late DateTime _deadlineDate;
  TimeOfDay _deadlineTime = const TimeOfDay(hour: 23, minute: 59);
  late DateTime _withdrawDate;
  TimeOfDay _withdrawTime = const TimeOfDay(hour: 23, minute: 59);

  final List<CricketCategory> _cats = [
    CricketCategory.men,
    CricketCategory.open,
  ];
  final Map<CricketCategory, TextEditingController> _fees = {};
  final Map<CricketCategory, TextEditingController> _maxTeams = {};

  @override
  void initState() {
    super.initState();
    _format = widget.initialFormat ?? TournamentFormat.knockout;
    _deadlineDate = _startDate.subtract(const Duration(days: 5));
    _withdrawDate = _startDate.subtract(const Duration(days: 2));
    final user = AppState.instance.currentUser;
    if (user != null && user.name.trim().isNotEmpty) {
      _organizer.text = user.name.trim();
    }
    for (final c in CricketCategory.values) {
      _fees[c] = TextEditingController(text: '5000');
      _maxTeams[c] = TextEditingController(text: '16');
    }
  }

  @override
  void dispose() {
    _overs.dispose();
    _name.dispose();
    _organizer.dispose();
    _description.dispose();
    _venueName.dispose();
    _venueAddress.dispose();
    _mapsUrl.dispose();
    _rules.dispose();
    for (final c in _fees.values) {
      c.dispose();
    }
    for (final c in _maxTeams.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  DateTime _dt(DateTime d, TimeOfDay t) =>
      DateTime(d.year, d.month, d.day, t.hour, t.minute);

  String get _venueLine {
    final n = _venueName.text.trim();
    final a = _venueAddress.text.trim();
    if (n.isEmpty) return a;
    if (a.isEmpty) return n;
    return '$n, $a';
  }

  String? _validate() {
    switch (_step) {
      case _Step.basic:
        if (_name.text.trim().isEmpty) return 'Enter the tournament name';
        if (_organizer.text.trim().isEmpty) return 'Enter the organizer';
        if (_description.text.trim().isEmpty) return 'Enter a short description';
        return null;
      case _Step.venue:
        if (_venueLine.trim().isEmpty) return 'Add the venue';
        return null;
      case _Step.categories:
        if (_cats.isEmpty) return 'Pick at least one category';
        return null;
      case _Step.squad:
        if (_maxSquadSize < _playersPerSide) {
          return 'Squad size must be at least the playing XI';
        }
        return null;
      case _Step.pricing:
        if (_dt(_deadlineDate, _deadlineTime)
            .isAfter(_dt(_startDate, _matchStart))) {
          return 'Registration deadline must be before match start';
        }
        return null;
      case _Step.review:
        return null;
    }
  }

  void _next() {
    final err = _validate();
    if (err != null) {
      _toast(err);
      return;
    }
    if (_step == _Step.review) {
      _publish();
      return;
    }
    setState(() => _step = _Step.values[_step.index + 1]);
  }

  void _back() {
    if (_step == _Step.basic) {
      AppBackButton.goBack(
        context,
        fallback: '/organizer/select-sport',
      );
      return;
    }
    setState(() => _step = _Step.values[_step.index - 1]);
  }

  void _setFormat(CricketMatchFormat f) {
    setState(() {
      _matchFormat = f;
      _overs.text = f.defaultOvers?.toString() ?? '';
    });
  }

  void _publish() {
    final fees = <String, int>{};
    var maxP = 2;
    var entry = 0;
    for (final c in _cats) {
      final fee = int.tryParse(_fees[c]!.text.trim()) ?? 0;
      fees[c.name] = fee;
      if (fee > entry) entry = fee;
      final mx = int.tryParse(_maxTeams[c]!.text.trim()) ?? 16;
      if (mx > maxP) maxP = mx;
    }
    final oversRaw = _overs.text.trim();
    final overs = oversRaw.isEmpty ? null : int.tryParse(oversRaw);
    final venue = normalizeVenueName(_venueLine);
    final maps = _mapsUrl.text.trim().isEmpty
        ? VenueMaps.searchUrl(venue)
        : VenueMaps.normalizePaste(_mapsUrl.text.trim());
    final id = AppState.instance.createTournament(
      name: _name.text.trim(),
      sport: Sport.cricket,
      location: venue,
      mapsUrl: maps,
      start: _dt(_startDate, _matchStart),
      end: _dt(_endDate, _matchStart),
      format: _format,
      maxParticipants: maxP < 2 ? 2 : maxP,
      entryFee: entry,
      categoryFees: fees,
      description: _description.text.trim(),
      rules: organiserRulesText(_rules.text),
      organizerName: _organizer.text.trim(),
      categories: const [],
      registrationOpens: DateTime.now(),
      registrationCloses: _dt(_deadlineDate, _deadlineTime),
      withdrawalDeadline:
          _allowWithdraw ? _dt(_withdrawDate, _withdrawTime) : null,
      allowPlayerWithdrawal: _allowWithdraw,
      waitlistEnabled: _waitlist,
      courtCount: _pitchCount,
      status: TournamentStatus.upcoming,
      cricket: CricketTournamentConfig(
        matchFormat: _matchFormat,
        oversPerInnings: overs ?? _matchFormat.defaultOvers,
        playersPerSide: _playersPerSide,
        maxSquadSize: _maxSquadSize,
        categories: List.of(_cats),
      ),
    );
    if (id == null) {
      context.go('/organizer');
      return;
    }
    _toast('Cricket tournament published');
    context.go('/organizer/manage/$id');
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final labels = const [
      'Basic',
      'Venue',
      'Categories',
      'Squad',
      'Pricing',
      'Review',
    ];
    return AppScaffold(
      fillViewport: true,
      showFooter: false,
      body: Column(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? 720 : 520),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: _back,
                          icon: const Icon(Icons.arrow_back),
                        ),
                        const Expanded(
                          child: Text(
                            'Host Cricket Tournament',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => context.go('/organizer'),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Create a cricket event with formats, overs, teams, and live scoring.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        for (var i = 0; i < labels.length; i++) ...[
                          if (i > 0)
                            Expanded(
                              child: Container(
                                height: 2,
                                color: i <= _step.index
                                    ? AppColors.brand
                                    : AppColors.divider,
                              ),
                            ),
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: i <= _step.index
                                ? AppColors.brand
                                : AppColors.divider,
                            child: Text(
                              '${i + 1}',
                              style: TextStyle(
                                fontSize: 11,
                                color: i <= _step.index
                                    ? Colors.white
                                    : AppColors.textSecondary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 20),
                    switch (_step) {
                      _Step.basic => _basic(),
                      _Step.venue => _venue(),
                      _Step.categories => _categories(),
                      _Step.squad => _squad(),
                      _Step.pricing => _pricing(),
                      _Step.review => _review(),
                    },
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  if (_step != _Step.basic)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _back,
                        child: const Text('Back'),
                      ),
                    ),
                  if (_step != _Step.basic) const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _next,
                      child: Text(
                        _step == _Step.review ? 'Publish' : 'Next',
                      ),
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

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
      );

  Widget _basic() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _label('Match format'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in CricketMatchFormat.values)
                ChoiceChip(
                  label: Text(f.label),
                  selected: _matchFormat == f,
                  onSelected: (_) => _setFormat(f),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _overs,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Overs per innings',
              helperText: _matchFormat.isLimitedOvers
                  ? 'Editable — defaults from ${_matchFormat.label}'
                  : 'Leave blank for unlimited (Test)',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          _label('Competition format'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in TournamentFormatX.hostable)
                ChoiceChip(
                  label: Text(f.label),
                  selected: _format == f,
                  onSelected: (_) => setState(() => _format = f),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            decoration: const InputDecoration(
              labelText: 'Tournament name *',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _organizer,
            decoration: const InputDecoration(
              labelText: 'Organized by *',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _description,
            maxLines: 4,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Short description *',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      );

  Widget _venue() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _venueName,
            decoration: const InputDecoration(
              labelText: 'Ground / venue *',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => setState(() => _manualAddress = !_manualAddress),
            child: Text(_manualAddress
                ? 'Hide address search'
                : 'Add address via Maps'),
          ),
          if (_manualAddress)
            VenuePlacesField(
              location: _venueAddress,
              mapsUrl: _mapsUrl,
              fieldLabel: 'Venue address',
            ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: _pitchCount,
            decoration: const InputDecoration(
              labelText: 'Number of pitches',
              border: OutlineInputBorder(),
            ),
            items: [
              for (var i = 1; i <= 12; i++)
                DropdownMenuItem(
                  value: i,
                  child: Text(i == 1 ? '1 pitch' : '$i pitches'),
                ),
            ],
            onChanged: (v) => setState(() => _pitchCount = v ?? 1),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Start date'),
            subtitle: Text(
              '${_startDate.day}/${_startDate.month}/${_startDate.year}',
            ),
            trailing: const Icon(Icons.calendar_today_outlined),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _startDate,
                firstDate: DateTime.now().subtract(const Duration(days: 1)),
                lastDate: DateTime.now().add(const Duration(days: 730)),
              );
              if (d != null) {
                setState(() {
                  _startDate = d;
                  if (_endDate.isBefore(_startDate)) {
                    _endDate = _startDate.add(const Duration(days: 2));
                  }
                });
              }
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('End date'),
            subtitle: Text(
              '${_endDate.day}/${_endDate.month}/${_endDate.year}',
            ),
            trailing: const Icon(Icons.calendar_today_outlined),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _endDate,
                firstDate: _startDate,
                lastDate: DateTime.now().add(const Duration(days: 730)),
              );
              if (d != null) setState(() => _endDate = d);
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('First match time'),
            subtitle: Text(_matchStart.format(context)),
            trailing: const Icon(Icons.schedule_outlined),
            onTap: () async {
              final t = await showTimePicker(
                context: context,
                initialTime: _matchStart,
              );
              if (t != null) setState(() => _matchStart = t);
            },
          ),
        ],
      );

  Widget _categories() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _label('Categories'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in CricketCategory.values)
                FilterChip(
                  label: Text(c.label),
                  selected: _cats.contains(c),
                  onSelected: (sel) {
                    setState(() {
                      if (sel) {
                        _cats.add(c);
                      } else {
                        _cats.remove(c);
                      }
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          for (final c in _cats) ...[
            Text(c.label, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _fees[c],
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Fee ₹',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _maxTeams[c],
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Max teams',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ],
      );

  Widget _squad() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _label('Squad defaults'),
          Text(
            'Captains and vice-captains are set when each team registers.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: _playersPerSide,
            decoration: const InputDecoration(
              labelText: 'Playing XI',
              border: OutlineInputBorder(),
            ),
            items: [
              for (var i = 5; i <= 15; i++)
                DropdownMenuItem(value: i, child: Text('$i')),
            ],
            onChanged: (v) => setState(() {
              _playersPerSide = v ?? 11;
              if (_maxSquadSize < _playersPerSide) {
                _maxSquadSize = _playersPerSide;
              }
            }),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: _maxSquadSize,
            decoration: const InputDecoration(
              labelText: 'Max squad size',
              border: OutlineInputBorder(),
            ),
            items: [
              for (var i = _playersPerSide; i <= 25; i++)
                DropdownMenuItem(value: i, child: Text('$i')),
            ],
            onChanged: (v) => setState(() => _maxSquadSize = v ?? 15),
          ),
        ],
      );

  Widget _pricing() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Waitlist when full'),
            value: _waitlist,
            onChanged: (v) => setState(() => _waitlist = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Allow withdrawals'),
            value: _allowWithdraw,
            onChanged: (v) => setState(() => _allowWithdraw = v),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Registration deadline'),
            subtitle: Text(
              '${_deadlineDate.day}/${_deadlineDate.month}/${_deadlineDate.year}',
            ),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _deadlineDate,
                firstDate: DateTime.now().subtract(const Duration(days: 1)),
                lastDate: _startDate,
              );
              if (d != null) setState(() => _deadlineDate = d);
            },
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _rules,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Rules (optional)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      );

  Widget _review() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _row('Sport', 'Cricket'),
          _row('Name', _name.text.trim()),
          _row('Match format', _matchFormat.label),
          _row(
            'Overs',
            _overs.text.trim().isEmpty
                ? (_matchFormat.defaultOvers?.toString() ?? 'Unlimited')
                : _overs.text.trim(),
          ),
          _row('Competition', _format.label),
          _row('Venue', _venueLine),
          _row('Pitches', '$_pitchCount'),
          _row(
            'Categories',
            _cats.map((c) => c.label).join(', '),
          ),
          _row('Squad', '$_playersPerSide playing · max $_maxSquadSize'),
        ],
      );

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
              child: Text(k, style: TextStyle(color: AppColors.textSecondary)),
            ),
            Expanded(
              child: Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
}
