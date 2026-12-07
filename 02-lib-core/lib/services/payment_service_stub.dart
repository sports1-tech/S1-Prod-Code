import '../config/app_config.dart';
import '../models/tournament_models.dart';
import 'payment_result.dart';

export 'payment_result.dart';

/// Non-web: simulated payment only.
class PaymentService {
  PaymentService._();
  static final PaymentService instance = PaymentService._();

  bool get isLiveGatewayConfigured => AppConfig.razorpayKeyId.isNotEmpty;

  Future<CouponQuote> quoteEntryFee({
    required Tournament tournament,
    List<String>? categories,
    String? couponCode,
  }) async {
    throw UnsupportedError('Coupons are applied in the web checkout');
  }

  Future<PaymentResult> payEntryFee({
    required Tournament tournament,
    required String playerEmail,
    required String playerPhone,
    required String playerName,
    String? category,
    List<String>? categories,
    String? couponCode,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return PaymentResult.success(
        'sim_${DateTime.now().millisecondsSinceEpoch}');
  }
}
