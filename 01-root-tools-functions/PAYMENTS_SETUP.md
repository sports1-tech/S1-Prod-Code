# Payments & KYC (sports1)

## What works today (local testing)

- **Registration KYC** — phone, DOB, city, ID type + last 4 digits, emergency contact, skill level, t-shirt size, terms.
- **Paid tournaments** — if entry fee > ₹0, player completes KYC then pays (simulated unless Razorpay key is set).
- **Host bank details** — collected when creating a paid tournament (holder name, IFSC, account number; only last 4 digits stored in app data).

## What you need for real money (India)

Use **[Razorpay](https://razorpay.com)** — it supports UPI, cards, netbanking, and **Route** (split payouts to hosts).

### 1. Razorpay account

1. Sign up at https://dashboard.razorpay.com  
2. Complete **KYC for your business** (sole prop / company)  
3. Copy **Key ID** (`rzp_test_…` for test, `rzp_live_…` for production)

### 2. Enable checkout in the app

In `lib/config/app_config.dart`:

```dart
static const String razorpayKeyId = 'rzp_test_XXXXXXXXX';
```

Rebuild and deploy. Players will see the real Razorpay modal on paid registration.

**Never** put the Key **Secret** in the Flutter app — it belongs only on a server.

### 3. Verify payments (required for production)

The app opens Razorpay Checkout from the browser. For production you **must** verify each payment on a backend before trusting it:

1. Razorpay sends `razorpay_payment_id`, `razorpay_order_id`, `razorpay_signature`  
2. Your server recomputes HMAC with the **Key Secret** and confirms the signature  
3. Only then mark registration as `paid`

Recommended: a small **Firebase Cloud Function** or Cloud Run service:

- `POST /create-order` — creates Razorpay order (amount, tournament id)  
- `POST /verify-payment` — verifies signature, writes registration to RTDB  

Until that exists, test mode works for demos but **do not go live** without verification.

### 4. Pay hosts into their bank account (Razorpay Route)

To settle entry fees to the **organizer’s bank** (not your platform account only):

1. Enable **Razorpay Route** in the dashboard  
2. Create a **Linked Account** per host (or use Route’s onboarding link)  
3. On tournament create, store the linked account id (not raw bank details in production)  
4. When a player pays, use **transfers** so the host’s share lands in their account (minus your platform fee if any)

The create-tournament form collects bank details today as a **placeholder** for that onboarding flow. In production, replace direct bank storage with Razorpay’s linked-account API.

### 5. Compliance notes

- Full Aadhaar/PAN numbers should **not** be stored in the client app — we only keep last 4 digits + type.  
- For larger events, consult a CA/lawyer on GST, TCS, and payment-aggregator rules in India.  
- Add a published **refund policy** and **privacy policy** before charging real users.

## Test flow locally

1. Create a tournament with entry fee **₹500** and bank details  
2. Open tournament → **Register** → complete KYC steps  
3. On payment step, click **Pay & register** — payment is **simulated** (no key)  
4. Registration appears with `paymentStatus: paid`

## Test flow with Razorpay test keys

1. Set `razorpayKeyId` to your test key  
2. Use Razorpay test card: `4111 1111 1111 1111`, any future expiry, any CVV  
3. Payment id should start with `pay_`
