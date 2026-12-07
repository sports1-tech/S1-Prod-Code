const test = require('node:test');
const assert = require('node:assert');

const {
  convenienceFeePaise,
  totalAmountPaise,
  entryFeeRupees,
  combinedEntryFeeRupees,
  expectedSignature,
  isValidSignature,
  receiptFor,
  discountPaise,
  priceBreakdown,
} = require('../payments');
const { resolveCoupon, normalizeCouponCode } = require('../coupons');

test('category fee overrides the tournament fee', () => {
  const tournament = {
    entryFee: 500,
    categoryFees: { mensSingles: 800, u15BoysSingles: 0 },
  };
  assert.strictEqual(entryFeeRupees(tournament, 'mensSingles'), 800);
  assert.strictEqual(entryFeeRupees(tournament, 'u15BoysSingles'), 0);
  assert.strictEqual(entryFeeRupees(tournament, 'womensSingles'), 500);
  assert.strictEqual(entryFeeRupees({ entryFee: 400 }, ''), 400);
});

test('several categories are charged as one total', () => {
  const tournament = {
    entryFee: 500,
    categoryFees: { mensSingles: 400, mensDoubles: 600, mixedDoubles: 0 },
  };
  assert.strictEqual(
    combinedEntryFeeRupees(tournament, ['mensSingles', 'mensDoubles', 'mixedDoubles']),
    1000,
  );
  assert.strictEqual(combinedEntryFeeRupees(tournament, ['mensSingles', 'mensSingles']), 400);
  assert.strictEqual(totalAmountPaise(1000, 2.36), 102360);
});

test('convenience fee is the exact percentage, rounded up to the next paisa', () => {
  assert.strictEqual(convenienceFeePaise(1, 2.36), 3);
  assert.strictEqual(totalAmountPaise(1, 2.36), 103);
  assert.strictEqual(convenienceFeePaise(500, 2.36), 1180);
  assert.strictEqual(totalAmountPaise(500, 2.36), 51180);
  assert.strictEqual(convenienceFeePaise(0, 2.36), 0);
  assert.strictEqual(totalAmountPaise(500, 0), 50000);
});

test('signature verification accepts only the matching HMAC', () => {
  const keySecret = 'test_secret';
  const orderId = 'order_ABC';
  const paymentId = 'pay_XYZ';
  const signature = expectedSignature(orderId, paymentId, keySecret);

  assert.ok(isValidSignature({ orderId, paymentId, signature, keySecret }));
  assert.ok(!isValidSignature({ orderId, paymentId: 'pay_OTHER', signature, keySecret }));
  assert.ok(!isValidSignature({ orderId, paymentId, signature: 'deadbeef', keySecret }));
  assert.ok(!isValidSignature({ orderId, paymentId, signature: undefined, keySecret }));
});

test('emerald20 takes 20 percent off the total', async () => {
  const full = priceBreakdown(500, 2.36, 0);
  assert.strictEqual(full.grossPaise, 51180);
  assert.strictEqual(discountPaise(51180, 20), 10236);
  const priced = priceBreakdown(500, 2.36, 20);
  assert.strictEqual(priced.amountPaise, 40944);

  const applied = await resolveCoupon('emerald20', 'any-tournament');
  assert.strictEqual(applied.coupon.code, 'EMERALD20');
  assert.strictEqual(applied.coupon.percent, 20);
  assert.strictEqual(normalizeCouponCode(' emerald 20 '), 'EMERALD20');

  const city = await resolveCoupon('city15', 'T1', async () => ({
    active: true,
    percent: 15,
    allTournaments: false,
    tournamentIds: { T9: true },
  }));
  assert.strictEqual(city.error, 'This coupon does not apply to this tournament');
  const allowed = await resolveCoupon('city15', 'T9', async () => ({
    active: true,
    percent: 15,
    tournamentIds: { T9: true },
  }));
  assert.strictEqual(allowed.coupon.percent, 15);
});

test('receipt stays within the 40 character limit', () => {
  assert.ok(receiptFor('T'.repeat(80)).length <= 40);
});
