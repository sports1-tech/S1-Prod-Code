import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/registration_kyc.dart';
import '../models/tournament_models.dart';
import '../models/withdrawal_notice.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/download_file.dart';
import '../utils/open_url.dart';
import '../utils/player_label.dart';
import '../utils/player_management_view.dart';

/// Registrations, withdrawals, attendance and payments for one tournament.
class PlayerManagementPanel extends StatefulWidget {
  final Tournament tournament;
  final int initialTab;

  const PlayerManagementPanel({
    super.key,
    required this.tournament,
    this.initialTab = 0,
  });

  @override
  State<PlayerManagementPanel> createState() => _PlayerManagementPanelState();
}

class _PlayerManagementPanelState extends State<PlayerManagementPanel> {
  late PlayerDeskTab _tab;
  LeaderboardCategory? _category;
  final _search = TextEditingController();
  int _page = 0;
  static const _pageSize = 10;

  @override
  void initState() {
    super.initState();
    _tab = PlayerDeskTab.values[widget.initialTab.clamp(0, 3)];
  }

  @override
  void didUpdateWidget(PlayerManagementPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _tab = PlayerDeskTab.values[widget.initialTab.clamp(0, 3)];
      _page = 0;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Tournament get t =>
      AppState.instance.tournamentById(widget.tournament.id) ?? widget.tournament;

  void _setTab(PlayerDeskTab tab) {
    setState(() {
      _tab = tab;
      _page = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final state = AppState.instance;
        final notices = state.withdrawals
            .where((w) => w.tournamentId == t.id)
            .toList();
        final rows = buildPlayerDeskRows(
          tournament: t,
          registrations: state.registrationsFor(t.id),
          notices: notices,
          category: _category,
        );
        final visible = rows.where((row) => entryMatchesQuery(row, _search.text)).toList();
        final tableRows = _tab == PlayerDeskTab.withdrawals
            ? visible.where((row) => row.withdrawal != null).toList()
            : visible;
        final pages = (tableRows.length / _pageSize).ceil().clamp(1, 9999);
        if (_page >= pages) _page = pages - 1;
        final start = _page * _pageSize;
        final slice = tableRows.skip(start).take(_pageSize).toList();
        final summary = summarizePlayerDesk(
          rows: visible,
          previousParticipantCount: _previousCount(state),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Player Management',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Manage registrations, payments, withdrawals and attendance.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 16),
            _cards(summary),
            const SizedBox(height: 16),
            _toolbar(tableRows.length),
            const SizedBox(height: 12),
            _tabs(),
            const SizedBox(height: 12),
            _tableCard(slice, start, tableRows.length, pages),
          ],
        );
      },
    );
  }

  int? _previousCount(AppState state) {
    final earlier = state.tournaments
        .where((other) =>
            other.organizerId == t.organizerId &&
            other.id != t.id &&
            other.start.isBefore(t.start))
        .toList()
      ..sort((a, b) => b.start.compareTo(a.start));
    if (earlier.isEmpty) return null;
    final previous = earlier.first;
    return buildPlayerDeskRows(
      tournament: previous,
      registrations: state.registrationsFor(previous.id),
      notices: state.withdrawals,
      category: _category,
    ).length;
  }

