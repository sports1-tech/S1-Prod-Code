import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../utils/tournament_rules_text.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../config/app_config.dart';
import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../utils/payment_receipt_pick.dart';
import '../utils/venue_maps.dart';
import '../utils/venue_text.dart';
import '../widgets/app_shell.dart';
import '../widgets/venue_photo_strip.dart';
import '../widgets/venue_places_field.dart';

/// Organizer host flow — the five steps from the Organize Tournament screen.
///
/// Pass [editingTournamentId] to revise a tournament that is already published.
class CreateTournamentPage extends StatefulWidget {
  final TournamentFormat? initialFormat;
  final String? editingTournamentId;

  const CreateTournamentPage({
    super.key,
    this.initialFormat,
    this.editingTournamentId,
  });

  @override
  State<CreateTournamentPage> createState() => _CreateTournamentPageState();
}

enum _HostStep { basic, venue, categories, pricing, review }

enum _CatChip { singles, doubles, mixed, veterans }

class _CatDraft {
  final LeaderboardCategory category;
  final TextEditingController fee;
  final TextEditingController maxEntries;

  _CatDraft(this.category, String feeText, String maxText)
      : fee = TextEditingController(
          text: _normalizeFeeText(feeText),
        ),
        maxEntries = TextEditingController(text: maxText);

  /// Empty / 0 / non-numeric → Free (0). Never leave a nil fee.
  int get feeValue {
    final raw = fee.text.trim();
    if (raw.isEmpty) return 0;
    return int.tryParse(raw) ?? 0;
  }

  bool get isFree => feeValue <= 0;

  String get feeLabel => isFree ? 'Free' : '₹$feeValue';

  void markFree() {
    fee.text = '0';
  }

  void ensureFeeNotNil() {
    final raw = fee.text.trim();
    if (raw.isEmpty || (int.tryParse(raw) ?? 0) <= 0) {
      fee.text = '0';
    }
  }

  int get maxValue {
    final n = int.tryParse(maxEntries.text.trim()) ?? 0;
    return n < 2 ? 2 : n;
  }

  void dispose() {
    fee.dispose();
    maxEntries.dispose();
  }

  static String _normalizeFeeText(String feeText) {
    final n = int.tryParse(feeText.trim());
    if (n == null || n <= 0) return '0';
    return '$n';
  }
}

class _CreateTournamentPageState extends State<CreateTournamentPage> {
  static const _websiteFrom = 760.0;

  final _name = TextEditingController();
  final _description = TextEditingController();
  final _organizer = TextEditingController();
  final _venueName = TextEditingController();
  final _venueAddress = TextEditingController();
  final _mapsUrl = TextEditingController();
  final _rules = TextEditingController();

  _HostStep _step = _HostStep.basic;
  late TournamentFormat _format;
  _CatChip _chip = _CatChip.singles;
  String? _bannerUrl;
  final List<String> _venuePhotos = [];
  static const _maxVenuePhotos = 8;
  bool _manualAddress = false;

  DateTime _startDate = DateTime(2025, 11, 15);
  DateTime _endDate = DateTime(2025, 11, 17);
  TimeOfDay _reporting = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _matchStart = const TimeOfDay(hour: 9, minute: 0);
  bool _detailedSchedule = false;

  late DateTime _deadlineDate;
  TimeOfDay _deadlineTime = const TimeOfDay(hour: 23, minute: 59);

  late DateTime _withdrawDate;
  TimeOfDay _withdrawTime = const TimeOfDay(hour: 23, minute: 59);
  bool _allowWithdraw = true;

  bool _waitlist = true;
  bool _approval = false;
  bool _sponsorship = true;
  bool _prizes = true;
  bool _goodies = false;
  bool _liveScoring = true;
  bool _publishContact = true;
  int _courtCount = 2;
  final Set<_CatDraft> _editingFee = {};

  final List<_CatDraft> _categories = [
    _CatDraft(LeaderboardCategory.mensSingles, '700', '64'),
    _CatDraft(LeaderboardCategory.womensSingles, '700', '64'),
    _CatDraft(LeaderboardCategory.mensDoubles, '1200', '32'),
    _CatDraft(LeaderboardCategory.womensDoubles, '1200', '32'),
    _CatDraft(LeaderboardCategory.mixedDoubles, '1200', '32'),
    _CatDraft(LeaderboardCategory.plus35MensDoubles, '1200', '32'),
  ];

  bool get _wide => MediaQuery.sizeOf(context).width >= _websiteFrom;

  bool get _editing =>
      (widget.editingTournamentId ?? '').trim().isNotEmpty;

  Tournament? get _editingTournament {
    final id = widget.editingTournamentId?.trim();
    if (id == null || id.isEmpty) return null;
    return AppState.instance.tournamentById(id);
  }

