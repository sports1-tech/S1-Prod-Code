const { onRequest } = require('firebase-functions/v2/https');
const logger = require('firebase-functions/logger');
const admin = require('firebase-admin');
const Razorpay = require('razorpay');

const {
  MIN_AMOUNT_PAISE,
  combinedEntryFeeRupees,
  isValidSignature,
  receiptFor,
} = require('./payments');
const { normalizeCouponCode, resolveCoupon, applyCoupon } = require('./coupons');

admin.initializeApp({
  databaseURL: 'https://sportsone-f3648-default-rtdb.asia-southeast1.firebasedatabase.app',
});

const ROOT = 'v1';
const CURRENCY = 'INR';

/// Tournaments whose venue or date changed. Checkout stays closed.
const REGISTRATION_CLOSED_IDS = new Set(['Thn2cz6oed4k9']);

function registrationWindowClosed(tournament) {
  const raw = tournament?.registrationCloses || tournament?.start;
  const closes = Date.parse(raw || '');
  return !Number.isNaN(closes) && Date.now() >= closes;
}

const httpOptions = {
  region: 'asia-south1',
  cors: [
    'https://sports1.co.in',
    'https://www.sports1.co.in',
    'https://sportsone-f3648.web.app',
    'https://sportsone-f3648.firebaseapp.com',
    /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/,
  ],
  maxInstances: 10,
};

class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function razorpayKeys() {
  const keyId = process.env.RAZORPAY_KEY_ID;
  const keySecret = process.env.RAZORPAY_KEY_SECRET;
  if (!keyId || !keySecret) {
    throw new HttpError(500, 'Payment gateway is not configured');
  }
  return { keyId, keySecret };
}

function feePercent() {
  const value = Number(process.env.CONVENIENCE_FEE_PERCENT ?? '2.36');
  return Number.isFinite(value) && value >= 0 ? value : 0;
}

async function requireUser(req) {
  const header = req.get('Authorization') || '';
  const match = header.match(/^Bearer (.+)$/);
  if (!match) throw new HttpError(401, 'Sign in to continue');
  try {
    return await admin.auth().verifyIdToken(match[1]);
  } catch (_) {
    throw new HttpError(401, 'Your session has expired — sign in again');
  }
}

function requirePost(req) {
  if (req.method !== 'POST') throw new HttpError(405, 'Method not allowed');
}

function requireFields(body, fields) {
  const missing = fields.filter((f) => typeof body?.[f] !== 'string' || !body[f].trim());
  if (missing.length) {
    throw new HttpError(400, `Missing required field(s): ${missing.join(', ')}`);
  }
}

/// Razorpay SDK errors carry `statusCode` and `error.description`.
function razorpayFailure(err) {
  const description = err?.error?.description || err?.message || 'Razorpay request failed';
  logger.error('Razorpay API error', { statusCode: err?.statusCode, description });
  if (err?.statusCode === 401) {
    return new HttpError(401, 'Payment gateway rejected our credentials');
  }
  return new HttpError(500, `Payment gateway error: ${description}`);
}

function handle(fn) {
  return async (req, res) => {
    try {
      requirePost(req);
      res.status(200).json(await fn(req));
    } catch (err) {
      const status = err instanceof HttpError ? err.status : 500;
      if (!(err instanceof HttpError)) logger.error('Unhandled payment error', err);
      res.status(status).json({
        error: err instanceof HttpError ? err.message : 'Something went wrong',
      });
    }
  };
}

async function readStoredCoupon(code) {
  const snap = await admin.database().ref(`${ROOT}/coupons/${code}`).get();
  return snap.exists() ? snap.val() : null;
}

/// Prices one checkout from the tournament record. The browser never sends
/// the amount. An optional coupon is applied here, or the request is rejected.
async function priceCheckout(body) {
  requireFields(body, ['tournamentId']);
  const tournamentId = body.tournamentId.trim();
  const fromList = Array.isArray(body.categories) ? body.categories : [];
  const single = typeof body.category === 'string' ? [body.category] : [];
  const categories = [...new Set(
    [...fromList, ...single]
      .filter((c) => typeof c === 'string')
      .map((c) => c.trim())
      .filter(Boolean),
  )].slice(0, 12);
  if (!categories.length) throw new HttpError(400, 'Choose at least one category');

  const snap = await admin.database().ref(`${ROOT}/tournaments/${tournamentId}`).get();
  if (!snap.exists()) throw new HttpError(400, 'Tournament not found');
  const tournament = snap.val();
  if (tournament.status !== 'upcoming' ||
      REGISTRATION_CLOSED_IDS.has(tournamentId) ||
      registrationWindowClosed(tournament)) {
    throw new HttpError(400, 'Registration is closed for this tournament');
  }
  const offered = Array.isArray(tournament.categories)
    ? tournament.categories
    : Object.values(tournament.categories || {});
  if (offered.length && categories.some((c) => !offered.includes(c))) {
    throw new HttpError(400, 'That category is not part of this tournament');
  }

  const code = normalizeCouponCode(body.couponCode);
  const resolved = code
    ? await resolveCoupon(code, tournamentId, readStoredCoupon)
    : { coupon: null };
  if (resolved.error) throw new HttpError(400, resolved.error);

  const entryFee = combinedEntryFeeRupees(tournament, categories);
  const price = applyCoupon(entryFee, feePercent(), resolved.coupon);
  if (price.amountPaise < MIN_AMOUNT_PAISE) {
    throw new HttpError(400, `Amount must be at least ${MIN_AMOUNT_PAISE} paise (₹1)`);
  }
  return { tournamentId, categories, price, coupon: resolved.coupon };
}