  Widget _cards(PlayerDeskSummary summary) {
    final withdrawalView = _tab == PlayerDeskTab.withdrawals;
    final cards = withdrawalView
        ? [
            _StatCard(
              tint: const Color(0xFFE8F3FC),
              icon: Icons.people_alt_outlined,
              iconColor: AppColors.brand,
              label: 'Total Participants',
              value: '${summary.participants}',
              caption: summary.versusPreviousPercent == null
                  ? 'Registered in this view'
                  : '${summary.versusPreviousPercent! >= 0 ? '+' : ''}${summary.versusPreviousPercent}% vs previous event',
            ),
            _StatCard(
              tint: const Color(0xFFFFF1F0),
              icon: Icons.logout,
              iconColor: const Color(0xFFE11D48),
              label: 'Withdrawal Requests',
              value: '${summary.withdrawalRequests}',
              caption: summary.pendingWithdrawals == 0
                  ? 'None waiting'
                  : '${summary.pendingWithdrawals} pending approval',
            ),
            _StatCard(
              tint: const Color(0xFFE9F8EF),
              icon: Icons.check_circle_outline,
              iconColor: const Color(0xFF15803D),
              label: 'Approved Withdrawals',
              value: '${summary.approvedWithdrawals}',
              caption: 'Refunds: ${rupeeText(summary.refundRupees)}',
            ),
            _StatCard(
              tint: const Color(0xFFFFF1F2),
              icon: Icons.cancel_outlined,
              iconColor: const Color(0xFFE11D48),
              label: 'Rejected Withdrawals',
              value: '${summary.rejectedWithdrawals}',
              caption: 'This tournament',
            ),
          ]
        : [
            _StatCard(
              tint: const Color(0xFFE8F3FC),
              icon: Icons.people_alt_outlined,
              iconColor: AppColors.brand,
              label: 'Participants',
              value: '${summary.participants}',
              caption: summary.versusPreviousPercent == null
                  ? 'Registered in this view'
                  : '${summary.versusPreviousPercent! >= 0 ? '+' : ''}${summary.versusPreviousPercent}% vs previous event',
            ),
            _StatCard(
              tint: const Color(0xFFFFF7E8),
              icon: Icons.payments_outlined,
              iconColor: const Color(0xFFD97706),
              label: 'Registration Fees',
              value: rupeeText(summary.collectedRupees),
              caption: 'Collected (${summary.paidCount} × paid)',
            ),
            _StatCard(
              tint: const Color(0xFFFFF1F0),
              icon: Icons.logout,
              iconColor: const Color(0xFFE11D48),
              label: 'Withdrawals',
              value: '${summary.withdrawalRequests}',
              caption: 'Refunds: ${rupeeText(summary.refundRupees)}',
            ),
            _StatCard(
              tint: const Color(0xFFE9F8EF),
              icon: Icons.how_to_reg_outlined,
              iconColor: const Color(0xFF15803D),
              label: 'Attendance',
              value: '${summary.presentCount}',
              caption: '${summary.attendancePercent}% of participants',
            ),
          ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth < 720 ? 2 : 4;
        final gaps = (columns - 1) * 12;
        final width = (constraints.maxWidth - gaps) / columns;
        // A short cell lets the caption paint over the filter row below.
        const minCardHeight = 156.0;
        final natural = width / (columns == 2 ? 1.65 : 2.15);
        final cardHeight = natural < minCardHeight ? minCardHeight : natural;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: width <= 0 ? 1.6 : width / cardHeight,
          children: cards,
        );
      },
    );
  }

  Widget _toolbar(int count) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 760;
        final filter = DropdownButtonFormField<String>(
          value: _category?.name ?? 'all',
          isExpanded: true,
          decoration: _fieldDecoration('Category'),
          items: [
            DropdownMenuItem(
              value: 'all',
              child: Text('All categories ($count)'),
            ),
            for (final category in t.categories)
              DropdownMenuItem(
                value: category.name,
                child: Text(
                  category.band.family == CategoryFamily.open
                      ? category.kind.label
                      : category.label,
                ),
              ),
          ],
          onChanged: (value) {
            setState(() {
              _category = value == null || value == 'all'
                  ? null
                  : LeaderboardCategoryX.parse(value);
              _page = 0;
            });
          },
        );
        final search = TextField(
          key: const Key('player-desk-search'),
          controller: _search,
          onChanged: (_) => setState(() => _page = 0),
          decoration: _fieldDecoration('Search player by name, phone or entry ID')
              .copyWith(
            prefixIcon: const Icon(Icons.search, size: 18),
          ),
        );
        final export = OutlinedButton.icon(
          onPressed: _export,
          icon: const Icon(Icons.download_outlined, size: 18),
          label: const Text('Download CSV'),
        );
        if (narrow) {
          return Column(
            children: [
              filter,
              const SizedBox(height: 8),
              search,
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerRight, child: export),
            ],
          );
        }
        return Row(
          children: [
            SizedBox(width: 220, child: filter),
            const SizedBox(width: 12),
            Expanded(child: search),
            const SizedBox(width: 12),
            export,
          ],
        );
      },
    );
  }

  InputDecoration _fieldDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.divider),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.divider),
      ),
    );
  }

  Widget _tabs() {
    const labels = ['Registrations', 'Withdrawals', 'Attendance', 'Payments'];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < labels.length; i++)
          ChoiceChip(
            key: Key('player-desk-tab-${PlayerDeskTab.values[i].name}'),
            label: Text(labels[i]),
            selected: _tab == PlayerDeskTab.values[i],
            showCheckmark: false,
            selectedColor: AppColors.brand,
            labelStyle: TextStyle(
              color: _tab == PlayerDeskTab.values[i]
                  ? Colors.white
                  : AppColors.navy,
              fontWeight: FontWeight.w700,
            ),
            backgroundColor: const Color(0xFFE8EEF4),
            onSelected: (_) => _setTab(PlayerDeskTab.values[i]),
          ),
      ],
    );
  }

  Widget _tableCard(List<PlayerDeskRow> slice, int start, int total, int pages) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
        boxShadow: const [
          BoxShadow(
            color: Color(0x120C2340),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth < 920 ? 920.0 : constraints.maxWidth;
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  child: Column(
                    children: [
                      _headerRow(),
                      if (slice.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(28),
                          child: Text(
                            'Nothing in this view yet.',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        )
                      else
                        for (var i = 0; i < slice.length; i++)
                          _dataRow(slice[i], start + i + 1),
                    ],
                  ),
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
            child: Row(
              children: [
                Text(
                  total == 0
                      ? 'Showing 0'
                      : 'Showing ${start + 1}–${start + slice.length} of $total',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: _page == 0 ? null : () => setState(() => _page--),
                  icon: const Icon(Icons.chevron_left),
                ),
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.brand,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${_page + 1}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (pages > 1)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text(
                      'of $pages',
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                IconButton(
                  onPressed: _page + 1 >= pages ? null : () => setState(() => _page++),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerRow() {
    final labels = switch (_tab) {
      PlayerDeskTab.registrations => const [
          '#',
          'Player Name',
          'Entry ID',
          'Payment Status',
          'Registration Fee',
          'Attendance',
          'Actions',
        ],
      PlayerDeskTab.withdrawals => const [
          '#',
          'Participant Name',
          'Entry ID',
          'Registration Fee',
          'Withdrawal Request Date',
          'Action',
        ],
      PlayerDeskTab.attendance => const [
          '#',
          'Player Name',
          'Entry ID',
          'Attendance',
          'Actions',
        ],
      PlayerDeskTab.payments => const [
          '#',
          'Player Name',
          'Entry ID',
          'Amount',
          'Payment Status',
          'Payment Method',
          'Payment Date & Time',
          'Actions',
        ],
    };
    return Container(
      color: const Color(0xFFF3F7FB),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              flex: _columnFlex(i),
              child: Text(
                labels[i],
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Attendance gives the actions column enough room for Present, Absent,
  /// call, and the reminder bell to stay on one line inside the 920px table.
  int _columnFlex(int index) {
    if (index == 0) return 1;
    if (_tab != PlayerDeskTab.attendance) return 3;
    const flexes = [1, 3, 2, 2, 4];
    return flexes[index];
  }

  Widget _dataRow(PlayerDeskRow row, int number) {
    final cells = switch (_tab) {
      PlayerDeskTab.registrations => [
          Text('$number'),
          Text(PlayerLabel.format(row.registration.playerName)),
          Text(row.entryId),
          _statusPill(paymentStatusLabel(row.registration, refunded: row.refunded)),
          Text(rupeeText(feeRupees(t, row.registration))),
          _attendancePill(row.registration.attendance),
          _registrationMenu(row),
        ],
      PlayerDeskTab.withdrawals => [
          Text('$number'),
          Text(row.withdrawal?.playerName ?? row.registration.playerName),
          Text(row.entryId),
          Text(rupeeText(feeRupees(t, row.registration))),
          Text(_when(row.withdrawal?.createdAt ?? row.registration.registeredAt)),
          _withdrawalActions(row),
        ],
      PlayerDeskTab.attendance => [
          Text('$number'),
          Text(PlayerLabel.format(row.registration.playerName)),
          Text(row.entryId),
          _attendancePill(row.registration.attendance),
          _attendanceActions(row),
        ],
      PlayerDeskTab.payments => [
          Text('$number'),
          Text(PlayerLabel.format(row.registration.playerName)),
          Text(row.entryId),
          Text(rupeeText(feeRupees(t, row.registration))),
          _statusPill(paymentStatusLabel(row.registration, refunded: row.refunded)),
          _methodLabel(row.method),
          Text(_when(row.registration.registeredAt)),
          _paymentActions(row),
        ],
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < cells.length; i++)
            Expanded(
              flex: _columnFlex(i),
              child: Align(
                alignment: Alignment.centerLeft,
                child: cells[i],
              ),
            ),
        ],
      ),
    );
  }

  Widget _registrationMenu(PlayerDeskRow row) {
    final pending = row.registration.paymentStatus == PaymentStatus.pending;
    return PopupMenuButton<String>(
      tooltip: 'Actions',
      icon: const Icon(Icons.more_horiz),
      onSelected: (action) => _registrationAction(action, row),
      itemBuilder: (context) => [
        const PopupMenuItem(value: 'edit', child: Text('Edit')),
        const PopupMenuItem(value: 'replace', child: Text('Replace')),
        if (pending) const PopupMenuItem(value: 'confirm', child: Text('Confirm payment')),
        if (pending) const PopupMenuItem(value: 'reject', child: Text('Reject payment')),
        const PopupMenuItem(value: 'delete', child: Text('Delete')),
      ],
    );
  }

  Future<void> _registrationAction(String action, PlayerDeskRow row) async {
    final registration = row.registration;
    switch (action) {
      case 'edit':
      case 'replace':
        await _editPlayer(registration, replace: action == 'replace');
      case 'confirm':
        AppState.instance.confirmRegistrationPayment(
          t.id,
          registration.userId,
          category: registration.category,
        );
      case 'reject':
        AppState.instance.rejectRegistration(
          t.id,
          registration.userId,
          category: registration.category,
        );
      case 'delete':
        final ok = await _confirm(
          'Remove ${registration.playerName}?',
          'This deletes the entry from ${registration.category.label}.',
        );
        if (ok != true) return;
        final err = AppState.instance.removeOrganizerEntrant(
          tournamentId: t.id,
          userId: registration.userId,
          category: registration.category,
        );
        if (!mounted) return;
        if (err != null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
        }
    }
  }

  Future<void> _editPlayer(Registration registration, {required bool replace}) async {
    final name = TextEditingController(text: registration.playerName);
    final partner = TextEditingController(text: registration.partnerName ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(replace ? 'Replace player' : 'Edit player'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Player name'),
            ),
            if (registration.category.isDoubles)
              TextField(
                controller: partner,
                decoration: const InputDecoration(labelText: 'Partner name'),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (saved != true || !mounted) {
      name.dispose();
      partner.dispose();
      return;
    }
    final err = AppState.instance.updateOrganizerEntrant(
      tournamentId: t.id,
      userId: registration.userId,
      category: registration.category,
      playerName: name.text,
      partnerName: partner.text,
    );
    name.dispose();
    partner.dispose();
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  Widget _withdrawalActions(PlayerDeskRow row) {
    final notice = row.withdrawal;
    if (notice == null) return const SizedBox.shrink();
    if (!notice.isPending) {
      return _statusPill(notice.status == WithdrawalStatus.accepted ? 'Accepted' : 'Rejected');
    }
    return Wrap(
      spacing: 6,
      children: [
        _actionButton(
          'Accept',
          const Color(0xFF15803D),
          Colors.white,
          () => _decide(notice, WithdrawalStatus.accepted),
        ),
        _actionButton(
          'Reject',
          Colors.white,
          const Color(0xFFE11D48),
          () => _decide(notice, WithdrawalStatus.rejected),
          border: const Color(0xFFE11D48),
        ),
      ],
    );
  }

  Future<void> _decide(WithdrawalNotice notice, WithdrawalStatus decision) async {
    final refund = rupeeText(notice.amountPaidPaise ~/ 100);
    final accept = decision == WithdrawalStatus.accepted;
    final ok = await _confirm(
      accept ? 'Accept withdrawal?' : 'Reject withdrawal?',
      accept
          ? '${notice.playerName} is owed $refund. Sports1 does not send this refund. You pay it back yourself, and the player is notified.'
          : '${notice.playerName} will be told the refund was not approved.',
    );
    if (ok != true || !mounted) return;
    final err = await AppState.instance.resolveWithdrawal(
      noticeId: notice.id,
      decision: decision,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(err ?? (accept ? 'Withdrawal accepted' : 'Withdrawal rejected'))),
    );
  }

  Widget _attendanceActions(PlayerDeskRow row) {
    final id = row.entryId;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _actionButton(
            'Present',
            const Color(0xFF15803D),
            Colors.white,
            () => _mark(row, AttendanceStatus.present),
            key: Key('player-desk-present-$id'),
          ),
          const SizedBox(width: 6),
          _actionButton(
            'Absent',
            Colors.white,
            const Color(0xFFE11D48),
            () => _mark(row, AttendanceStatus.absent),
            border: const Color(0xFFE11D48),
            key: Key('player-desk-absent-$id'),
          ),
          const SizedBox(width: 4),
          _deskIconButton(
            tooltip: 'Call',
            onPressed: () => _call(row.registration),
            icon: Icons.call,
          ),
          const SizedBox(width: 2),
          _deskIconButton(
            tooltip: 'Send reminder',
            onPressed: () => _remind(row.registration),
            icon: Icons.notifications_none,
          ),
        ],
      ),
    );
  }

  Widget _deskIconButton({
    required String tooltip,
    required VoidCallback onPressed,
    required IconData icon,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 18, color: AppColors.brand),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
    );
  }

  Future<void> _mark(PlayerDeskRow row, AttendanceStatus status) async {
    final err = await AppState.instance.setEntryAttendance(
      tournamentId: t.id,
      userId: row.registration.userId,
      category: row.registration.category,
      status: status,
    );
    if (!mounted || err == null) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
  }

  void _call(Registration registration) {
    final raw = (registration.kyc?.phone ?? registration.partnerPhone ?? '').trim();
    final digits = raw.replaceAll(RegExp(r'[^\d+]'), '');
    if (digits.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No phone number on this entry.')),
      );
      return;
    }
    openUrl('tel:$digits');
  }

  Future<void> _remind(Registration registration) async {
    final ok = await _confirm(
      'Email a reminder?',
      'This sends the check-in email to ${registration.playerName}.',
    );
    if (ok != true || !mounted) return;
    final err = await AppState.instance.sendEntryReminder(
      tournamentId: t.id,
      userId: registration.userId,
      playerName: registration.playerName,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(err ?? 'Reminder email queued.')),
    );
  }

  Widget _paymentActions(PlayerDeskRow row) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Receipt',
          onPressed: () => _receipt(row, download: true),
          icon: const Icon(Icons.receipt_long_outlined, size: 18),
        ),
        IconButton(
          tooltip: 'Transaction details',
          onPressed: () => _receipt(row, download: false),
          icon: const Icon(Icons.open_in_new, size: 18),
        ),
      ],
    );
  }

  Future<void> _receipt(PlayerDeskRow row, {required bool download}) async {
    final registration = row.registration;
    final lines = [
      'Player: ${PlayerLabel.format(registration.playerName)}',
      'Entry: ${row.entryId}',
      'Amount: ${rupeeText(feeRupees(t, registration))}',
      'Status: ${paymentStatusLabel(registration, refunded: row.refunded)}',
      'Method: ${paymentMethodLabel(row.method)}',
      if ((registration.paymentId ?? '').isNotEmpty)
        'Payment ID: ${registration.paymentId}',
      if ((registration.paymentUtr ?? '').isNotEmpty)
        'UTR: ${registration.paymentUtr}',
      'Recorded: ${_when(registration.registeredAt)}',
    ];
    if (download) {
      try {
        downloadBytes(
          filename: '${row.entryId}-receipt.txt',
          bytes: utf8.encode(lines.join('\n')),
          mimeType: 'text/plain',
        );
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not download the receipt. $error')),
        );
      }
      return;
    }
    final pending = registration.paymentStatus == PaymentStatus.pending;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(row.entryId),
        content: Text(lines.join('\n')),
        actions: [
          if (pending)
            TextButton(
              onPressed: () {
                AppState.instance.confirmRegistrationPayment(
                  t.id,
                  registration.userId,
                  category: registration.category,
                );
                Navigator.pop(ctx);
              },
              child: const Text('Confirm payment'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _export() {
    final notices = AppState.instance.withdrawals
        .where((w) => w.tournamentId == t.id)
        .toList();
    final rows = buildPlayerDeskRows(
      tournament: t,
      registrations: AppState.instance.registrationsFor(t.id),
      notices: notices,
      category: _category,
    ).where((row) => entryMatchesQuery(row, _search.text)).toList();
    final csv = playerDeskCsv(tab: _tab, tournament: t, rows: rows);
    try {
      downloadBytes(
        filename: '${t.name.trim().isEmpty ? 'players' : t.name}-${_tab.name}.csv',
        bytes: utf8.encode(csv),
        mimeType: 'text/csv',
      );
    } catch (error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not download the CSV. $error')),
      );
    }
  }

  Future<bool?> _confirm(String title, String body) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm')),
        ],
      ),
    );
  }

  Widget _statusPill(String label) {
    final paid = label == 'Paid' || label == 'Accepted';
    final bad = label == 'Failed' || label == 'Rejected' || label == 'Refunded';
    final color = paid
        ? const Color(0xFF15803D)
        : bad
            ? const Color(0xFFE11D48)
            : const Color(0xFFB45309);
    final bg = paid
        ? const Color(0xFFE9F8EF)
        : bad
            ? const Color(0xFFFFF1F2)
            : const Color(0xFFFFF7E8);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12),
      ),
    );
  }

  Widget _attendancePill(AttendanceStatus? status) {
    if (status == null) {
      return const Text('Not marked', style: TextStyle(color: AppColors.textSecondary));
    }
    final present = status == AttendanceStatus.present;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: present ? const Color(0xFFE9F8EF) : const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        present ? 'Present' : 'Absent',
        style: TextStyle(
          color: present ? const Color(0xFF15803D) : const Color(0xFFE11D48),
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _methodLabel(RecordedPaymentMethod method) {
    final icon = switch (method) {
      RecordedPaymentMethod.upi => Icons.account_balance_wallet_outlined,
      RecordedPaymentMethod.cash => Icons.payments_outlined,
      RecordedPaymentMethod.online => Icons.credit_card,
      RecordedPaymentMethod.none => Icons.remove,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppColors.brand),
        const SizedBox(width: 4),
        Text(paymentMethodLabel(method)),
      ],
    );
  }

  Widget _actionButton(
    String label,
    Color background,
    Color foreground,
    VoidCallback onPressed, {
    Color? border,
    Key? key,
  }) {
    return TextButton(
      key: key,
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: border ?? background),
        ),
      ),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
    );
  }

  String _when(DateTime value) {
    final local = value.toLocal();
    final clock = Fmt.time12(local);
    final upper = clock.replaceAll('am', 'AM').replaceAll('pm', 'PM');
    return '${Fmt.date(local)}, $upper';
  }
}

class _StatCard extends StatelessWidget {
  final Color tint;
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String caption;

  const _StatCard({
    required this.tint,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
        boxShadow: const [
          BoxShadow(color: Color(0x100C2340), blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const Spacer(),
          Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          Text(
            caption,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}
