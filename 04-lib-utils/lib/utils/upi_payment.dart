// Offline UPI helpers: unique amounts, pay links, and transaction notes.
// Builds a short note that appears in the organizer's UPI app (max ~50 chars).
String buildPaymentReference({
  required String tournamentId,
  required String userId,
  required String playerName,
}) {
  final first = playerName.trim().split(RegExp(r'\s+')).first;
  var slug = first.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (slug.isEmpty) slug = 'player';
  final tId = tournamentId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  final uSuffix = userId.length > 4 ? userId.substring(userId.length - 4) : userId;
  final note = 'SO-$tId-${slug.substring(0, slug.length.clamp(0, 8))}-$uSuffix';
  return note.length > 50 ? note.substring(0, 50) : note;
}

/// Entry fee in rupees + a unique tenth per registration order:
/// 1st player → x.1 (₹500.1), 2nd → x.3 (₹500.3), 3rd → x.5, and so on.
int computeExpectedAmountPaise({
  required int entryFeeRupee,
  required int playerSlotIndex,
  Iterable<int> usedPaiseAmounts = const [],
}) {
  final base = entryFeeRupee * 100;
  if (base <= 0) return 0;

  var slot = playerSlotIndex < 1 ? 1 : playerSlotIndex;
  final used = usedPaiseAmounts.toSet();

  while (slot <= 999) {
    // 1 → 10p, 2 → 30p, 3 → 50p … (2n−1) × 10 paise
    final suffixPaise = (2 * slot - 1) * 10;
    final candidate = base + suffixPaise;
    if (!used.contains(candidate)) return candidate;
    slot++;
  }
  return base + slot;
}

/// Display unique entry amounts as ₹500.1, ₹500.3, … when the suffix is a tenth.
String formatUniqueEntryAmount(int paise) {
  if (paise <= 0) return '₹0';
  final rupees = paise ~/ 100;
  final fraction = paise % 100;
  if (fraction == 0) return '₹$rupees';
  if (fraction % 10 == 0) {
    return '₹$rupees.${fraction ~/ 10}';
  }
  return formatRupeesFromPaise(paise);
}

String formatRupeesFromPaise(int paise) {
  if (paise <= 0) return '₹0';
  final rupees = paise ~/ 100;
  final p = paise % 100;
  if (p == 0) return '₹$rupees';
  return '₹$rupees.${p.toString().padLeft(2, '0')}';
}

double rupeesDoubleFromPaise(int paise) => paise / 100.0;

/// Standard UPI deep link — opens GPay / PhonePe / Paytm on mobile.
String buildUpiPayUri({
  required String payeeAddress,
  required String payeeName,
  required int amountPaise,
  required String transactionNote,
}) {
  final pa = Uri.encodeComponent(payeeAddress.trim());
  final pn = Uri.encodeComponent(payeeName.trim().isEmpty ? 'Organizer' : payeeName.trim());
  final am = rupeesDoubleFromPaise(amountPaise).toStringAsFixed(2);
  final tn = Uri.encodeComponent(transactionNote);
  return 'upi://pay?pa=$pa&pn=$pn&am=$am&cu=INR&tn=$tn';
}
