const { priceBreakdown } = require('./payments');

/// Testing coupon. 20% off the total (entry fee + convenience fee) at every
/// tournament. Further coupons are read from Realtime Database at
/// `v1/coupons/{CODE}` so a new code does not need an app release:
///
///   { "active": true, "percent": 15, "allTournaments": false,
///     "tournamentIds": { "T123": true }, "label": "City Open 15" }
const BUILTIN = {
  EMERALD20: {
    percent: 20,
    allTournaments: true,
    label: 'Emerald 20',
  },
};

function normalizeCouponCode(code) {
  return String(code || '').trim().toUpperCase().replace(/\s+/g, '');
}

function allowsTournament(coupon, tournamentId) {
  if (coupon.allTournaments === true) return true;
  const ids = coupon.tournamentIds;
  if (Array.isArray(ids)) return ids.includes(tournamentId);
  return !!ids && ids[tournamentId] === true;
}

/// `readStored(code)` returns the RTDB value or null. Built-in codes win.
async function resolveCoupon(code, tournamentId, readStored) {
  const normalized = normalizeCouponCode(code);
  if (!normalized) return { coupon: null };
  const builtin = BUILTIN[normalized];
  const raw = builtin || (readStored ? await readStored(normalized) : null);
  if (!raw) return { error: 'Coupon code is not valid' };
  if (!builtin && raw.active === false) return { error: 'This coupon is no longer active' };
  const percent = Number(raw.percent);
  if (!Number.isFinite(percent) || percent <= 0 || percent > 100) {
    return { error: 'This coupon is not valid' };
  }
  const coupon = {
    code: normalized,
    percent,
    allTournaments: raw.allTournaments === true,
    tournamentIds: raw.tournamentIds,
    label: raw.label || normalized,
  };
  if (!allowsTournament(coupon, tournamentId)) {
    return { error: 'This coupon does not apply to this tournament' };
  }
  return { coupon };
}

function applyCoupon(entryFeeRupees, feePercent, coupon) {
  return priceBreakdown(entryFeeRupees, feePercent, coupon ? coupon.percent : 0);
}

module.exports = {
  BUILTIN,
  normalizeCouponCode,
  resolveCoupon,
  applyCoupon,
};
