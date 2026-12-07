import '../models/registration_kyc.dart';
import '../models/tournament_models.dart';
import '../models/withdrawal_notice.dart';
import 'player_label.dart';

enum PlayerDeskTab { registrations, withdrawals, attendance, payments }

/// How the money was actually recorded. Online is a verified Razorpay
/// payment; the gateway does not tell us card versus UPI.
enum RecordedPaymentMethod { upi, cash, online, none }

class PlayerDeskRow {
  final Registration registration;
  final String entryId;
  final RecordedPaymentMethod method;
  final bool refunded;
  final WithdrawalNotice? withdrawal;

  const PlayerDeskRow({
    required this.registration,
    required this.entryId,
    required this.method,
    required this.refunded,
    this.withdrawal,
  });
}

class PlayerDeskSummary {
  final int participants;
  final int? versusPreviousPercent;
  final int collectedRupees;
  final int paidCount;
  final int withdrawalRequests;
  final int refundRupees;
  final int pendingWithdrawals;
  final int approvedWithdrawals;
  final int rejectedWithdrawals;
  final int presentCount;
  final int attendancePool;

  const PlayerDeskSummary({
    required this.participants,
    required this.versusPreviousPercent,
    required this.collectedRupees,
    required this.paidCount,
    required this.withdrawalRequests,
    required this.refundRupees,
    required this.pendingWithdrawals,
    required this.approvedWithdrawals,
    required this.rejectedWithdrawals,
    required this.presentCount,
    required this.attendancePool,
  });

  int get attendancePercent => attendancePool == 0
      ? 0
      : ((presentCount * 100) / attendancePool).round();
}

String entryIdFor(Registration registration) {
  final prefix = registration.category.shortLabel.replaceAll(' ', '');
  final code = registration.playerCode.trim();
  if (code.isNotEmpty) return '$prefix-$code';
  final tail = registration.userId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  final short = tail.length <= 4 ? tail : tail.substring(tail.length - 4);
  return '$prefix-${short.isEmpty ? 'entry' : short}';
}

RecordedPaymentMethod recordedPaymentMethod(Registration registration) {
  if (registration.paymentStatus == PaymentStatus.free ||
      registration.paymentStatus == PaymentStatus.failed) {
    return RecordedPaymentMethod.none;
  }
  if ((registration.paymentUtr ?? '').trim().isNotEmpty) {
    return RecordedPaymentMethod.upi;
  }
  final id = (registration.paymentId ?? '').trim();
  if (id.startsWith('pay_') || id.startsWith('order_')) {
    return RecordedPaymentMethod.online;
  }
  if ((registration.paymentReference ?? '').trim().isNotEmpty) {
    return RecordedPaymentMethod.upi;
  }
  if (registration.paymentStatus == PaymentStatus.paid) {
    return RecordedPaymentMethod.cash;
  }
  return RecordedPaymentMethod.none;
}

String paymentMethodLabel(RecordedPaymentMethod method) => switch (method) {
      RecordedPaymentMethod.upi => 'UPI',
      RecordedPaymentMethod.cash => 'Cash',
      RecordedPaymentMethod.online => 'Online',
      RecordedPaymentMethod.none => '—',
    };

String paymentStatusLabel(Registration registration, {required bool refunded}) {
  if (refunded && registration.paymentStatus == PaymentStatus.paid) {
    return 'Refunded';
  }
  return switch (registration.paymentStatus) {
    PaymentStatus.paid => 'Paid',
    PaymentStatus.pending => 'Pending',
    PaymentStatus.failed => 'Failed',
    PaymentStatus.free => 'Free',
  };
}

int feeRupees(Tournament tournament, Registration registration) {
  final fee = tournament.feeFor(registration.category);
  if (fee > 0) return fee;
  if (registration.displayPaidPaise > 0) {
    return registration.displayPaidPaise ~/ 100;
  }
  return registration.amountPaid;
}

int collectedRupees(Registration registration) {
  if (registration.paymentStatus != PaymentStatus.paid) return 0;
  if (registration.displayPaidPaise > 0) {
    return registration.displayPaidPaise ~/ 100;
  }
  return registration.amountPaid;
}

String rupeeText(int rupees) {
  final negative = rupees < 0;
  final digits = rupees.abs().toString();
  if (digits.length <= 3) return '${negative ? '-' : ''}₹$digits';
  final tail = digits.substring(digits.length - 3);
  var head = digits.substring(0, digits.length - 3);
  final parts = <String>[];
  while (head.length > 2) {
    parts.insert(0, head.substring(head.length - 2));
    head = head.substring(0, head.length - 2);
  }
  if (head.isNotEmpty) parts.insert(0, head);
  return '${negative ? '-' : ''}₹${parts.join(',')},$tail';
}

int? changePercent(int current, int? previous) {
  if (previous == null || previous <= 0) return null;
  return (((current - previous) / previous) * 100).round();
}

bool entryMatchesQuery(PlayerDeskRow row, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final registration = row.registration;
  final haystack = [
    registration.playerName,
    registration.displayName,
    registration.partnerName ?? '',
    registration.kyc?.phone ?? '',
    registration.partnerPhone ?? '',
    row.entryId,
    registration.playerCode,
    registration.paymentId ?? '',
    registration.paymentUtr ?? '',
  ].join(' ').toLowerCase();
  return haystack.contains(q);
}

WithdrawalNotice? withdrawalFor(
  Registration registration,
  List<WithdrawalNotice> notices,
) {
  WithdrawalNotice? found;
  for (final notice in notices) {
    if (notice.tournamentId != registration.tournamentId) continue;
    if (notice.playerId != registration.userId) continue;
    if (notice.category.isNotEmpty &&
        notice.category != registration.category.name) {
      continue;
    }
    found = notice;
  }
  return found;
}