  @override
  void initState() {
    super.initState();
    _format = widget.initialFormat ?? TournamentFormat.knockout;
    final user = AppState.instance.currentUser;
    if (user != null && user.name.trim().isNotEmpty) {
      _organizer.text = user.name.trim();
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (_startDate.isBefore(today)) {
      _startDate = today.add(const Duration(days: 14));
      _endDate = _startDate.add(const Duration(days: 2));
    }
    _deadlineDate = _startDate.subtract(const Duration(days: 5));
    _withdrawDate = _startDate.subtract(const Duration(days: 2));
    _description.addListener(() => setState(() {}));
    _loadForEdit();
    if (_editing && _editingTournament == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _toast('Tournament not found');
        context.go('/organizer');
      });
    }
  }

  void _loadForEdit() {
    final t = _editingTournament;
    if (t == null) return;
    _name.text = t.name;
    _description.text = t.description;
    _organizer.text = t.organizerName;
    _venueName.text = t.location;
    _mapsUrl.text = t.mapsUrl ?? '';
    _manualAddress = true;
    _format = t.format;
    _bannerUrl = t.bannerImageUrl;
    _venuePhotos
      ..clear()
      ..addAll(t.venueImageUrls);
    _startDate = DateTime(t.start.year, t.start.month, t.start.day);
    _endDate = DateTime(t.end.year, t.end.month, t.end.day);
    _matchStart = TimeOfDay(hour: t.start.hour, minute: t.start.minute);
    final closes = t.effectiveRegistrationCloses;
    _deadlineDate = DateTime(closes.year, closes.month, closes.day);
    _deadlineTime = TimeOfDay(hour: closes.hour, minute: closes.minute);
    final withdraw = t.withdrawalDeadline;
    _waitlist = t.waitlistEnabled;
    _courtCount = t.courtCount.clamp(1, 12);
    // Show only free text — strip lines older builds auto-wrote from ticks.
    final storedRules = t.rules;
    _rules.text = organiserRulesText(storedRules);
    if (storedRules.trim().isNotEmpty) {
      _approval = storedRules.contains('Organizer approves each registration');
      _sponsorship = storedRules.contains('Sponsorship details included');
      _prizes = storedRules.contains('Prizes and rewards for winners');
      _goodies = storedRules.contains('T-shirt / goodies for participants');
      _liveScoring = storedRules.contains('Live scoring');
      _publishContact = storedRules.contains('Organizer contact is published');
      _detailedSchedule =
          storedRules.contains('Day-wise schedule will be added');
    }
    if (!t.allowPlayerWithdrawal) {
      _allowWithdraw = false;
      _withdrawDate = _startDate.subtract(const Duration(days: 2));
      _withdrawTime = const TimeOfDay(hour: 23, minute: 59);
    } else if (withdraw != null) {
      _allowWithdraw = true;
      _withdrawDate = DateTime(withdraw.year, withdraw.month, withdraw.day);
      _withdrawTime = TimeOfDay(hour: withdraw.hour, minute: withdraw.minute);
    } else {
      _allowWithdraw = true;
      _withdrawDate = _startDate.subtract(const Duration(days: 2));
      _withdrawTime = const TimeOfDay(hour: 23, minute: 59);
    }
    for (final draft in _categories) {
      draft.dispose();
    }
    _categories
      ..clear()
      ..addAll([
        for (final c in t.categories)
          _CatDraft(
            c,
            t.feeFor(c) <= 0 ? '0' : '${t.feeFor(c)}',
            '${t.maxParticipants}',
          ),
      ]);
    if (_categories.isEmpty) {
      _categories.add(_CatDraft(LeaderboardCategory.mensSingles, '700', '64'));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _organizer.dispose();
    _venueName.dispose();
    _venueAddress.dispose();
    _mapsUrl.dispose();
    _rules.dispose();
    for (final category in _categories) {
      category.dispose();
    }
    super.dispose();
  }

  String? _validate() {
    switch (_step) {
      case _HostStep.basic:
        if (_name.text.trim().isEmpty) return 'Enter the tournament name';
        if (_description.text.trim().isEmpty) {
          return 'Enter a short description';
        }
        if (_organizer.text.trim().isEmpty) {
          return 'Enter who is organizing this';
        }
        return null;
      case _HostStep.venue:
        if (_venueName.text.trim().isEmpty &&
            _venueAddress.text.trim().isEmpty) {
          return 'Add the venue';
        }
        if (_courtCount < 1 || _courtCount > 12) {
          return 'Choose how many courts you will use';
        }
        if (_endDate.isBefore(_startDate)) {
          return 'End date cannot be before the start date';
        }
        return null;
      case _HostStep.categories:
        if (_categories.isEmpty) return 'Add at least one category';
        return null;
      case _HostStep.pricing:
        final start = _dateTime(_startDate, _matchStart);
        final deadline = _dateTime(_deadlineDate, _deadlineTime);
        if (deadline.isAfter(start)) {
          return 'Registration deadline must be on or before the match start';
        }
        return null;
      case _HostStep.review:
        return null;
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _next() {
    final error = _validate();
    if (error != null) {
      _toast(error);
          return;
        }
    if (_step == _HostStep.review) {
      _publish();
      return;
    }
    setState(() => _step = _HostStep.values[_step.index + 1]);
  }

  void _back() {
    if (_step == _HostStep.basic) {
      _close();
      return;
    }
    setState(() => _step = _HostStep.values[_step.index - 1]);
  }

  void _close() => AppBackButton.goBack(
        context,
        fallback: _editing
            ? '/organizer/manage/${widget.editingTournamentId}'
            : '/organizer/select-sport',
      );

  DateTime _dateTime(DateTime day, TimeOfDay time) =>
      DateTime(day.year, day.month, day.day, time.hour, time.minute);

  String get _locationLine {
    final name = _venueName.text.trim();
    final address = _venueAddress.text.trim();
    if (name.isEmpty) return address;
    if (address.isEmpty) return name;
    return '$name, $address';
  }

  /// Free-text rules shown on the public tournament page. Feature toggles
  /// (waitlist, prizes, …) are not written into rules.
  String _rulesText() => organiserRulesText(_rules.text);

  void _publish() {
    final error = _validate();
    if (error != null) {
      _toast(error);
      return;
    }
    final venue = normalizeVenueName(_locationLine);
    final maps = _mapsUrl.text.trim().isEmpty
        ? VenueMaps.searchUrl(venue)
        : VenueMaps.normalizePaste(_mapsUrl.text.trim());
    var highestFee = 0;
    var highestMax = 2;
    final fees = <String, int>{};
    for (final category in _categories) {
      category.ensureFeeNotNil();
      fees[category.category.name] = category.feeValue;
      if (category.feeValue > highestFee) highestFee = category.feeValue;
      if (category.maxValue > highestMax) highestMax = category.maxValue;
    }
    final description = _description.text.trim();
    final editingId = widget.editingTournamentId?.trim();
    if (editingId != null && editingId.isNotEmpty) {
      final saveError = AppState.instance.updatePublishedTournament(
        tournamentId: editingId,
        name: _name.text.trim(),
        location: venue,
        mapsUrl: maps,
        start: _dateTime(_startDate, _matchStart),
        end: _dateTime(_endDate, _matchStart),
        format: _format,
        maxParticipants: highestMax,
        entryFee: highestFee,
        categoryFees: fees,
        description: description,
        rules: _rulesText(),
        organizerName: _organizer.text.trim(),
        categories: [for (final c in _categories) c.category],
        bannerImageUrl: _bannerUrl,
        venueImageUrls: List<String>.from(_venuePhotos),
        registrationCloses: _dateTime(_deadlineDate, _deadlineTime),
        withdrawalDeadline: _allowWithdraw
            ? _dateTime(_withdrawDate, _withdrawTime)
            : null,
        clearWithdrawalDeadline: !_allowWithdraw,
        waitlistEnabled: _waitlist,
        courtCount: _courtCount,
      );
      if (saveError != null) {
        _toast(saveError);
      return;
    }
      _toast('Changes saved — already live for players');
      context.go('/organizer/manage/$editingId');
      return;
    }
    final id = AppState.instance.createTournament(
      name: _name.text.trim(),
      sport: Sport.badminton,
      location: venue,
      mapsUrl: maps,
      start: _dateTime(_startDate, _matchStart),
      end: _dateTime(_endDate, _matchStart),
      format: _format,
      maxParticipants: highestMax,
      minParticipants: 2,
      entryFee: highestFee,
      categoryFees: fees,
      description: description,
      rules: _rulesText(),
      organizerName: _organizer.text.trim(),
      categories: [for (final c in _categories) c.category],
      bannerImageUrl: _bannerUrl,
      venueImageUrls: List<String>.from(_venuePhotos),
      registrationOpens: DateTime.now(),
      registrationCloses: _dateTime(_deadlineDate, _deadlineTime),
      withdrawalDeadline: _allowWithdraw
          ? _dateTime(_withdrawDate, _withdrawTime)
          : null,
      allowPlayerWithdrawal: _allowWithdraw,
      waitlistEnabled: _waitlist,
      courtCount: _courtCount,
      status: TournamentStatus.upcoming,
    );
    if (id == null) {
      context.go('/organizer');
      return;
    }
    _toast('Tournament published');
    context.go('/organizer/manage/$id');
  }

  Future<void> _pickBanner() async {
    try {
      final urls = await pickScaledImages(maxEdge: 1600);
      if (urls.isNotEmpty && mounted) setState(() => _bannerUrl = urls.first);
    } catch (e) {
      if (mounted) _toast('$e');
    }
  }

  Future<void> _pickVenuePhoto() async {
    final room = _maxVenuePhotos - _venuePhotos.length;
    if (room <= 0) {
      _toast('You can add up to $_maxVenuePhotos venue photos');
        return;
      }
    try {
      final urls = await pickScaledImages(maxEdge: 1200, limit: room);
      if (urls.isNotEmpty && mounted) {
        setState(() => _venuePhotos.addAll(urls));
      }
    } catch (e) {
      if (mounted) _toast('$e');
    }
  }

  Future<void> _pickDate({required bool start}) async {
    final current = start ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) {
          _endDate = _startDate.add(const Duration(days: 2));
        }
        _deadlineDate = _startDate.subtract(const Duration(days: 5));
        if (_withdrawDate.isAfter(_startDate)) {
          _withdrawDate = _startDate.subtract(const Duration(days: 2));
        }
      } else {
        _endDate = picked;
      }
    });
  }

  Future<void> _pickDeadlineDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadlineDate,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: _startDate,
    );
    if (picked != null) setState(() => _deadlineDate = picked);
  }

  Future<void> _pickTime({required bool reporting}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: reporting ? _reporting : _matchStart,
    );
    if (picked == null) return;
    setState(() {
      if (reporting) {
        _reporting = picked;
      } else {
        _matchStart = picked;
      }
    });
  }

  Future<void> _pickDeadlineTime() async {
    final picked =
        await showTimePicker(context: context, initialTime: _deadlineTime);
    if (picked != null) setState(() => _deadlineTime = picked);
  }

  Future<void> _pickWithdrawDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _withdrawDate.isAfter(_startDate) ? _startDate : _withdrawDate,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: _startDate,
    );
    if (picked != null) setState(() => _withdrawDate = picked);
  }

  Future<void> _pickWithdrawTime() async {
    final picked =
        await showTimePicker(context: context, initialTime: _withdrawTime);
    if (picked != null) setState(() => _withdrawTime = picked);
  }

  Future<void> _addCategory() async {
    final choices = LeaderboardCategory.values
        .where((c) => _matchesChip(c, _chip))
        .where((c) => _categories.every((d) => d.category != c))
        .toList();
    if (choices.isEmpty) {
      _toast('Every category in this group is already added');
      return;
    }
    final picked = await showModalBottomSheet<LeaderboardCategory>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: Text('Add category',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              for (final category in choices)
                ListTile(
                  title: Text(category.label),
                  onTap: () => Navigator.pop(context, category),
                ),
            ],
          ),
        );
      },
    );
    if (picked == null) return;
    final doubles = picked.isDoubles;
    setState(() {
      _categories.add(_CatDraft(picked, doubles ? '1200' : '700', '32'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final wide = _wide;
    final page = ColoredBox(
      color: wide ? const Color(0xFFF3F4F6) : AppColors.surface,
          child: Column(
            children: [
          Expanded(
            child: ListView(
              padding:
                  EdgeInsets.fromLTRB(wide ? 28 : 16, 8, wide ? 28 : 16, 24),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 1040 : 480),
                    child: _stepBody(wide),
                  ),
                ),
              ],
            ),
          ),
          _bottomBar(wide),
        ],
      ),
    );
    if (!wide) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        resizeToAvoidBottomInset: true,
        body: SafeArea(child: page),
      );
    }
    return AppScaffold(
      fillViewport: true,
      showFooter: false,
      body: page,
    );
  }

  Widget _stepBody(bool wide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(),
        if (_step == _HostStep.basic) ...[
          const SizedBox(height: 4),
          Text(
            _editing
                ? 'Edit your published tournament.\nSaving updates the public page right away.'
                : 'Create and publish your badminton tournament\nin a few simple steps.',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: AppColors.textSecondary,
                height: 1.35,
                fontWeight: FontWeight.w500),
          ),
        ],
        const SizedBox(height: 18),
        _stepper(wide),
        const SizedBox(height: 22),
        switch (_step) {
          _HostStep.basic => _basicStep(wide),
          _HostStep.venue => _venueStep(wide),
          _HostStep.categories => _categoriesStep(wide),
          _HostStep.pricing => _pricingStep(wide),
          _HostStep.review => _reviewStep(wide),
        },
      ],
    );
  }

  Widget _header() {
    return Row(
      children: [
        IconButton(
          onPressed: _back,
          icon: const Icon(Icons.arrow_back),
        ),
        Expanded(
          child: Text(
            _editing ? 'Edit changes' : 'Organize Tournament',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
        IconButton(
          onPressed: _close,
          icon: const Icon(Icons.close),
        ),
      ],
    );
  }

  Widget _stepper(bool wide) {
    const labels = [
      'Basic Info',
      'Venue & Date',
      'Categories',
      'Pricing',
      'Review'
    ];
    return Row(
        children: [
        for (var i = 0; i < labels.length; i++) ...[
            if (i > 0)
              Expanded(
                child: Container(
                height: 1.5,
                margin: const EdgeInsets.only(bottom: 18),
                color: i <= _step.index
                    ? const Color(0xFF111111)
                    : const Color(0xFFE5E7EB),
                ),
              ),
            _StepDot(
            index: i + 1,
            label: labels[i],
            active: i == _step.index,
            done: i < _step.index,
            wide: wide,
            ),
          ],
        ],
    );
  }

  Widget _basicStep(bool wide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Label('Format'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final format in TournamentFormatX.hostable)
              ChoiceChip(
                label: Text(format.label),
                selected: _format == format,
                onSelected: (_) => setState(() => _format = format),
              ),
          ],
        ),
        const SizedBox(height: 16),
        const _Label('Tournament details'),
        _banner(),
        const SizedBox(height: 16),
        _pair(
          wide,
          _field(
              label: 'Tournament Name *',
              hint: 'e.g. Mumbai Smash 2025',
              controller: _name),
          _field(
            label: 'Organized By *',
            hint: 'Enter organizer / club / academy name',
            controller: _organizer,
          ),
        ),
        const SizedBox(height: 14),
        _field(
          label: 'Short Description *',
          hint:
              'Describe your tournament, highlights, and any special information...',
          controller: _description,
          maxLines: 4,
          maxLength: 300,
        ),
      ],
    );
  }

  Widget _banner() {
    return Material(
      color: const Color(0xFF1C1917),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _pickBanner,
        child: SizedBox(
          height: 168,
          child: Stack(
            fit: StackFit.expand,
      children: [
              if (_bannerUrl != null)
                HostedImage(source: _bannerUrl!, expand: true)
              else
                Image.asset(
                  'assets/images/live_tournament_shuttle_hero.webp',
                  fit: BoxFit.cover,
                  alignment: Alignment.centerRight,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              const DecoratedBox(
                decoration: BoxDecoration(color: Color(0x66000000)),
              ),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
            children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                        color: AppColors.surface, shape: BoxShape.circle),
                    child: const Icon(Icons.photo_camera_outlined, size: 18),
                  ),
                  const SizedBox(height: 8),
              Text(
                    _bannerUrl == null
                        ? 'Add tournament banner'
                        : 'Change banner',
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w800),
                  ),
              const Text(
                    'Recommended resolution: 1600 × 900 px',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _venueStep(bool wide) {
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
        _venueIdentity(),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _manualAddress = !_manualAddress),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add venue address manually'),
          ),
        ),
        if (_manualAddress) ...[
          VenuePlacesField(
            location: _venueAddress,
            mapsUrl: _mapsUrl,
            fieldLabel: 'Venue address',
            onPlaceSelected: (place) {
              setState(() {
                if (_venueName.text.trim().isEmpty) {
                  _venueName.text = place.mainText;
                }
              });
            },
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
    final dates = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Label('Tournament dates'),
        _pair(
          wide,
          _dateBox('Start Date', _formatDay(_startDate),
              () => _pickDate(start: true)),
          _dateBox(
              'End Date', _formatDay(_endDate), () => _pickDate(start: false)),
        ),
        const SizedBox(height: 12),
        _pair(
          true,
          _dateBox('Reporting Time', _formatTime(_reporting),
              () => _pickTime(reporting: true)),
          _dateBox('Match Start Time', _formatTime(_matchStart),
              () => _pickTime(reporting: false)),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          value: _courtCount.clamp(1, 12),
          decoration: const InputDecoration(
            labelText: 'Number of courts *',
            helperText:
                'How many courts at this venue for live scoring and the court timetable',
            border: OutlineInputBorder(),
          ),
          items: [
            for (var i = 1; i <= 12; i++)
              DropdownMenuItem(
                value: i,
                child: Text(i == 1 ? '1 court' : '$i courts'),
              ),
          ],
          onChanged: (v) {
            if (v == null) return;
            setState(() => _courtCount = v);
          },
        ),
        const SizedBox(height: 8),
        _switch(
          'Show detailed schedule',
          'Marks that you will publish a day-wise match schedule later. Turn on if players should expect a full timetable on the tournament page.',
          _detailedSchedule,
          (v) => setState(() => _detailedSchedule = v),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
        const _Label('Venue details'),
        _venuePhoto(),
        const SizedBox(height: 12),
        if (!wide) ...[details, const SizedBox(height: 8), dates] else
                  Row(
            crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
              Expanded(child: details),
              const SizedBox(width: 28),
              Expanded(child: dates),
            ],
          ),
      ],
    );
  }

  Widget _venuePhoto() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VenuePhotoStrip(
          urls: _venuePhotos,
          height: 180,
          fallbackAsset: 'assets/images/live_tournament_cover_wood.webp',
        ),
        const SizedBox(height: 8),
                  Text(
          'Recommended resolution: 1200 × 800 px. You can add up to 8 photos. More than 2 play as a slideshow.',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12.5,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (var i = 0; i < _venuePhotos.length; i++)
              Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 64,
                      height: 64,
                      child: HostedImage(source: _venuePhotos[i], expand: true),
                    ),
                  ),
                  Positioned(
                    top: -6,
                    right: -6,
                    child: Material(
                      color: const Color(0xFF111111),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => setState(() => _venuePhotos.removeAt(i)),
                        child: const Padding(
                          padding: EdgeInsets.all(3),
                          child:
                              Icon(Icons.close, size: 14, color: Colors.white),
                        ),
                      ),
                      ),
                    ),
                  ],
              ),
            OutlinedButton.icon(
              onPressed: _venuePhotos.length >= _maxVenuePhotos
                  ? null
                  : _pickVenuePhoto,
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
              label: Text(
                _venuePhotos.isEmpty ? 'Add venue photos' : 'Add another photo',
              ),
                      ),
                    ],
                  ),
                ],
    );
  }

  Widget _venueIdentity() {
    final name =
        _venueName.text.trim().isEmpty ? 'Venue name' : _venueName.text.trim();
    final address = _venueAddress.text.trim();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F6F6),
        borderRadius: BorderRadius.circular(14),
      ),
        child: Column(
          children: [
            Row(
              children: [
              const Icon(Icons.location_on_outlined, size: 18),
              const SizedBox(width: 8),
                Expanded(
                child: TextFormField(
                  controller: _venueName,
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'The Arena, Powai',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              IconButton(
                onPressed: () => setState(() {
                  _venueName.clear();
                  _venueAddress.clear();
                  _mapsUrl.clear();
                }),
                icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
          const Divider(height: 1),
          Row(
                children: [
              Icon(Icons.place_outlined,
                  size: 18, color: AppColors.textSecondary),
              const SizedBox(width: 8),
                  Expanded(
                child: Text(
                  address.isEmpty ? name : address,
                  style:
                      TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _manualAddress = true),
                child: const Text('Change'),
              ),
            ],
                  ),
                ],
              ),
    );
  }

  Widget _categoriesStep(bool wide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Label('Tournament categories'),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.tint(const Color(0xFFFFF7ED)),
            borderRadius: BorderRadius.circular(12),
          ),
              child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Icon(Icons.info_outline, size: 18, color: Color(0xFF9A3412)),
                  SizedBox(width: 8),
              Expanded(
                child: Text(
                  'You can add multiple categories\nSet event type, age group and max entries for each category.',
                    style: TextStyle(
                      fontSize: 13, height: 1.35, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
                children: [
            for (final chip in _CatChip.values)
              _Pill(
                label: _chipLabel(chip),
                selected: _chip == chip,
                onTap: () => setState(() => _chip = chip),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (wide)
          _twoColumn(
              children: [for (final draft in _categories) _categoryTile(draft)])
        else
          for (final draft in _categories) _categoryTile(draft),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _addCategory,
          icon: const Icon(Icons.add),
          label: const Text('Add Another Category'),
        ),
      ],
    );
  }

  Widget _categoryTile(_CatDraft draft) {
    final tone = _tone(draft.category);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: tone.$1, shape: BoxShape.circle),
            child: Icon(tone.$2, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(draft.category.kind.label,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                  _levelLine(draft.category),
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                      fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          _entryFeeBox(draft),
          const SizedBox(width: 12),
          _miniNumber(draft.maxEntries, 'Max Entries'),
          IconButton(
            tooltip: 'Remove',
            onPressed: () => setState(() {
              draft.dispose();
              _categories.remove(draft);
            }),
            icon: const Icon(Icons.close, size: 18, color: Color(0xFF9CA3AF)),
          ),
        ],
      ),
    );
  }

  Widget _entryFeeBox(_CatDraft draft) {
    final editing = _editingFee.contains(draft) || !draft.isFree;
    return SizedBox(
      width: 96,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!editing)
            InkWell(
              onTap: () {
                // Switch to paid entry — start empty so the host types an amount.
                _editingFee.add(draft);
                draft.fee.clear();
                setState(() {});
              },
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  'Free',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                    color: AppColors.courtDark,
                  ),
                ),
              ),
            )
          else
            Focus(
              onFocusChange: (hasFocus) {
                if (!hasFocus) {
                  // Blank / invalid amount becomes Free — never leave a nil fee.
                  draft.ensureFeeNotNil();
                  _editingFee.remove(draft);
                  setState(() {});
                }
              },
              child: TextField(
                controller: draft.fee,
                textAlign: TextAlign.right,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                autofocus: draft.fee.text.trim().isEmpty,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  isDense: true,
                  prefixText: '₹',
                  hintText: 'Amount',
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
          Text(
            'Entry Fee',
                style: const TextStyle(
              color: Color(0xFF9CA3AF),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          GestureDetector(
            onTap: () {
              if (editing && !draft.isFree) {
                draft.markFree();
                _editingFee.remove(draft);
              } else if (!editing) {
                _editingFee.add(draft);
                draft.fee.clear();
              } else {
                draft.markFree();
                _editingFee.remove(draft);
              }
              setState(() {});
            },
            child: Text(
              editing ? 'Set Free' : 'Set amount',
              style: TextStyle(
                color: AppColors.court,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniNumber(TextEditingController controller, String caption,
      {String prefix = ''}) {
    return SizedBox(
      width: 72,
              child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
                children: [
          TextField(
            controller: controller,
            textAlign: TextAlign.right,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            decoration: InputDecoration(
              isDense: true,
              prefixText: prefix.isEmpty ? null : prefix,
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
          ),
          Text(
            caption,
            style: const TextStyle(
                color: Color(0xFF9CA3AF),
                fontSize: 11,
                fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
    );
  }

  Widget _pricingStep(bool wide) {
    final settings = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Label('Payment settings'),
        const Text('Registration Deadline *',
            style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        _pair(
          true,
          _dateBox('', _formatDay(_deadlineDate), _pickDeadlineDate),
          _dateBox('', _formatTime(_deadlineTime), _pickDeadlineTime),
                  ),
                  const SizedBox(height: 14),
        _switch(
          'Allow players to withdraw',
          'On = players can withdraw themselves before your deadline (and before they are placed in the draw). Off = only you can remove them.',
          _allowWithdraw,
          (v) => setState(() => _allowWithdraw = v),
        ),
        if (_allowWithdraw) ...[
          const SizedBox(height: 8),
          const Text('Withdraw until',
              style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
          Text(
            'Last date and time players may withdraw from this tournament.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
          ),
          const SizedBox(height: 8),
          _pair(
            true,
            _dateBox('', _formatDay(_withdrawDate), _pickWithdrawDate),
            _dateBox('', _formatTime(_withdrawTime), _pickWithdrawTime),
          ),
        ],
      ],
    );
    final options = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
        const _Label('Additional options'),
        Text(
          'Turn each option on or off. On = enabled for this tournament.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        _switch(
          'Allow waitlist',
          'When a category is full, extra players can join a waitlist instead of being blocked.',
          _waitlist,
          (v) => setState(() => _waitlist = v),
        ),
        _switch(
          'Require player approval',
          'You manually approve each registration before it is confirmed. Off = anyone who pays/registers is in immediately.',
          _approval,
          (v) => setState(() => _approval = v),
        ),
        _switch(
          'Add sponsorship details',
          'Shows that this event has sponsors. Use Manage Tournament later to add sponsor names/logos.',
          _sponsorship,
          (v) => setState(() => _sponsorship = v),
        ),
        _switch(
          'Add prizes & rewards',
          'Shows that winners receive prizes. Add exact prize amounts later in Manage Tournament.',
          _prizes,
          (v) => setState(() => _prizes = v),
        ),
        _switch(
          'Add T-shirt / goodies (optional)',
          'Players are told kit or goodies are included. Off if you are not giving merchandise.',
          _goodies,
          (v) => setState(() => _goodies = v),
        ),
        _switch(
          'Live scoring on app',
          'Umpires can enter live scores in Sports1 and spectators can follow matches in real time.',
          _liveScoring,
          (v) => setState(() => _liveScoring = v),
        ),
        _switch(
          'Publish contact information',
          'Your organiser name/contact is visible on the public tournament page so players can reach you.',
          _publishContact,
          (v) => setState(() => _publishContact = v),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Label('Registration & pricing'),
                    Container(
          padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
            color: const Color(0xFFECFDF3),
                        borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                    color: Color(0xFF16A34A), shape: BoxShape.circle),
                child: const Icon(Icons.currency_rupee,
                    color: Colors.white, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                      child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                    const Text('Platform Fee',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    Text(
                      '${AppConfig.convenienceFeePercent}% platform fee will be automatically deducted from each registration.',
                      style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: Color(0xFF166534)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        const SizedBox(height: 18),
        if (!wide) ...[settings, const SizedBox(height: 18), options] else
          Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Expanded(child: settings),
              const SizedBox(width: 28),
              Expanded(child: options),
            ],
          ),
      ],
    );
  }

  Widget _reviewStep(bool wide) {
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
        const _Label('Review'),
        _reviewLine('Tournament', _name.text.trim()),
        _reviewLine('Organized by', _organizer.text.trim()),
        _reviewLine('Format', _format.label),
        _reviewLine('Description', _description.text.trim()),
        _reviewLine('Venue', _locationLine),
        _reviewLine(
          'Venue photos',
          _venuePhotos.isEmpty
              ? 'None'
              : _venuePhotos.length > 2
                  ? '${_venuePhotos.length} · slideshow'
                  : '${_venuePhotos.length}',
        ),
        _reviewLine(
            'Dates', '${_formatDay(_startDate)} – ${_formatDay(_endDate)}'),
        _reviewLine('Reporting', _formatTime(_reporting)),
        _reviewLine('Match start', _formatTime(_matchStart)),
        _reviewLine(
          'Courts',
          _courtCount == 1 ? '1 court' : '$_courtCount courts',
        ),
        _reviewLine('Registration deadline',
            '${_formatDay(_deadlineDate)} · ${_formatTime(_deadlineTime)}'),
      ],
    );
    final cats = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Label('Categories'),
        for (final draft in _categories)
          _reviewLine(
            draft.category.label,
            '${draft.feeLabel} · ${draft.maxValue} entries',
          ),
      ],
    );
    final rules = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Label('Rules & regulations'),
        Text(
          'Shown on the tournament page under Rules & guidelines. '
          'Only this text is shown — write everything players should know.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _rules,
          minLines: 5,
                    maxLines: 12,
                    textInputAction: TextInputAction.newline,
          decoration: const InputDecoration(
            hintText:
                      'Eligibility, scoring, walkovers, code of conduct, prizes…',
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
          ),
        ),
      ],
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          summary,
          const SizedBox(height: 12),
          cats,
          const SizedBox(height: 18),
          rules,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Expanded(child: summary),
            const SizedBox(width: 28),
            Expanded(child: cats),
          ],
        ),
        const SizedBox(height: 22),
        rules,
      ],
    );
  }

  Widget _reviewLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(label,
                style: TextStyle(
                    color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
          ),
          Expanded(
              child: Text(value.isEmpty ? '—' : value,
                  style: const TextStyle(fontWeight: FontWeight.w700))),
        ],
      ),
    );
  }

  Widget _bottomBar(bool wide) {
    final last = _step == _HostStep.review;
    final next = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.buttonBg,
        foregroundColor: AppColors.buttonFg,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: _next,
      child: Text(
          last
              ? (_editing ? 'Save changes' : 'Publish')
              : 'Next  →',
            style: const TextStyle(
              fontWeight: FontWeight.w800, color: Colors.white)),
    );
    final back = OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        padding: const EdgeInsets.symmetric(vertical: 16),
        side: BorderSide(color: AppColors.divider),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: _back,
      child:
          const Text('←  Back', style: TextStyle(fontWeight: FontWeight.w800)),
    );
    return Material(
      color: AppColors.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 1040 : 480),
              child: _step == _HostStep.basic
                  ? SizedBox(width: double.infinity, child: next)
                  : Row(
            children: [
                        Expanded(child: back),
                        const SizedBox(width: 12),
                        Expanded(flex: wide ? 1 : 2, child: next),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pair(bool wide, Widget a, Widget b) {
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [a, const SizedBox(height: 14), b],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 16),
        Expanded(child: b),
      ],
    );
  }

  Widget _twoColumn({required List<Widget> children}) {
    final left = <Widget>[];
    final right = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      (i.isEven ? left : right).add(children[i]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Column(children: left)),
        const SizedBox(width: 16),
        Expanded(child: Column(children: right)),
      ],
    );
  }

  Widget _field({
    required String label,
    required String hint,
    required TextEditingController controller,
    int maxLines = 1,
    int? maxLength,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
        TextField(
          controller: controller,
          maxLines: maxLines,
          maxLength: maxLength,
          decoration: _inputDecoration(hint),
        ),
      ],
    );
  }

  Widget _dateBox(String label, String value, VoidCallback onTap) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label.isNotEmpty) ...[
          Text(label,
              style:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(height: 8),
        ],
        Material(
          color: const Color(0xFFF6F6F6),
              borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              child: Row(
                children: [
                  Icon(Icons.calendar_today_outlined,
                      size: 16, color: AppColors.textSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(value,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
              ),
            ),
          ],
    );
  }

  Widget _switch(String title, String? subtitle, bool value,
      ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: value ? const Color(0xFFF3F4F6) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onChanged(!value),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
          Text(
                        title,
            style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: TextStyle(
              color: AppColors.textSecondary,
                            fontSize: 12,
                            height: 1.35,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                Text(
                        value ? 'On' : 'Off',
                  style: TextStyle(
                          fontSize: 11,
                    fontWeight: FontWeight.w800,
                          color: value
                              ? const Color(0xFF111111)
                              : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
                ),
                const SizedBox(width: 8),
                Switch.adaptive(
                  value: value,
                  activeColor: const Color(0xFF111111),
                  activeTrackColor: const Color(0xFF111111),
                  inactiveThumbColor: Colors.white,
                  inactiveTrackColor: const Color(0xFFD1D5DB),
                  onChanged: onChanged,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String? hint) {
    return InputDecoration(
      hintText: hint,
      counterText: '',
      filled: true,
      fillColor: const Color(0xFFF6F6F6),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

}

class _StepDot extends StatelessWidget {
  final int index;
  final String label;
  final bool active;
  final bool done;
  final bool wide;

  const _StepDot({
    required this.index,
    required this.label,
    required this.active,
    required this.done,
    required this.wide,
  });

  @override
  Widget build(BuildContext context) {
    final on = active || done;
    return Column(
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
      decoration: BoxDecoration(
            color: on ? const Color(0xFF111111) : const Color(0xFFE5E7EB),
            shape: BoxShape.circle,
          ),
          child: Text(
            '$index',
            style: TextStyle(
              color: on ? Colors.white : AppColors.textSecondary,
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: wide ? 88 : 58,
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: TextStyle(
              fontSize: 10,
              height: 1.15,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: active ? const Color(0xFF111111) : const Color(0xFF9CA3AF),
            ),
          ),
        ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
            child: Text(
        text.toUpperCase(),
              style: const TextStyle(
          color: Color(0xFF9CA3AF),
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Pill(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFF111111) : AppColors.surface,
      shape: StadiumBorder(
        side: BorderSide(
            color:
                selected ? const Color(0xFF111111) : const Color(0xFFE5E7EB)),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
      onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : const Color(0xFF111111),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

String _chipLabel(_CatChip chip) => switch (chip) {
      _CatChip.singles => 'Singles',
      _CatChip.doubles => 'Doubles',
      _CatChip.mixed => 'Mixed',
      _CatChip.veterans => 'Veterans',
    };

bool _matchesChip(LeaderboardCategory category, _CatChip chip) {
  return switch (chip) {
    _CatChip.singles => !category.isDoubles,
    _CatChip.doubles => category.isDoubles &&
        category.kind != CategoryEventKind.mixedDoubles &&
        category.band.family != CategoryFamily.veteran,
    _CatChip.mixed => category.kind == CategoryEventKind.mixedDoubles,
    _CatChip.veterans => category.band.family == CategoryFamily.veteran,
  };
}

String _levelLine(LeaderboardCategory category) =>
    switch (category.band.family) {
      CategoryFamily.open => 'Open',
      CategoryFamily.junior => 'Under ${category.band.age}',
      CategoryFamily.veteran => '${category.band.age}+',
    };

(Color, IconData) _tone(LeaderboardCategory category) {
  final kind = category.kind;
  if (kind == CategoryEventKind.mixedDoubles) {
    return (AppColors.court, Icons.people_alt);
  }
  if (category.band.family == CategoryFamily.veteran) {
    return (AppColors.court, Icons.people_alt);
  }
  if (kind == CategoryEventKind.womensSingles ||
      kind == CategoryEventKind.girlsSingles) {
    return (AppColors.court, Icons.person);
  }
  if (kind == CategoryEventKind.womensDoubles ||
      kind == CategoryEventKind.girlsDoubles) {
    return (AppColors.court, Icons.people_alt);
  }
  if (kind.isDoubles) return (AppColors.court, Icons.people_alt);
  return (AppColors.court, Icons.person);
}

String _formatDay(DateTime d) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}

String _formatTime(TimeOfDay time) {
  final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
  final minute = time.minute.toString().padLeft(2, '0');
  final suffix = time.period == DayPeriod.am ? 'AM' : 'PM';
  return '$hour:$minute $suffix';
}
