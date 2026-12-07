// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:js' as js;

import '../config/app_config.dart';
import '../models/tournament_models.dart';
import 'auth_service.dart';
import 'payment_result.dart';

export 'payment_result.dart';

/// Web payments — Razorpay Standard Checkout when [AppConfig.razorpayKeyId] is
/// set, otherwise a local simulation for development.
///
/// Flow: `/api/create-order` (server prices the order) → Checkout modal with
/// `order_id` → `/api/verify-payment` (server checks the HMAC signature and
/// records the payment). Only a verified payment is reported as success.
class PaymentService {
  PaymentService._();
  static final PaymentService instance = PaymentService._();

  bool get isLiveGatewayConfigured => AppConfig.razorpayKeyId.isNotEmpty;

  Future<CouponQuote> quoteEntryFee({
    required Tournament tournament,
    List<String>? categories,
    String? couponCode,
  }) async {
    final names = _categoryNames(categories, null);
    try {
      final order = await _post('/api/quote', {
        'tournamentId': tournament.id,
        if (names.isNotEmpty) 'categories': names,
        if (couponCode != null && couponCode.trim().isNotEmpty)
          'couponCode': couponCode.trim(),
      });
      return _quoteFrom(order.body);
    } on _ApiException catch (e) {
      throw CouponException(e.message);
    }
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
    final names = _categoryNames(categories, category);
    final fee = names.isEmpty
        ? tournament.entryFee
        : names.fold<int>(0, (sum, name) {
            return sum + tournament.feeFor(LeaderboardCategoryX.parse(name));
          });
    if (fee <= 0) {
      return PaymentResult.success('free');
    }

    if (!isLiveGatewayConfigured) {
      await Future<void>.delayed(const Duration(milliseconds: 800));
      return PaymentResult.success(
        'sim_${DateTime.now().millisecondsSinceEpoch}',
      );
    }

    if (js.context['sports1OpenRazorpay'] == null) {
      return PaymentResult.failed(
        'Razorpay script not loaded. Check web/index.html.',
      );
    }

    final _ApiResponse order;
    try {
      order = await _post('/api/create-order', {
        'tournamentId': tournament.id,
        if (names.isNotEmpty) 'categories': names,
        if (couponCode != null && couponCode.trim().isNotEmpty)
          'couponCode': couponCode.trim(),
      });
    } on _ApiException catch (e) {
      return PaymentResult.failed(e.message);
    }

    final orderId = order.body['order_id']?.toString() ?? '';
    final amount = order.body['amount'];
    if (orderId.isEmpty || amount is! num) {
      return PaymentResult.failed('Could not start payment — invalid order');
    }

    final checkout = await _openCheckout(
      keyId: order.body['key_id']?.toString() ?? AppConfig.razorpayKeyId,
      orderId: orderId,
      amountPaise: amount.toInt(),
      currency: order.body['currency']?.toString() ?? 'INR',
      description: [
        names.length > 1
            ? '${names.length} categories · ${tournament.name}'
            : 'Entry: ${tournament.name}',
        if ((order.body['coupon_code']?.toString() ?? '').isNotEmpty)
          order.body['coupon_code'].toString(),
      ].join(' · '),
      playerName: playerName,
      playerEmail: playerEmail,
      playerPhone: playerPhone,
    );
    if (checkout.result != null) return checkout.result!;

    try {
      await _post('/api/verify-payment', {
        'razorpay_payment_id': checkout.paymentId,
        'razorpay_order_id': checkout.orderId,
        'razorpay_signature': checkout.signature,
      });
    } on _ApiException catch (e) {
      return PaymentResult.failed(
        '${e.message}. If money was deducted, contact the host with payment '
        'ID ${checkout.paymentId}.',
      );
    }
    final quote = _quoteFrom(order.body);
    return PaymentResult.success(
      checkout.paymentId,
      amountPaise: quote.amountPaise,
      couponCode: quote.couponCode,
    );
  }

  static List<String> _categoryNames(
      List<String>? categories, String? category) {
    final names = (categories ?? const <String>[])
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
    if (names.isEmpty && category != null && category.trim().isNotEmpty) {
      names.add(category.trim());
    }
    return names;
  }

