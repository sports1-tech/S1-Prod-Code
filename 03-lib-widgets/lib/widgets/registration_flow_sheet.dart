import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_config.dart';
import '../models/registration_kyc.dart';
import '../models/tournament_models.dart';
import '../services/analytics_service.dart';
import '../services/payment_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/open_url.dart';
import '../utils/payment_receipt_pick.dart';
import '../utils/player_label.dart';
import '../utils/upi_payment.dart';
import '../pages/host_profile_page.dart';
import '../utils/tournament_covers.dart';
import 'cricket_registration_sheet.dart';
import 'registration_success_dialog.dart';

/// Callback to re-open the image category picker (avoids circular imports).
typedef ReviseCategoriesFn = Future<List<LeaderboardCategory>?> Function(
  List<LeaderboardCategory> current,
);

/// Tournament registration: first/middle/last name, phone, email, age (+ offline UPI or Razorpay).
class RegistrationFlow {
  RegistrationFlow._();

  static Future<bool> show(
    BuildContext context,
    Tournament tournament, {
    LeaderboardCategory? category,
    List<LeaderboardCategory>? categories,
    ReviseCategoriesFn? onReviseCategories,
  }) {
    if (tournament.isCricket) {
      return showCricketRegistration(context, tournament);
    }
    if (!tournament.acceptsRegistration) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tournament.status == TournamentStatus.live
                ? 'Registration is closed — this tournament is live.'
                : 'Registration is closed.',
          ),
        ),
      );
      return Future.value(false);
    }
    final preset = <LeaderboardCategory>[
      if (categories != null) ...categories,
      if (categories == null && category != null) category,
    ];
    unawaited(AnalyticsService.instance.logRegistrationStart(
      tournamentId: tournament.id,
      tournamentName: tournament.name,
      categoryCount: preset.length,
    ));
    return showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _RegistrationSheet(
        tournament: tournament,
        preset: preset,
        onReviseCategories: onReviseCategories,
      ),
    ).then((labels) async {
      final chosen = labels ?? const <String>[];
      if (chosen.isNotEmpty) {
        unawaited(AnalyticsService.instance.logEvent('tournament_register', {
          'tournament_id': tournament.id,
          'category_count': chosen.length,
        }));
      }
      if (chosen.isNotEmpty && context.mounted) {
        final state = AppState.instance;
        final userId = state.currentUser?.id;
        final awaiting = state.registrations.any(
          (r) =>
              r.tournamentId == tournament.id &&
              r.userId == userId &&
              chosen.contains(r.category.label) &&
              r.paymentStatus == PaymentStatus.pending,
        );
        await RegistrationSuccessDialog.show(
          context,
          tournamentName: tournament.name,
          categoryLabel: chosen.join(', '),
          awaitingPayment: awaiting,
        );
      }
      return chosen.isNotEmpty;
    });
  }
}

class _RegistrationSheet extends StatefulWidget {
  final Tournament tournament;
  final List<LeaderboardCategory> preset;
  final ReviseCategoriesFn? onReviseCategories;

  const _RegistrationSheet({
    required this.tournament,
    this.preset = const [],
    this.onReviseCategories,
  });

  @override
  State<_RegistrationSheet> createState() => _RegistrationSheetState();
}

class _RegistrationSheetState extends State<_RegistrationSheet> {
  final _formKey = GlobalKey<FormState>();
  int _step = 0;
  bool _busy = false;

  late final TextEditingController _firstName;
  late final TextEditingController _middleName;
  late final TextEditingController _lastName;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _age;
  final Set<LeaderboardCategory> _selected = {};
  final Map<LeaderboardCategory, _PartnerDraft> _partners = {};
  final _utr = TextEditingController();
  final _coupon = TextEditingController();
  String? _screenshotDataUrl;
  bool _pickingScreenshot = false;
  bool _whatsappUpdates = true;
  bool _applyingCoupon = false;
  CouponQuote? _couponQuote;
  String? _couponError;

  Tournament get t => widget.tournament;

  int get entryTotal =>
      _selected.fold(0, (sum, category) => sum + t.feeFor(category));

  bool get isPaid => entryTotal > 0;
  bool get offline => AppConfig.useOfflinePayments;
  /// Details first, then selected-categories review (+ Pay) on the last step.
  int get _stepCount => 2;

  @override
  void initState() {
    super.initState();
    final user = AppState.instance.currentUser;
    final split = PlayerLabel.splitName(user?.name ?? '');
    _firstName = TextEditingController(text: split.$1);
    _middleName = TextEditingController(text: split.$2);
    _lastName = TextEditingController(text: split.$3);
    _phone = TextEditingController();
    _email = TextEditingController(text: user?.email ?? '');
    _age = TextEditingController();
    for (final category in widget.preset) {
      if (!t.categories.contains(category) || _blocked(category)) continue;
      _selected.add(category);
      _ensurePartner(category);
    }
  }

