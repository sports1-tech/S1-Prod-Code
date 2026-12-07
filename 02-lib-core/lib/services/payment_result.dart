/// Result of a tournament entry-fee payment attempt.
class PaymentResult {
  final bool success;
  final String? paymentId;
  final String? error;

  /// Amount Razorpay actually charged, in paise, after a coupon.
  final int? amountPaise;
  final String? couponCode;

  const PaymentResult._({
    required this.success,
    this.paymentId,
    this.error,
    this.amountPaise,
    this.couponCode,
  });

  factory PaymentResult.success(
    String paymentId, {
    int? amountPaise,
    String? couponCode,
  }) =>
      PaymentResult._(
        success: true,
        paymentId: paymentId,
        amountPaise: amountPaise,
        couponCode: couponCode,
      );

  factory PaymentResult.failed(String error) =>
      PaymentResult._(success: false, error: error);

  factory PaymentResult.cancelled() =>
      const PaymentResult._(success: false, error: 'Payment cancelled');
}

/// Server price for the Razorpay step, with or without a coupon.
class CouponQuote {
  final int grossPaise;
  final int discountPaise;
  final int amountPaise;
  final int discountPercent;
  final String couponCode;
  final String couponLabel;

  const CouponQuote({
    required this.grossPaise,
    required this.discountPaise,
    required this.amountPaise,
    required this.discountPercent,
    required this.couponCode,
    required this.couponLabel,
  });

  bool get applied => couponCode.isNotEmpty && discountPaise > 0;
}

class CouponException implements Exception {
  const CouponException(this.message);
  final String message;
}