  static CouponQuote _quoteFrom(Map<String, dynamic> body) {
    int n(String key) => body[key] is num ? (body[key] as num).toInt() : 0;
    return CouponQuote(
      grossPaise: n('gross_paise'),
      discountPaise: n('discount_paise'),
      amountPaise: n('amount_paise'),
      discountPercent: n('discount_percent'),
      couponCode: body['coupon_code']?.toString() ?? '',
      couponLabel: body['coupon_label']?.toString() ?? '',
    );
  }

  Future<
      ({
        PaymentResult? result,
        String paymentId,
        String orderId,
        String signature,
      })> _openCheckout({
    required String keyId,
    required String orderId,
    required int amountPaise,
    required String currency,
    required String description,
    required String playerName,
    required String playerEmail,
    required String playerPhone,
  }) {
    final completer = Completer<
        ({
          PaymentResult? result,
          String paymentId,
          String orderId,
          String signature,
        })>();

    void finish(PaymentResult? result,
        [String paymentId = '', String orderId = '', String signature = '']) {
      if (completer.isCompleted) return;
      completer.complete((
        result: result,
        paymentId: paymentId,
        orderId: orderId,
        signature: signature,
      ));
    }

    js.context.callMethod('sports1OpenRazorpay', [
      keyId,
      orderId,
      amountPaise,
      currency,
      description,
      playerName,
      playerEmail,
      playerPhone,
      js.allowInterop(
          (String paymentId, String returnedOrderId, String signature) {
        if (paymentId.isEmpty || returnedOrderId.isEmpty || signature.isEmpty) {
          finish(PaymentResult.failed('Payment response was incomplete'));
          return;
        }
        finish(null, paymentId, returnedOrderId, signature);
      }),
      js.allowInterop((String reason) {
        finish(reason == 'dismissed'
            ? PaymentResult.cancelled()
            : PaymentResult.failed(reason));
      }),
    ]);

    return completer.future.timeout(
      const Duration(minutes: 10),
      onTimeout: () => (
        result: PaymentResult.failed('Payment timed out'),
        paymentId: '',
        orderId: '',
        signature: '',
      ),
    );
  }

  Future<_ApiResponse> _post(String path, Map<String, dynamic> body) async {
    if (!AppConfig.useFirebase) {
      throw const _ApiException('Online payments need Firebase sign-in');
    }
    final user = AuthService.instance.firebaseUser;
    if (user == null) {
      throw const _ApiException('Sign in to pay the entry fee');
    }
    final String? token;
    try {
      token = await user.getIdToken();
    } catch (_) {
      throw const _ApiException('Your session has expired — sign in again');
    }

    final html.HttpRequest request;
    try {
      request = await html.HttpRequest.request(
        '${AppConfig.apiBaseUrl}$path',
        method: 'POST',
        sendData: jsonEncode(body),
        requestHeaders: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 30));
    } on html.ProgressEvent catch (e) {
      final failed = e.target;
      if (failed is html.HttpRequest && (failed.status ?? 0) > 0) {
        throw _ApiException(_errorMessage(failed));
      }
      throw const _ApiException('Network error — check your connection');
    } on TimeoutException {
      throw const _ApiException('Payment server took too long — try again');
    }

    final decoded = _decode(request.responseText);
    if (decoded == null) {
      throw const _ApiException('Unexpected response from payment server');
    }
    return _ApiResponse(decoded);
  }

  static String _errorMessage(html.HttpRequest request) {
    final error = _decode(request.responseText)?['error']?.toString();
    if (error != null && error.isNotEmpty) return error;
    return switch (request.status) {
      401 => 'Your session has expired — sign in again',
      400 => 'Payment request was rejected',
      _ => 'Payment server error (${request.status})',
    };
  }

  static Map<String, dynamic>? _decode(String? text) {
    if (text == null || text.isEmpty) return null;
    try {
      final value = jsonDecode(text);
      return value is Map<String, dynamic> ? value : null;
    } catch (_) {
      return null;
    }
  }
}

class _ApiResponse {
  const _ApiResponse(this.body);
  final Map<String, dynamic> body;
}

class _ApiException implements Exception {
  const _ApiException(this.message);
  final String message;
}
