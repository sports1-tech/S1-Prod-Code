/// A player withdrew from a tournament — shown on the organiser dashboard.
///
/// [status] starts as [WithdrawalStatus.pending] until the organiser accepts
/// (refund approved) or rejects (refund declined).
enum WithdrawalStatus { pending, accepted, rejected }

class WithdrawalNotice {
  final String id;
  final String tournamentId;
  final String playerId;
  final String playerName;
  final String category;
  final DateTime createdAt;
  final WithdrawalStatus status;
  final String phone;
  final String email;
  final int amountPaidPaise;
  final String paymentStatus;
  final DateTime? resolvedAt;

  const WithdrawalNotice({
    required this.id,
    required this.tournamentId,
    required this.playerId,
    required this.playerName,
    required this.category,
    required this.createdAt,
    this.status = WithdrawalStatus.pending,
    this.phone = '',
    this.email = '',
    this.amountPaidPaise = 0,
    this.paymentStatus = '',
    this.resolvedAt,
  });

  bool get isPending => status == WithdrawalStatus.pending;

  String get statusLabel => switch (status) {
        WithdrawalStatus.pending => 'Awaiting decision',
        WithdrawalStatus.accepted => 'Refund approved',
        WithdrawalStatus.rejected => 'Refund declined',
      };

  static WithdrawalStatus parseStatus(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'accepted':
      case 'approved':
        return WithdrawalStatus.accepted;
      case 'rejected':
      case 'declined':
        return WithdrawalStatus.rejected;
      default:
        return WithdrawalStatus.pending;
    }
  }
}
