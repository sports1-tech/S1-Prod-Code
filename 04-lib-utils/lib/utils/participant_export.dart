import 'dart:convert';

import '../models/registration_kyc.dart';
import '../models/tournament_models.dart';
import 'player_label.dart';

/// Confirmed (and optionally pending) registrations grouped by category,
/// in tournament / schedule order.
Map<LeaderboardCategory, List<Registration>> registrationsByCategory({
  required Tournament tournament,
  required List<Registration> registrations,
  bool confirmedOnly = true,
}) {
  final scheduled =
      tournament.publishedSchedule.map((s) => s.category).toList();
  final rest = [
    for (final c in tournament.categories)
      if (!scheduled.contains(c)) c,
  ];
  final order = <LeaderboardCategory>[
    ...scheduled,
    ...rest,
  ];
  if (order.isEmpty) {
    final seen = <LeaderboardCategory>{};
    for (final r in registrations) {
      if (seen.add(r.category)) order.add(r.category);
    }
  }

  final map = <LeaderboardCategory, List<Registration>>{};
  for (final c in order) {
    final rows = registrations
        .where((r) => r.category == c)
        .where((r) => !confirmedOnly || r.isConfirmed)
        .toList()
      ..sort((a, b) {
        final sa = a.seed ?? 9999;
        final sb = b.seed ?? 9999;
        if (sa != sb) return sa.compareTo(sb);
        return a.displayName
            .toLowerCase()
            .compareTo(b.displayName.toLowerCase());
      });
    map[c] = rows;
  }
  return map;
}

String participantExportBasename(String tournamentName) {
  final cleaned = tournamentName
      .trim()
      .replaceAll(RegExp(r'[\\/:*?"<>|]'), '')
      .replaceAll(RegExp(r'\s+'), '_');
  if (cleaned.isEmpty) return 'participants';
  return cleaned.length > 48 ? cleaned.substring(0, 48) : cleaned;
}

/// One CSV of confirmed participants, with a category column.
List<int> buildParticipantsCsvBytes({
  required Map<LeaderboardCategory, List<Registration>> byCategory,
}) {
  final buffer = StringBuffer();
  buffer.writeln('Category,#,Player,PlayerCode,Partner,PartnerCode,Seed,Status');
  for (final entry in byCategory.entries) {
    final category = '${entry.key.shortLabel} · ${entry.key.label}';
    final rows = entry.value;
    if (rows.isEmpty) {
      buffer.writeln('${_csv(category)},,No participants,,,,,,');
      continue;
    }
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      buffer.writeln(
        [
          _csv(category),
          '${i + 1}',
          _csv(PlayerLabel.format(r.playerName)),
          _csv(r.playerCode.trim()),
          _csv(
            (r.partnerName ?? '').trim().isEmpty
                ? ''
                : PlayerLabel.format(r.partnerName!),
          ),
          _csv((r.partnerCode ?? '').trim()),
          _csv(r.seed == null ? '' : 'S${r.seed}'),
          _csv(_statusLabel(r)),
        ].join(','),
      );
    }
  }
  return [0xEF, 0xBB, 0xBF, ...utf8.encode(buffer.toString())];
}

String _statusLabel(Registration r) {
  final pay = switch (r.paymentStatus) {
    PaymentStatus.pending => 'Pending payment',
    PaymentStatus.paid => 'Paid',
    PaymentStatus.free => 'Confirmed',
    PaymentStatus.failed => 'Failed',
  };
  return r.onWaitlist ? 'Waitlist · $pay' : pay;
}

String _csv(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}