function pricePayload(priced) {
  const { price, coupon } = priced;
  return {
    entry_fee_rupees: price.entryFeeRupees,
    gross_paise: price.grossPaise,
    discount_paise: price.discountPaise,
    amount_paise: price.amountPaise,
    discount_percent: price.discountPercent,
    coupon_code: coupon ? coupon.code : '',
    coupon_label: coupon ? coupon.label : '',
  };
}

/// POST /api/quote  { tournamentId, categories, couponCode? }
/// Shows the total before Razorpay opens. Does not create an order.
exports.quotePrice = onRequest(httpOptions, handle(async (req) => {
  await requireUser(req);
  return pricePayload(await priceCheckout(req.body || {}));
}));

/// POST /api/create-order  { tournamentId, categories?: string[], couponCode?: string }
///
/// The amount is the category fees plus the convenience fee, minus a valid
/// coupon, computed here — never taken from the browser.
exports.createOrder = onRequest(httpOptions, handle(async (req) => {
  const user = await requireUser(req);
  const { tournamentId, categories, price, coupon } = await priceCheckout(req.body || {});
  const amount = price.amountPaise;

  const { keyId, keySecret } = razorpayKeys();
  const razorpay = new Razorpay({ key_id: keyId, key_secret: keySecret });
  let order;
  try {
    order = await razorpay.orders.create({
      amount,
      currency: CURRENCY,
      receipt: receiptFor(tournamentId),
      notes: {
        tournamentId,
        userId: user.uid,
        email: user.email || '',
        category: categories.join(',').slice(0, 250),
        entryFeeRupees: String(price.entryFeeRupees),
        couponCode: coupon ? coupon.code : '',
        discountPercent: String(price.discountPercent),
        discountPaise: String(price.discountPaise),
        grossPaise: String(price.grossPaise),
      },
    });
  } catch (err) {
    throw razorpayFailure(err);
  }

  return {
    order_id: order.id,
    amount: order.amount,
    currency: order.currency,
    key_id: keyId,
    ...pricePayload({ price, coupon }),
  };
}));

/// POST /api/verify-payment  { razorpay_order_id, razorpay_payment_id, razorpay_signature }
///
/// Recomputes HMAC-SHA256(order_id|payment_id) with the key secret. Only on a
/// match is `v1/payments/{paymentId}` written — database rules require that
/// record before a registration may be marked paid.
exports.verifyPayment = onRequest(httpOptions, handle(async (req) => {
  const user = await requireUser(req);
  const body = req.body || {};
  requireFields(body, ['razorpay_order_id', 'razorpay_payment_id', 'razorpay_signature']);
  const orderId = body.razorpay_order_id.trim();
  const paymentId = body.razorpay_payment_id.trim();
  const signature = body.razorpay_signature.trim();

  const { keyId, keySecret } = razorpayKeys();
  if (!isValidSignature({ orderId, paymentId, signature, keySecret })) {
    logger.warn('Signature mismatch', { orderId, paymentId, uid: user.uid });
    throw new HttpError(400, 'Payment verification failed — signature mismatch');
  }
  if (!/^pay_[A-Za-z0-9]+$/.test(paymentId)) {
    throw new HttpError(400, 'Invalid payment id');
  }

  const razorpay = new Razorpay({ key_id: keyId, key_secret: keySecret });
  let order;
  try {
    order = await razorpay.orders.fetch(orderId);
  } catch (err) {
    throw razorpayFailure(err);
  }
  const notes = order.notes || {};
  if (notes.userId !== user.uid) {
    throw new HttpError(400, 'This payment belongs to a different account');
  }

  const record = {
    orderId,
    paymentId,
    userId: user.uid,
    tournamentId: notes.tournamentId || '',
    category: notes.category || '',
    categories: notes.category || '',
    couponCode: notes.couponCode || '',
    discountPaise: Number(notes.discountPaise) || 0,
    amountPaise: order.amount,
    currency: order.currency,
    status: 'verified',
    verifiedAt: admin.database.ServerValue.TIMESTAMP,
  };
  const ref = admin.database().ref(`${ROOT}/payments/${paymentId}`);
  await ref.transaction((existing) => existing || record);

  return {
    verified: true,
    payment_id: paymentId,
    order_id: orderId,
    tournament_id: record.tournamentId,
    amount: order.amount,
  };
}));

Object.assign(exports, require('./notifications'));
Object.assign(exports, require('./seo'));
Object.assign(exports, require('./share_page'));