  bool _alreadyIn(LeaderboardCategory category) {
    final userId = AppState.instance.currentUser?.id;
    if (userId == null) return false;
    return AppState.instance.isRegisteredInCategory(t.id, userId, category);
  }

  bool _full(LeaderboardCategory category) =>
      !AppState.instance.hasCategorySlot(t.id, category);

  bool _blocked(LeaderboardCategory category) =>
      _alreadyIn(category) || (_full(category) && !t.waitlistEnabled);

  void _ensurePartner(LeaderboardCategory category) {
    if (category.isDoubles) {
      _partners.putIfAbsent(category, _PartnerDraft.new);
    }
  }

  void _toggle(LeaderboardCategory category, bool on) {
    setState(() {
      if (on) {
        _selected.add(category);
        _ensurePartner(category);
      } else {
        _selected.remove(category);
      }
      _couponQuote = null;
      _couponError = null;
    });
  }

  String get _fullName => PlayerLabel.fullName(
        _firstName.text,
        _lastName.text,
        _middleName.text,
      );

  @override
  void dispose() {
    _firstName.dispose();
    _middleName.dispose();
    _lastName.dispose();
    _phone.dispose();
    _email.dispose();
    _age.dispose();
    for (final draft in _partners.values) {
      draft.dispose();
    }
    _utr.dispose();
    _coupon.dispose();
    super.dispose();
  }

  bool get _doublesPartnerValid {
    for (final category in _selected.where((c) => c.isDoubles)) {
      final draft = _partners[category];
      if (draft == null || !draft.isValid) return false;
    }
    return true;
  }

  RegistrationKyc? _buildKyc() {
    if (!_formKey.currentState!.validate()) return null;
    final age = int.tryParse(_age.text.trim());
    if (age == null) return null;
    return RegistrationKyc(
      name: _fullName,
      phone: _phone.text.trim(),
      email: _email.text.trim(),
      age: age,
      whatsappUpdates: _whatsappUpdates,
    );
  }

  Map<LeaderboardCategory, int> _paidShares(int chargedPaise) {
    final paid = [
      for (final category in _selected)
        if (t.feeFor(category) > 0) category,
    ];
    final entrySum =
        paid.fold<int>(0, (sum, category) => sum + t.feeFor(category));
    final shares = <LeaderboardCategory, int>{};
    if (entrySum <= 0) return shares;
    var used = 0;
    for (var i = 0; i < paid.length; i++) {
      final share = i == paid.length - 1
          ? chargedPaise - used
          : (chargedPaise * t.feeFor(paid[i]) / entrySum).round();
      used += share;
      shares[paid[i]] = share;
    }
    return shares;
  }

  List<String> _registerAll(
    RegistrationKyc kyc, {
    required PaymentStatus Function(int fee) statusFor,
    String? paymentId,
    String? paymentUtr,
    String? screenshot,
    int? chargedPaise,
  }) {
    final shares = chargedPaise == null
        ? const <LeaderboardCategory, int>{}
        : _paidShares(chargedPaise);
    final registered = <String>[];
    for (final category in _selected) {
      final fee = t.feeFor(category);
      final share = shares[category];
      final draft = category.isDoubles ? _partners[category] : null;
      final asWaitlist = !AppState.instance.hasCategorySlot(t.id, category);
      final ok = AppState.instance.registerWithKyc(
        tournamentId: t.id,
        kyc: kyc,
        paymentStatus: statusFor(fee),
        paymentId: fee > 0 ? paymentId : null,
        paymentUtr: fee > 0 ? paymentUtr : null,
        paymentScreenshotDataUrl: fee > 0 ? screenshot : null,
        amountPaid: share != null ? share ~/ 100 : fee,
        amountPaidPaise: share ?? 0,
        category: category,
        partnerName: draft?.fullName,
        partnerPhone: draft?.phone.text.replaceAll(RegExp(r'\D'), ''),
        partnerEmail: draft?.email.text.trim(),
      );
      if (ok) {
        registered.add(
          asWaitlist ? '${category.label} (waitlist)' : category.label,
        );
      }
    }
    return registered;
  }