List<PlayerDeskRow> buildPlayerDeskRows({
  required Tournament tournament,
  required List<Registration> registrations,
  required List<WithdrawalNotice> notices,
  LeaderboardCategory? category,
}) {
  final rows = <PlayerDeskRow>[];
  for (final registration in registrations) {
    if (registration.tournamentId != tournament.id) continue;
    if (registration.onWaitlist) continue;
    if (category != null && registration.category != category) continue;
    final withdrawal = withdrawalFor(registration, notices);
    rows.add(PlayerDeskRow(
      registration: registration,
      entryId: entryIdFor(registration),
      method: recordedPaymentMethod(registration),
      refunded: withdrawal?.status == WithdrawalStatus.accepted,
      withdrawal: withdrawal,
    ));
  }
  rows.sort((a, b) {
    final byName = PlayerLabel.format(a.registration.playerName)
        .toLowerCase()
        .compareTo(PlayerLabel.format(b.registration.playerName).toLowerCase());
    if (byName != 0) return byName;
    return a.entryId.compareTo(b.entryId);
  });
  return rows;
}

PlayerDeskSummary summarizePlayerDesk({
  required List<PlayerDeskRow> rows,
  required int? previousParticipantCount,
}) {
  var collected = 0;
  var paid = 0;
  var present = 0;
  var refundPaise = 0;
  var requests = 0;
  var pending = 0;
  var approved = 0;
  var rejected = 0;
  for (final row in rows) {
    collected += collectedRupees(row.registration);
    if (row.registration.paymentStatus == PaymentStatus.paid) paid++;
    if (row.registration.attendance == AttendanceStatus.present) present++;
    final notice = row.withdrawal;
    if (notice == null) continue;
    requests++;
    switch (notice.status) {
      case WithdrawalStatus.pending:
        pending++;
      case WithdrawalStatus.accepted:
        approved++;
        refundPaise += notice.amountPaidPaise;
      case WithdrawalStatus.rejected:
        rejected++;
    }
  }
  return PlayerDeskSummary(
    participants: rows.length,
    versusPreviousPercent: changePercent(rows.length, previousParticipantCount),
    collectedRupees: collected,
    paidCount: paid,
    withdrawalRequests: requests,
    refundRupees: refundPaise ~/ 100,
    pendingWithdrawals: pending,
    approvedWithdrawals: approved,
    rejectedWithdrawals: rejected,
    presentCount: present,
    attendancePool: rows.length,
  );
}

String playerDeskCsv({
  required PlayerDeskTab tab,
  required Tournament tournament,
  required List<PlayerDeskRow> rows,
}) {
  final buffer = StringBuffer();
  switch (tab) {
    case PlayerDeskTab.registrations:
      buffer.writeln(
        'Entry ID,Player,Phone,Category,Payment status,Registration fee,Attendance',
      );
      for (final row in rows) {
        final r = row.registration;
        buffer.writeln([
          _csv(row.entryId),
          _csv(PlayerLabel.format(r.playerName)),
          _csv(r.kyc?.phone ?? ''),
          _csv(r.category.label),
          _csv(paymentStatusLabel(r, refunded: row.refunded)),
          _csv(rupeeText(feeRupees(tournament, r))),
          _csv(_attendanceWord(r.attendance)),
        ].join(','));
      }
    case PlayerDeskTab.withdrawals:
      buffer.writeln(
        'Entry ID,Player,Registration fee,Requested,Status,Refund',
      );
      for (final row in rows.where((row) => row.withdrawal != null)) {
        final notice = row.withdrawal!;
        buffer.writeln([
          _csv(row.entryId),
          _csv(notice.playerName),
          _csv(rupeeText(feeRupees(tournament, row.registration))),
          _csv(notice.createdAt.toIso8601String()),
          _csv(notice.status.name),
          _csv(rupeeText(notice.amountPaidPaise ~/ 100)),
        ].join(','));
      }
    case PlayerDeskTab.attendance:
      buffer.writeln('Entry ID,Player,Phone,Attendance,Marked at');
      for (final row in rows) {
        final r = row.registration;
        buffer.writeln([
          _csv(row.entryId),
          _csv(PlayerLabel.format(r.playerName)),
          _csv(r.kyc?.phone ?? ''),
          _csv(_attendanceWord(r.attendance)),
          _csv(r.attendanceAt?.toIso8601String() ?? ''),
        ].join(','));
      }
    case PlayerDeskTab.payments:
      buffer.writeln(
        'Entry ID,Player,Amount,Status,Method,Reference,Paid at',
      );
      for (final row in rows) {
        final r = row.registration;
        buffer.writeln([
          _csv(row.entryId),
          _csv(PlayerLabel.format(r.playerName)),
          _csv(rupeeText(feeRupees(tournament, r))),
          _csv(paymentStatusLabel(r, refunded: row.refunded)),
          _csv(paymentMethodLabel(row.method)),
          _csv(r.paymentId ?? r.paymentUtr ?? ''),
          _csv(r.registeredAt.toIso8601String()),
        ].join(','));
      }
  }
  return buffer.toString();
}

String _attendanceWord(AttendanceStatus? status) => switch (status) {
      AttendanceStatus.present => 'Present',
      AttendanceStatus.absent => 'Absent',
      null => 'Not marked',
    };

String _csv(String value) {
  final cleaned = value.replaceAll('"', '""');
  return '"$cleaned"';
}
