const crypto = require('crypto');

const MIN_AMOUNT_PAISE = 100;

/// Convenience fee in paise, rounded up to the next paisa so the player covers
/// the gateway charge (₹1 entry → 3 paise, ₹500 entry → ₹11.80).
function convenienceFeePaise(entryFeeRupees, feePercent) {
  if (!(entryFeeRupees > 0) || !(feePercent > 0)) return 0;
  const entryPaise = Math.round(entryFeeRupees) * 100;
  const rate = Math.round(feePercent * 100);
  if (rate <= 0) return 0;
  const numerator = entryPaise * rate;
  return Math.floor((numerator + 9999) / 10000);
}

/// Sum of the selected category fees. One checkout covers every category.
function combinedEntryFeeRupees(tournament, categories) {
  const list = [...new Set((categories || []).map((c) => String(c).trim()).filter(Boolean))];
  return list.reduce((sum, category) => sum + entryFeeRupees(tournament, category), 0);
}

function totalAmountPaise(entryFeeRupees, feePercent) {
  if (!(entryFeeRupees > 0)) return 0;
  return Math.round(entryFeeRupees) * 100 + convenienceFeePaise(entryFeeRupees, feePercent);
}

/// 20% of ₹511.80 is ₹102.36. Rounded to the nearest paisa.
function discountPaise(grossPaise, percent) {
  if (!(grossPaise > 0) || !(percent > 0)) return 0;
  return Math.round((grossPaise * percent) / 100);
}

/// Entry fee plus convenience fee, then the coupon percent off that total.
function priceBreakdown(entryFeeRupees, feePercent, discountPercent = 0) {
  const grossPaise = totalAmountPaise(entryFeeRupees, feePercent);
  const percent = discountPercent > 0 ? discountPercent : 0;
  const off = discountPaise(grossPaise, percent);
  return {
    entryFeeRupees: Math.round(entryFeeRupees) || 0,
    grossPaise,
    discountPaise: off,
    amountPaise: Math.max(0, grossPaise - off),
    discountPercent: percent,
  };
}

/// Category fee when the organizer set one, otherwise the tournament's single fee.
function entryFeeRupees(tournament, category) {
  const fees = tournament && tournament.categoryFees;
  if (
    category &&
    fees &&
    typeof fees === 'object' &&
    !Array.isArray(fees) &&
    fees[category] != null
  ) {
    const specific = Number(fees[category]);
    if (Number.isFinite(specific) && specific >= 0) return Math.round(specific);
  }
  const fallback = Number(tournament && tournament.entryFee) || 0;
  return Number.isFinite(fallback) && fallback > 0 ? Math.round(fallback) : 0;
}

function expectedSignature(orderId, paymentId, keySecret) {
  return crypto
    .createHmac('sha256', keySecret)
    .update(`${orderId}|${paymentId}`)
    .digest('hex');
}

function isValidSignature({ orderId, paymentId, signature, keySecret }) {
  if (typeof signature !== 'string' || !/^[0-9a-f]{64}$/i.test(signature)) {
    return false;
  }
  const expected = Buffer.from(expectedSignature(orderId, paymentId, keySecret), 'hex');
  const given = Buffer.from(signature, 'hex');
  return expected.length === given.length && crypto.timingSafeEqual(expected, given);
}

/// Razorpay receipts are capped at 40 characters.
function receiptFor(tournamentId, now = Date.now()) {
  return `t_${tournamentId}`.slice(0, 26) + `_${now.toString(36)}`;
}

module.exports = {
  MIN_AMOUNT_PAISE,
  convenienceFeePaise,
  totalAmountPaise,
  discountPaise,
  priceBreakdown,
  entryFeeRupees,
  combinedEntryFeeRupees,
  expectedSignature,
  isValidSignature,
  receiptFor,
};