  Future<void> _submit() async {
    final kyc = _buildKyc();
    if (kyc == null) return;
    if (_selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose at least one category')),
      );
      return;
    }
    if (!_doublesPartnerValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Doubles: enter partner first & last name, phone, and email',
          ),
        ),
      );
      return;
    }

    if (!isPaid) {
      final labels = _registerAll(
        kyc,
        statusFor: (_) => PaymentStatus.free,
      );
      if (!mounted) return;
      Navigator.pop(context, labels);
      return;
    }

    if (offline) {
      final utr = _utr.text.trim();
      if (utr.length < 6) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Enter the UPI transaction reference (UTR)')),
        );
        return;
      }
      if (AppState.instance.isDuplicateUtr(utr)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'This UTR is already used — check the number or contact the host'),
            backgroundColor: Color(0xFF7F1D1D),
          ),
        );
        return;
      }
      unawaited(AnalyticsService.instance.logPaymentInitiate(
        tournamentId: t.id,
        method: 'offline_upi',
        valueInr: entryTotal,
        categoryCount: _selected.length,
      ));
      final labels = _registerAll(
        kyc,
        statusFor: (fee) =>
            fee > 0 ? PaymentStatus.pending : PaymentStatus.free,
        paymentUtr: utr,
        screenshot: _screenshotDataUrl,
      );
      if (!mounted) return;
      if (labels.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not register — UTR may already be in use'),
            backgroundColor: Color(0xFF7F1D1D),
          ),
        );
        return;
      }
      Navigator.pop(context, labels);
      return;
    }

    final userId = AppState.instance.currentUser?.id;
    if (userId == null) return;
    final already = [
      for (final category in _selected)
        if (AppState.instance.isRegisteredInCategory(t.id, userId, category))
          category.label,
    ];
    if (already.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Already registered in ${already.join(', ')}'),
        ),
      );
      return;
    }

    // Save the entry before Razorpay opens. If the phone drops the page
    // while the payment app is open, the host still sees the player.
    final labels = _registerAll(
      kyc,
      statusFor: (fee) =>
          fee > 0 ? PaymentStatus.pending : PaymentStatus.free,
    );
    if (labels.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save this registration'),
          backgroundColor: Color(0xFF7F1D1D),
        ),
      );
      return;
    }
    final saved = await AppState.instance.flushRemoteWrites();
    if (!saved || !mounted) {
      _dropUnpaidCheckout(userId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save this registration. Nothing was charged.'),
          backgroundColor: Color(0xFF7F1D1D),
        ),
      );
      return;
    }

    setState(() => _busy = true);
    unawaited(AnalyticsService.instance.logPaymentInitiate(
      tournamentId: t.id,
      method: 'razorpay',
      valueInr: entryTotal,
      categoryCount: _selected.length,
    ));
    final result = await PaymentService.instance.payEntryFee(
      tournament: t,
      playerEmail: kyc.email,
      playerPhone: kyc.phone,
      playerName: kyc.name,
      categories: [for (final c in _selected) c.name],
      couponCode:
          _couponQuote?.applied == true ? _couponQuote!.couponCode : null,
    );
    if (mounted) setState(() => _busy = false);

    if (!result.success) {
      _dropUnpaidCheckout(userId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.error ?? 'Payment failed'),
          backgroundColor: const Color(0xFF7F1D1D),
        ),
      );
      return;
    }

    unawaited(AnalyticsService.instance.logPaymentSuccess(
      tournamentId: t.id,
      paymentId: result.paymentId,
      valueInr: result.amountPaise != null
          ? (result.amountPaise! / 100).round()
          : entryTotal,
    ));

    final paymentId = result.paymentId ?? '';
    AppState.instance.attachVerifiedPayment(
      tournamentId: t.id,
      paymentId: paymentId,
      categories: _selected,
    );
    if (result.couponCode != null &&
        result.couponCode!.isNotEmpty &&
        result.amountPaise != null) {
      _applyChargedShares(result.amountPaise!);
    }
    await AppState.instance.flushRemoteWrites();
    if (!mounted) return;
    Navigator.pop(context, labels);
  }

  void _dropUnpaidCheckout(String userId) {
    for (final category in _selected) {
      if (t.feeFor(category) <= 0) continue;
      AppState.instance.rejectRegistration(
        t.id,
        userId,
        category: category,
      );
    }
  }

  void _applyChargedShares(int chargedPaise) {
    final shares = _paidShares(chargedPaise);
    final userId = AppState.instance.currentUser?.id;
    if (userId == null) return;
    for (final category in _selected) {
      final share = shares[category];
      if (share == null) continue;
      final registration = AppState.instance.registrationFor(
        t.id,
        userId,
        category: category,
      );
      if (registration == null) continue;
      registration.amountPaidPaise = share;
      registration.amountPaid = share ~/ 100;
    }
  }

  Future<void> _copyText(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _copyUpi() async => _copyText(t.hostUpiId, 'UPI ID copied');

  ({int amountPaise, String reference}) _offlinePreview() {
    final user = AppState.instance.currentUser;
    final state = AppState.instance;
    if (user == null || _selected.isEmpty) {
      return (amountPaise: entryTotal * 100, reference: '');
    }
    final only = _selected.length == 1 ? _selected.first : null;
    return (
      amountPaise: only == null
          ? entryTotal * 100
          : state.previewExpectedAmountPaise(
              tournamentId: t.id,
              category: only,
            ),
      reference: state.previewPaymentReference(
        tournamentId: t.id,
        userId: user.id,
        playerName: _fullName,
      ),
    );
  }

  Future<void> _payWithUpi() async {
    if (t.hostUpiId.isEmpty) return;
    final preview = _offlinePreview();
    final uri = buildUpiPayUri(
      payeeAddress: t.hostUpiId,
      payeeName: t.organizerName,
      amountPaise: preview.amountPaise,
      transactionNote: preview.reference,
    );
    openUrl(uri);
  }

  Future<void> _pickScreenshot() async {
    setState(() => _pickingScreenshot = true);
    try {
      final dataUrl = await pickPaymentReceiptImage();
      if (!mounted) return;
      setState(() {
        _screenshotDataUrl = dataUrl;
        _pickingScreenshot = false;
      });
      if (dataUrl != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payment screenshot attached'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _pickingScreenshot = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('StateError: ', '')),
          backgroundColor: const Color(0xFF7F1D1D),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (context, scrollController) {
          return Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Register for ${t.name}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                              color: AppColors.navy,
                            ),
                          ),
                          Text(
                            _headerSubtitle(),
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _busy ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              LinearProgressIndicator(
                value: (_step + 1) / _stepCount,
                backgroundColor: AppColors.surfaceMuted,
                color: AppColors.court,
                minHeight: 3,
              ),
              Expanded(
                child: Form(
                  key: _formKey,
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                    children: [
                      if (_step == 0) ..._stepDetails(),
                      if (_step == 1) ...[
                        if (isPaid && !offline)
                          ..._checkoutPanel()
                        else ...[
                          ..._selectedReviewSection(),
                          if (isPaid) ...[
                            const SizedBox(height: 22),
                            ..._stepPayment(),
                          ],
                        ],
                      ],
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          if (_step > 0)
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.black,
                                side: const BorderSide(color: Colors.black87),
                              ),
                              onPressed:
                                  _busy ? null : () => setState(() => _step--),
                              child: const Text('Back'),
                            )
                          else
                            const SizedBox.shrink(),
                          const Spacer(),
                          if (_step < _stepCount - 1)
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.black,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: _busy
                                  ? null
                                  : () {
                                      if (_formKey.currentState!.validate()) {
                                        setState(() => _step++);
                                      }
                                    },
                              child: const Text('Continue'),
                            )
                          else
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.black,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 14,
                                ),
                              ),
                              onPressed: _busy ? null : _submit,
                              child: _busy
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(_submitLabel()),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _headerSubtitle() {
    if (_step == 0) {
      return 'Step 1 of 2 · Your details';
    }
    if (_selected.isEmpty) {
      return 'Step 2 of 2 · Confirm categories';
    }
    if (isPaid) {
      return '₹$entryTotal entry · Step 2 of 2 · Confirm & pay';
    }
    return 'Free entry · Step 2 of 2 · Confirm categories';
  }

  String _submitLabel() {
    if (_selected.isEmpty) return 'Choose a category';
    if (!isPaid) {
      return _selected.length == 1
          ? 'Register'
          : 'Register ${_selected.length} categories';
    }
    if (offline) return 'Submit payment details';
    return 'Proceed to Payment';
  }

  List<Widget> _stepDetails() {
    return [
      Text(
        'Organiser',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 16,
          color: AppColors.navy,
        ),
      ),
      const SizedBox(height: 8),
      HostOrganiserTile(
        organizerId: t.organizerId,
        organizerName: t.organizerName,
      ),
      const SizedBox(height: 22),
      Text(
        'Your details',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 16,
          color: AppColors.navy,
        ),
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _firstName,
        textCapitalization: TextCapitalization.words,
        decoration: _dec('First name *', 'Yash'),
        validator: (v) => (v == null || v.trim().isEmpty)
            ? 'First name is required'
            : null,
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _middleName,
        textCapitalization: TextCapitalization.words,
        decoration: _dec('Middle name', 'Uttam'),
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _lastName,
        textCapitalization: TextCapitalization.words,
        decoration: _dec('Last name *', 'Dubal'),
        validator: (v) =>
            (v == null || v.trim().isEmpty) ? 'Last name is required' : null,
      ),
      const SizedBox(height: 6),
      Text(
        'Shown on draws as First M Last — e.g. Yash U Dubal',
        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _phone,
        keyboardType: TextInputType.phone,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: _dec('Phone *', '10-digit mobile'),
        validator: (v) {
          final d = (v ?? '').replaceAll(RegExp(r'\D'), '');
          if (d.length != 10) return 'Enter a valid 10-digit number';
          return null;
        },
      ),
      const SizedBox(height: 8),
      CheckboxListTile(
        value: _whatsappUpdates,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        activeColor: AppColors.court,
        title: Text(
          'Send me WhatsApp updates for this tournament',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        subtitle: Text(
          'Match reminders, venue changes, and live-score links. You can leave this off.',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        onChanged: (v) => setState(() => _whatsappUpdates = v ?? false),
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        decoration: _dec('Email *', 'you@example.com'),
        validator: (v) {
          final e = (v ?? '').trim();
          if (e.isEmpty) return 'Email is required';
          if (!e.contains('@') || !e.contains('.'))
            return 'Enter a valid email';
          return null;
        },
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _age,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(2),
        ],
        decoration: _dec('Age *', 'Years'),
        validator: (v) {
          final n = int.tryParse((v ?? '').trim());
          if (n == null || n < 5 || n > 99) return 'Enter a valid age (5–99)';
          return null;
        },
      ),
    ];
  }

  List<Widget> _selectedReviewSection() {
    final ordered = [
      for (final category in t.categories)
        if (_selected.contains(category)) category,
    ];
    final doubles = ordered.where((c) => c.isDoubles).toList();
    return [
      Text(
        'Selected categories',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 16,
          color: AppColors.navy,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        isPaid
            ? 'Review before paying. Remove any category you do not want — then tap Pay.'
            : 'Review your events. Remove any you do not want before registering.',
        style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
      ),
      const SizedBox(height: 12),
      if (ordered.isEmpty)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'No categories selected. Tap Change categories to pick again.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        )
      else
        for (final category in ordered) _selectedCategoryCard(category),
      if (widget.onReviseCategories != null) ...[
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _busy ? null : _reviseCategories,
            icon: const Icon(Icons.grid_view_rounded, size: 18),
            label: const Text('Change categories'),
          ),
        ),
      ],
      for (final category in doubles) ...[
        const SizedBox(height: 16),
        _partnerFields(category, doubles),
      ],
    ];
  }

  Future<void> _reviseCategories() async {
    final revise = widget.onReviseCategories;
    if (revise == null) return;
    final current = [
      for (final category in t.categories)
        if (_selected.contains(category)) category,
    ];
    final next = await revise(current);
    if (!mounted || next == null) return;
    setState(() {
      _selected
        ..clear()
        ..addAll(
          next.where((c) => t.categories.contains(c) && !_blocked(c)),
        );
      for (final category in _selected) {
        _ensurePartner(category);
      }
      _couponQuote = null;
      _couponError = null;
    });
  }

  Widget _selectedCategoryCard(LeaderboardCategory category) {
    final fee = t.feeFor(category);
    final feeLabel = fee <= 0 ? 'Free' : '₹$fee';
    final full = _full(category);
    final waitlist = full && t.waitlistEnabled;
    final photo = TournamentCovers.forCategory(category);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            SizedBox(
              width: 72,
              height: 72,
              child: Image.asset(
                photo,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => ColoredBox(
                  color: AppColors.court.withValues(alpha: 0.15),
                  child: const Icon(Icons.sports_tennis),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.label,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      waitlist ? '$feeLabel · Waitlist' : feeLabel,
                      style: TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _toggle(category, false),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFB91C1C),
              ),
              child: const Text('Remove'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _partnerFields(
    LeaderboardCategory category,
    List<LeaderboardCategory> doubles,
  ) {
    final draft = _partners[category]!;
    final others = doubles.where((c) => c != category).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${category.label} partner',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 14,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Name, phone, and email are required for doubles',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
        ),
        if (others.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              for (final other in others)
                ActionChip(
                  label: Text('Same partner as ${other.shortLabel}'),
                  onPressed: () {
                    final source = _partners[other];
                    if (source == null) return;
                    setState(() {
                      draft.firstName.text = source.firstName.text;
                      draft.middleName.text = source.middleName.text;
                      draft.lastName.text = source.lastName.text;
                      draft.phone.text = source.phone.text;
                      draft.email.text = source.email.text;
                    });
                  },
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        TextFormField(
          controller: draft.firstName,
          textCapitalization: TextCapitalization.words,
          decoration: _dec('Partner first name *', 'Suraj'),
          validator: (v) => (v == null || v.trim().isEmpty)
              ? 'Partner first name is required'
              : null,
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: draft.middleName,
          textCapitalization: TextCapitalization.words,
          decoration: _dec('Partner middle name', 'Kumar'),
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: draft.lastName,
          textCapitalization: TextCapitalization.words,
          decoration: _dec('Partner last name *', 'Patel'),
          validator: (v) => (v == null || v.trim().isEmpty)
              ? 'Partner last name is required'
              : null,
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: draft.phone,
          keyboardType: TextInputType.phone,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: _dec('Partner phone *', '10-digit mobile'),
          validator: (v) {
            final d = (v ?? '').replaceAll(RegExp(r'\D'), '');
            if (d.length != 10) return 'Enter a valid 10-digit number';
            return null;
          },
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: draft.email,
          keyboardType: TextInputType.emailAddress,
          decoration: _dec('Partner email *', 'partner@example.com'),
          validator: (v) {
            final e = (v ?? '').trim();
            if (e.isEmpty) return 'Partner email is required';
            if (!e.contains('@') || !e.contains('.'))
              return 'Enter a valid email';
            return null;
          },
        ),
      ],
    );
  }

  List<Widget> _stepPayment() {
    if (offline) return _offlinePaymentStep();
    return _razorpayPaymentStep();
  }

  List<Widget> _offlinePaymentStep() {
    final preview = _offlinePreview();
    final amountLabel = formatUniqueEntryAmount(preview.amountPaise);
    final slot = AppState.instance.nextPaymentSlotIndex(t.id);
    final utr = _utr.text.trim();
    final duplicateUtr =
        utr.length >= 6 && AppState.instance.isDuplicateUtr(utr);

    return [
      Text(
        'Pay via UPI',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 16,
          color: AppColors.navy,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Pay the exact unique amount for your registration slot — '
        '1st player pays x.1, 2nd pays x.3, 3rd pays x.5, and so on.',
        style: TextStyle(
            color: AppColors.textSecondary, fontSize: 12.5, height: 1.4),
      ),
      const SizedBox(height: 6),
      Text(
        'You are registrant #$slot — pay exactly $amountLabel.',
        style: TextStyle(
          color: AppColors.indigo,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.court.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.court.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Send exactly',
                    style:
                        TextStyle(color: AppColors.textSecondary, fontSize: 13),
                  ),
                ),
                Text(
                  amountLabel,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 24,
                    color: AppColors.navy,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Payment note: ${preview.reference}',
              style: TextStyle(
                color: AppColors.indigo,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 12),
            if (t.hostUpiId.isEmpty)
              const Text(
                'Host has not set a UPI ID yet. Contact the organizer.',
                style: TextStyle(
                    color: AppColors.red, fontWeight: FontWeight.w600),
              )
            else ...[
              Text(
                t.hostUpiId,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                  color: AppColors.navy,
                ),
              ),
              if (t.hostPaymentQrDataUrl != null &&
                  t.hostPaymentQrDataUrl!.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Scan to pay',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      t.hostPaymentQrDataUrl!,
                      height: 180,
                      width: 180,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Text(
                        'Could not load payment QR',
                        style: TextStyle(color: AppColors.red),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: _payWithUpi,
                    icon: const Icon(Icons.account_balance_wallet, size: 18),
                    label: const Text('Pay with UPI app'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _copyUpi,
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('Copy UPI ID'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _copyText(amountLabel, 'Amount copied'),
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('Copy amount'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 16),
      Text(
        'After paying, paste the UTR from your payment app. Optionally attach a screenshot.',
        style: TextStyle(
            color: AppColors.textSecondary, fontSize: 12.5, height: 1.4),
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: _utr,
        onChanged: (_) => setState(() {}),
        decoration: _dec('UPI transaction reference (UTR) *', '12-digit UTR'),
        validator: (v) {
          final s = (v ?? '').trim();
          if (s.length < 6) return 'Enter the UTR from your payment app';
          if (AppState.instance.isDuplicateUtr(s)) {
            return 'This UTR is already registered';
          }
          return null;
        },
      ),
      if (duplicateUtr) ...[
        const SizedBox(height: 8),
        const Text(
          'This UTR is already used on sports1 — double-check the number.',
          style: TextStyle(color: AppColors.red, fontSize: 12.5),
        ),
      ],
      const SizedBox(height: 14),
      OutlinedButton.icon(
        onPressed: _pickingScreenshot ? null : _pickScreenshot,
        icon: _pickingScreenshot
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.add_a_photo_outlined, size: 18),
        label: Text(_screenshotDataUrl == null
            ? 'Attach payment screenshot'
            : 'Change screenshot'),
      ),
      if (_screenshotDataUrl != null) ...[
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            _screenshotDataUrl!,
            height: 120,
            width: double.infinity,
            fit: BoxFit.cover,
          ),
        ),
      ],
    ];
  }

  Future<void> _applyCoupon() async {
    final code = _coupon.text.trim();
    if (code.isEmpty) {
      setState(() {
        _couponQuote = null;
        _couponError = 'Enter a coupon code';
      });
      return;
    }
    setState(() {
      _applyingCoupon = true;
      _couponError = null;
    });
    try {
      final quote = await PaymentService.instance.quoteEntryFee(
        tournament: t,
        categories: [for (final c in _selected) c.name],
        couponCode: code,
      );
      if (!mounted) return;
      setState(() {
        _couponQuote = quote.applied ? quote : null;
        _couponError = quote.applied ? null : 'Coupon code is not valid';
        _applyingCoupon = false;
      });
    } on CouponException catch (e) {
      if (!mounted) return;
      setState(() {
        _couponQuote = null;
        _couponError = e.message;
        _applyingCoupon = false;
      });
    }
  }

  /// Black-and-white checkout: cart, fee breakdown, waived platform fee, coupon.
  List<Widget> _checkoutPanel() {
    final ordered = [
      for (final category in t.categories)
        if (_selected.contains(category)) category,
    ];
    final doubles = ordered.where((c) => c.isDoubles).toList();
    final conveniencePaise = AppConfig.convenienceFeePaise(entryTotal);
    final platformPaise = AppConfig.platformFeePaise(entryTotal);
    final grossPaise = entryTotal * 100 + conveniencePaise;
    final quote = _couponQuote;
    final payable =
        quote != null && quote.applied ? quote.amountPaise : grossPaise;
    final savingsPaise = AppConfig.platformFeeWaived ? platformPaise : 0;

    return [
      // Total hero
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            formatRupeesFromPaise(payable),
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w900,
              color: Colors.black,
              letterSpacing: -0.5,
              height: 1,
            ),
          ),
          const SizedBox(width: 10),
          const Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: Text(
              'Total',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6B7280),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 22),

      // Cart
      Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xFF111111),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.shopping_bag_outlined,
              size: 15,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'Categories in cart',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: Colors.black,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (ordered.isEmpty)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Text(
            'No categories selected. Tap Add category to continue.',
            style: TextStyle(color: Color(0xFF6B7280)),
          ),
        )
      else
        for (final category in ordered) _checkoutCartRow(category),
      if (widget.onReviseCategories != null) ...[
        const SizedBox(height: 4),
        TextButton.icon(
          onPressed: _busy ? null : _reviseCategories,
          style: TextButton.styleFrom(
            foregroundColor: Colors.black,
            padding: EdgeInsets.zero,
          ),
          icon: Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F6),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.black26),
            ),
            child: const Icon(Icons.add, size: 18, color: Colors.black),
          ),
          label: const Text(
            'Add category',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],

      for (final category in doubles) ...[
        const SizedBox(height: 16),
        _partnerFields(category, doubles),
      ],

      const SizedBox(height: 22),
      const Text(
        'Order details',
        style: TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: 16,
          color: Colors.black,
        ),
      ),
      const SizedBox(height: 12),
      _bwFeeRow(
        'Category registration fee',
        formatRupeesFromPaise(entryTotal * 100),
      ),
      const SizedBox(height: 8),
      _bwFeeRow(
        'Convenience fee (${AppConfig.convenienceFeePercent}%)',
        formatRupeesFromPaise(conveniencePaise),
      ),
      const SizedBox(height: 8),
      _bwFeeRow(
        'Sports1 platform fee (${AppConfig.platformFeePercent.toStringAsFixed(0)}%)',
        formatRupeesFromPaise(platformPaise),
        trailingBadge: AppConfig.platformFeeWaived
            ? const Text(
                'FREE',
                style: TextStyle(
                  color: Color(0xFF15803D),
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                ),
              )
            : null,
        strikeValue: AppConfig.platformFeeWaived,
      ),
      if (quote != null && quote.applied) ...[
        const SizedBox(height: 8),
        _bwFeeRow(
          '${quote.couponLabel} · ${quote.discountPercent}% off',
          '−${formatRupeesFromPaise(quote.discountPaise)}',
        ),
      ],
      const SizedBox(height: 14),
      const Divider(height: 1, color: Color(0xFFE5E7EB)),
      const SizedBox(height: 14),
      Row(
        children: [
          const Expanded(
            child: Text(
              'Amount payable',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 18,
                color: Colors.black,
              ),
            ),
          ),
          Text(
            formatRupeesFromPaise(payable),
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 18,
              color: Colors.black,
            ),
          ),
        ],
      ),
      if (savingsPaise > 0) ...[
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFECFDF5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF86EFAC)),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Launch offer · platform fee waived',
                  style: TextStyle(
                    color: Color(0xFF166534),
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              Text(
                formatRupeesFromPaise(savingsPaise),
                style: const TextStyle(
                  color: Color(0xFF15803D),
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'You pay only the category fee + 2.36% convenience fee. The 7% Sports1 platform fee is free during launch.',
          style: TextStyle(
            color: Color(0xFF6B7280),
            fontSize: 12,
            height: 1.35,
          ),
        ),
      ],

      const SizedBox(height: 18),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: _coupon,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                hintText: 'Coupon code',
                prefixIcon: const Icon(Icons.local_offer_outlined, size: 20),
                errorText: _couponError,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.black26),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.black26),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.black, width: 1.4),
                ),
              ),
              onChanged: (_) {
                if (_couponQuote != null || _couponError != null) {
                  setState(() {
                    _couponQuote = null;
                    _couponError = null;
                  });
                }
              },
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.black,
                side: const BorderSide(color: Colors.black87),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 16,
                ),
              ),
              onPressed: _applyingCoupon || _busy ? null : _applyCoupon,
              child: Text(
                _applyingCoupon ? '…' : 'Apply',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      const Text(
        'Secure payment via Razorpay · UPI, cards, netbanking',
        style: TextStyle(color: Color(0xFF6B7280), fontSize: 12),
      ),
    ];
  }

  Widget _checkoutCartRow(LeaderboardCategory category) {
    final fee = t.feeFor(category);
    final feeLabel = fee <= 0 ? 'Free' : '₹$fee';
    final waitlist = _full(category) && t.waitlistEnabled;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    category.label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    waitlist ? '$feeLabel · 1 entry · Waitlist' : '$feeLabel · 1 entry',
                    style: const TextStyle(
                      color: Color(0xFF6B7280),
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Remove',
              onPressed: _busy ? null : () => _toggle(category, false),
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                side: const BorderSide(color: Colors.black26),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.delete_outline, size: 20, color: Colors.black),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _razorpayPaymentStep() {
    // Offline path still uses a compact summary; online uses [_checkoutPanel].
    final feePaise = AppConfig.convenienceFeePaise(entryTotal);
    final totalPaise = entryTotal * 100 + feePaise;
    final quote = _couponQuote;
    final payable =
        quote != null && quote.applied ? quote.amountPaise : totalPaise;
    return [
      Text(
        'Payment',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 16,
          color: AppColors.navy,
        ),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            for (final category in _selected)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _feeRow(
                  category.label,
                  t.feeFor(category) <= 0 ? 'Free' : '₹${t.feeFor(category)}',
                ),
              ),
            if (feePaise > 0) ...[
              const SizedBox(height: 6),
              _feeRow('Convenience fee', formatRupeesFromPaise(feePaise)),
            ],
            if (quote != null && quote.applied) ...[
              const SizedBox(height: 6),
              _feeRow(
                '${quote.couponLabel} · ${quote.discountPercent}% off',
                '−${formatRupeesFromPaise(quote.discountPaise)}',
              ),
            ],
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Total',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  formatRupeesFromPaise(payable),
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 22,
                    color: AppColors.navy,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ];
  }

  Widget _bwFeeRow(
    String label,
    String value, {
    Widget? trailingBadge,
    bool strikeValue = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.black87,
              fontWeight: FontWeight.w600,
              fontSize: 13.5,
              height: 1.3,
            ),
          ),
        ),
        if (trailingBadge != null) ...[
          trailingBadge,
          const SizedBox(width: 8),
        ],
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
            color: strikeValue ? const Color(0xFF9CA3AF) : Colors.black,
            decoration: strikeValue ? TextDecoration.lineThrough : null,
          ),
        ),
      ],
    );
  }

  Widget _feeRow(String label, String value) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: AppColors.textSecondary)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      );

  InputDecoration _dec(String label, String? hint) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );
}

class _PartnerDraft {
  final firstName = TextEditingController();
  final middleName = TextEditingController();
  final lastName = TextEditingController();
  final phone = TextEditingController();
  final email = TextEditingController();

  String get fullName =>
      PlayerLabel.fullName(firstName.text, lastName.text, middleName.text);

  bool get isValid {
    final digits = phone.text.replaceAll(RegExp(r'\D'), '');
    final mail = email.text.trim();
    return firstName.text.trim().isNotEmpty &&
        lastName.text.trim().isNotEmpty &&
        digits.length == 10 &&
        mail.contains('@') &&
        mail.contains('.');
  }

  void dispose() {
    firstName.dispose();
    middleName.dispose();
    lastName.dispose();
    phone.dispose();
    email.dispose();
  }
}
