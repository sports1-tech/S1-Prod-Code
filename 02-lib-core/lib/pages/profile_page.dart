import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/e_certificate.dart';
import '../utils/pick_profile_image.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';
import '../widgets/participation_certificate.dart';
import '../widgets/tournament_widgets.dart';
import '../widgets/user_avatar.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: ListenableBuilder(
        listenable: AppState.instance,
        builder: (context, _) {
          final state = AppState.instance;
          final user = state.currentUser;
          if (user == null) return const SizedBox.shrink();

          final joined = {
            for (final t in state.registrations
                .where((registration) => registration.userId == user.id)
                .map((registration) =>
                    state.tournamentById(registration.tournamentId))
                .whereType<Tournament>())
              t.id: t,
          }.values.toList();
          final played = state.matches.where((match) {
            return !match.isFriendly &&
                (LiveMatch.sideContainsPlayer(match.teamA, user.name) ||
                    LiveMatch.sideContainsPlayer(match.teamB, user.name));
          }).toList()
            ..sort((a, b) => a.startTime.compareTo(b.startTime));
          final matchesByTournament = <String, List<LiveMatch>>{};
          for (final m in played) {
            matchesByTournament.putIfAbsent(m.tournamentId, () => []).add(m);
          }
          final mine = {
            for (final t in joined) t.id: t,
            for (final id in matchesByTournament.keys)
              if (state.tournamentById(id) case final Tournament t) t.id: t,
          }.values;
          final upcomingBookings = mine
              .where((t) => t.status != TournamentStatus.completed)
              .toList()
            ..sort((a, b) => a.start.compareTo(b.start));
          final pastBookings = mine
              .where((t) => t.status == TournamentStatus.completed)
              .toList()
            ..sort((a, b) => b.end.compareTo(a.end));
          List<LiveMatch> matchesIn(Tournament t) =>
              matchesByTournament[t.id] ?? const [];
          final certificates = certificatesFor(
            userId: user.id,
            accountName: user.name,
            email: user.email,
            registrations: state.registrations,
            tournamentById: state.tournamentById,
          );
          final hosted = state.organizedBy(user.id)
            ..sort((a, b) => b.start.compareTo(a.start));

          final savedPhone = user.phone?.trim() ?? '';
          final registrationPhone = state.registrations
              .where((r) => r.userId == user.id)
              .map((r) => r.kyc?.phone.trim() ?? '')
              .firstWhere((p) => p.isNotEmpty, orElse: () => '');

          return PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ProfileHeader(
                  name: user.name,
                  email: user.email,
                  initials: user.initials,
                  photoUrl: user.photoUrl,
                  bookings: joined.length,
                  hosted: hosted.length,
                  matches: played.length,
                ),
                const SizedBox(height: 16),
                _AccountEditor(
                  name: user.name,
                  email: user.email,
                  photoUrl: user.photoUrl,
                  initials: user.initials,
                  phone: savedPhone.isNotEmpty ? savedPhone : registrationPhone,
                  tournamentsPlayed: joined.length,
                ),
                const SizedBox(height: 20),
                _ProfileSection(
                  icon: Icons.workspace_premium_outlined,
                  title: 'My certificates',
                  subtitle: 'Issued when a tournament you joined has ended',
                  empty:
                      'Your certificate appears here once a tournament you registered for is completed.',
                  child: certificates.isEmpty
                      ? null
                      : Column(
                          children: [
                            for (var i = 0; i < certificates.length; i++) ...[
                              _CertificateTile(certificate: certificates[i]),
                              if (i != certificates.length - 1)
                                const Divider(height: 1),
                            ],
                          ],
                        ),
                ),
                const SizedBox(height: 16),
                _ProfileSection(
                  icon: Icons.calendar_month_outlined,
                  title: 'Upcoming Tournaments',
                  subtitle: 'Tournaments you have registered for',
                  empty: 'You have no upcoming tournaments.',
                  child: upcomingBookings.isEmpty
                      ? null
                      : _TournamentList(
                          tournaments: upcomingBookings,
                          actionLabel: 'View tournament',
                          messageOrganiser: true,
                          matchesFor: matchesIn,
                          userName: user.name,
                          registrationsFor: (t) => state.registrations
                              .where((r) =>
                                  r.tournamentId == t.id && r.userId == user.id)
                              .toList(),
                        ),
                ),
                const SizedBox(height: 16),
                _ProfileSection(
                  icon: Icons.history,
                  title: 'Past Tournaments',
                  subtitle: 'Tap a tournament to see the matches you played',
                  empty: 'Tournaments you have played will appear here.',
                  child: pastBookings.isEmpty
                      ? null
                      : Column(
                          children: [
                            for (var i = 0; i < pastBookings.length; i++)
                              _PlayedTournamentCard(
                                key: ValueKey('past-${pastBookings[i].id}'),
                                tournament: pastBookings[i],
                                matches: matchesIn(pastBookings[i]),
                                userName: user.name,
                                initiallyOpen: i == 0,
                              ),
                          ],
                        ),
                ),
                const SizedBox(height: 16),
                _ProfileSection(
                  icon: Icons.emoji_events_outlined,
                  title: 'Tournaments hosted',
                  subtitle: 'Events created and managed by you',
                  empty: 'You have not hosted a tournament yet.',
                  trailing: TextButton.icon(
                    onPressed: () => context.go('/organizer/select-sport'),
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Host tournament'),
                  ),
                  child: hosted.isEmpty
                      ? null
                      : _TournamentList(
                          tournaments: hosted,
                          actionLabel: 'Manage',
                          manage: true,
                        ),
                ),
                const SizedBox(height: 36),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AccountEditor extends StatefulWidget {
  final String name;
  final String email;
  final String? photoUrl;
  final String initials;
  final String phone;
  final int tournamentsPlayed;

  const _AccountEditor({
    required this.name,
    required this.email,
    required this.photoUrl,
    required this.initials,
    required this.phone,
    required this.tournamentsPlayed,
  });

  @override
  State<_AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends State<_AccountEditor> {
  late final TextEditingController _phone =
      TextEditingController(text: widget.phone);
  bool _saving = false;

  @override
  void didUpdateWidget(_AccountEditor old) {
    super.didUpdateWidget(old);
    if (old.phone != widget.phone && _phone.text == old.phone) {
      _phone.text = widget.phone;
    }
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final data = await pickProfileImage();
    if (!mounted || data == null) return;
    setState(() => _saving = true);
    try {
      await AppState.instance.updateMyProfile(photoUrl: data);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the photo. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _savePhone() async {
    final phone = _phone.text.replaceAll(RegExp(r'[^\d+]'), '');
    if (phone.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Enter a phone number with at least 10 digits.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await AppState.instance.updateMyProfile(phone: phone);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Phone number saved.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the phone number.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your account',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              UserAvatar(
                initials: widget.initials,
                photoUrl: widget.photoUrl,
                radius: 28,
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: _saving ? null : _pickPhoto,
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: Text(
                  widget.photoUrl == null || widget.photoUrl!.isEmpty
                      ? 'Add profile photo'
                      : 'Change photo',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _DetailRow(label: 'Name', value: widget.name),
          _DetailRow(label: 'Email', value: widget.email),
          _DetailRow(
            label: 'Tournaments played',
            value: '${widget.tournamentsPlayed}',
          ),
          const SizedBox(height: 8),
          Text(
            'Phone',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    hintText: 'Add your phone number',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _saving ? null : _savePhone,
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(
              label,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final String name;
  final String email;
  final String initials;
  final String? photoUrl;
  final int bookings;
  final int hosted;
  final int matches;

  const _ProfileHeader({
    required this.name,
    required this.email,
    required this.initials,
    this.photoUrl,
    required this.bookings,
    required this.hosted,
    required this.matches,
  });

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(24),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 650;
          final identity = Row(
            children: [
              UserAvatar(
                initials: initials,
                photoUrl: photoUrl,
                radius: 34,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      email,
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      'Google account saved to sports1',
                      style: TextStyle(
                        color: AppColors.courtDark,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          final stats = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Stat(value: '$bookings', label: 'Joined'),
              const SizedBox(width: 24),
              _Stat(value: '$hosted', label: 'Hosted'),
              const SizedBox(width: 24),
              _Stat(value: '$matches', label: 'Played'),
            ],
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                identity,
                const SizedBox(height: 22),
                stats,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: identity),
              stats,
            ],
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;

  const _Stat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w900,
            fontSize: 23,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _ProfileSection extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String empty;
  final Widget? child;
  final Widget? trailing;

  const _ProfileSection({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.empty,
    this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.court.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppColors.court, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 16),
          child ?? EmptyStateBox(empty),
        ],
      ),
    );
  }
}

class _CertificateTile extends StatelessWidget {
  final ECertificate certificate;

  const _CertificateTile({required this.certificate});

  @override
  Widget build(BuildContext context) {
    final detail = [
      certificate.issuedOn,
      if (certificate.categories.isNotEmpty) certificate.categories,
      certificate.code,
    ].join(' · ');

    return InkWell(
      onTap: () => showParticipationCertificate(context, certificate),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: ParticipationCertificate(
                certificate: certificate,
                width: 96,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    certificate.tournamentName,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    detail,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'View ›',
              style: TextStyle(
                color: AppColors.courtDark,
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TournamentList extends StatelessWidget {
  final List<Tournament> tournaments;
  final String actionLabel;
  final bool manage;
  final bool messageOrganiser;
  final List<Registration> Function(Tournament)? registrationsFor;
  final List<LiveMatch> Function(Tournament)? matchesFor;
  final String userName;

  const _TournamentList({
    required this.tournaments,
    required this.actionLabel,
    this.manage = false,
    this.messageOrganiser = false,
    this.registrationsFor,
    this.matchesFor,
    this.userName = '',
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < tournaments.length; i++) ...[
          _BookingTile(
            tournament: tournaments[i],
            actionLabel: actionLabel,
            onTap: () => context.go(
              manage
                  ? '/organizer/manage/${tournaments[i].id}'
                  : '/tournament/${tournaments[i].id}',
            ),
          ),
          if (registrationsFor != null)
            for (final r in registrationsFor!(tournaments[i]))
              _WithdrawRow(registration: r, tournament: tournaments[i]),
          if (matchesFor != null && matchesFor!(tournaments[i]).isNotEmpty)
            _TournamentMatches(
              key: ValueKey('matches-${tournaments[i].id}'),
              matches: matchesFor!(tournaments[i]),
              userName: userName,
            ),
          if (messageOrganiser)
            Padding(
              padding: const EdgeInsets.fromLTRB(56, 0, 0, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextButton.icon(
                    onPressed: () => context.go(
                      '/tournament/${tournaments[i].id}?tab=organiser',
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.courtDark,
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                    ),
                    icon: const Icon(Icons.chat_bubble_outline, size: 18),
                    label: const Text('Contact organiser'),
                  ),
                  Text(
                    'The organiser replies when they are available.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          if (i != tournaments.length - 1) const Divider(height: 1),
        ],
      ],
    );
  }
}

class _BookingTile extends StatelessWidget {
  final Tournament tournament;
  final String actionLabel;
  final VoidCallback onTap;

  const _BookingTile({
    required this.tournament,
    required this.actionLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.sports_tennis,
                color: AppColors.textPrimary,
                size: 21,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tournament.name,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${Fmt.range(tournament.start, tournament.end)} · '
                    '${tournament.location}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            StatusBadge(tournament.status),
            const SizedBox(width: 10),
            if (MediaQuery.sizeOf(context).width >= 620)
              Text(
                '$actionLabel ›',
                style: TextStyle(
                  color: AppColors.courtDark,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              )
            else
              Icon(Icons.chevron_right, color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _WithdrawRow extends StatelessWidget {
  final Registration registration;
  final Tournament tournament;

  const _WithdrawRow({required this.registration, required this.tournament});

  Future<void> _confirm(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Withdraw from tournament?'),
        content: Text(
          'You will be removed from ${registration.category.label} in '
          '${tournament.name}. Any refund follows the tournament\'s refund '
          'policy — contact the organizer for payment questions.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep registration'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.live),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Withdraw'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final error =
        await AppState.instance.withdrawRegistration(registration);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error ??
              'Withdrawn from ${registration.category.label} · ${tournament.name}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final canWithdraw = state.canWithdraw(registration);
    return Padding(
      padding: const EdgeInsets.fromLTRB(56, 0, 0, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  registration.category.label,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                if (registration.onWaitlist)
                  Text(
                    'On waitlist',
                    style: TextStyle(
                      color: const Color(0xFF1D4ED8),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                else if (canWithdraw)
                  Text(
                    'Withdraw by '
                    '${Fmt.dateTime(state.withdrawDeadline(registration)!)}',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          if (canWithdraw)
            OutlinedButton.icon(
              onPressed: () => _confirm(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.live,
                side: const BorderSide(color: AppColors.live),
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.logout, size: 16),
              label: Text(
                registration.onWaitlist
                    ? 'Leave waitlist'
                    : 'Withdraw from Tournament',
              ),
            ),
        ],
      ),
    );
  }
}

class _TournamentMatches extends StatefulWidget {
  final List<LiveMatch> matches;
  final String userName;

  const _TournamentMatches({
    super.key,
    required this.matches,
    required this.userName,
  });

  @override
  State<_TournamentMatches> createState() => _TournamentMatchesState();
}

class _TournamentMatchesState extends State<_TournamentMatches> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(56, 0, 0, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MatchesButton(
            matches: widget.matches,
            userName: widget.userName,
            open: _open,
            onTap: () => setState(() => _open = !_open),
          ),
          if (_open) ...[
            const SizedBox(height: 8),
            _MatchList(matches: widget.matches, userName: widget.userName),
          ],
        ],
      ),
    );
  }
}

String _matchSummary(List<LiveMatch> matches, String userName) {
  final finished =
      matches.where((m) => m.status == LiveMatchStatus.finished).toList();
  final wins = finished.where((m) {
    final isA = LiveMatch.sideContainsPlayer(m.teamA, userName);
    return isA ? m.gamesA > m.gamesB : m.gamesB > m.gamesA;
  }).length;
  return [
    matches.length == 1 ? '1 match' : '${matches.length} matches',
    if (finished.isNotEmpty) '$wins won · ${finished.length - wins} lost',
  ].join(' · ');
}

class _MatchesButton extends StatelessWidget {
  final List<LiveMatch> matches;
  final String userName;
  final bool open;
  final VoidCallback onTap;

  const _MatchesButton({
    required this.matches,
    required this.userName,
    required this.open,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.court.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Icon(Icons.sports_tennis,
                  color: AppColors.courtDark, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${open ? 'Hide' : 'See'} your matches · '
                  '${_matchSummary(matches, userName)}',
                  style: TextStyle(
                    color: AppColors.courtDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
              Icon(
                open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                color: AppColors.courtDark,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MatchList extends StatelessWidget {
  final List<LiveMatch> matches;
  final String userName;

  const _MatchList({required this.matches, required this.userName});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        children: [
          for (var i = 0; i < matches.length; i++) ...[
            _PlayedMatchTile(match: matches[i], userName: userName),
            if (i != matches.length - 1) const Divider(height: 1),
          ],
        ],
      ),
    );
  }
}

/// Past tournament: tapping the card shows the matches played in it.
class _PlayedTournamentCard extends StatefulWidget {
  final Tournament tournament;
  final List<LiveMatch> matches;
  final String userName;
  final bool initiallyOpen;

  const _PlayedTournamentCard({
    super.key,
    required this.tournament,
    required this.matches,
    required this.userName,
    this.initiallyOpen = false,
  });

  @override
  State<_PlayedTournamentCard> createState() => _PlayedTournamentCardState();
}

class _PlayedTournamentCardState extends State<_PlayedTournamentCard> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final t = widget.tournament;
    final matches = widget.matches;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _open ? AppColors.court : AppColors.divider,
          width: _open ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.court.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.emoji_events_outlined,
                        color: AppColors.courtDark, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          Fmt.range(t.start, t.end),
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: matches.isEmpty
                                ? AppColors.surfaceMuted
                                : AppColors.court.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            matches.isEmpty
                                ? 'No matches recorded'
                                : _matchSummary(matches, widget.userName),
                            style: TextStyle(
                              color: matches.isEmpty
                                  ? AppColors.textSecondary
                                  : AppColors.courtDark,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    _open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                    color: AppColors.courtDark,
                    size: 28,
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(2, 0, 0, 6),
                    child: Text(
                      'YOUR MATCHES',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  if (matches.isEmpty)
                    const EmptyStateBox(
                      'No matches were recorded for you in this tournament.',
                    )
                  else
                    _MatchList(matches: matches, userName: widget.userName),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PlayedMatchTile extends StatelessWidget {
  final LiveMatch match;
  final String userName;

  const _PlayedMatchTile({required this.match, required this.userName});

  @override
  Widget build(BuildContext context) {
    final isA = LiveMatch.sideContainsPlayer(match.teamA, userName);
    final opponent = isA ? match.teamB : match.teamA;
    final userGames = isA ? match.gamesA : match.gamesB;
    final opponentGames = isA ? match.gamesB : match.gamesA;
    final won = userGames > opponentGames;
    final (badge, badgeColor) = switch (match.status) {
      LiveMatchStatus.finished =>
        won ? ('W', AppColors.courtDark) : ('L', AppColors.live),
      LiveMatchStatus.live => ('LIVE', AppColors.live),
      LiveMatchStatus.upcoming => ('NEXT', AppColors.textSecondary),
    };
    final detail = [
      match.category.shortLabel,
      match.round,
      if (match.status == LiveMatchStatus.upcoming)
        Fmt.dateTime(match.startTime),
    ].where((s) => s.trim().isNotEmpty).join(' · ');

    return InkWell(
      onTap: () => context.go('/match/${match.id}'),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                badge,
                style: TextStyle(
                  color: badgeColor,
                  fontWeight: FontWeight.w900,
                  fontSize: badge.length > 1 ? 10.5 : 14,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'vs $opponent',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            if (match.status != LiveMatchStatus.upcoming)
              Text(
                '$userGames - $opponentGames',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            const SizedBox(width: 10),
            Icon(Icons.chevron_right, color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}
