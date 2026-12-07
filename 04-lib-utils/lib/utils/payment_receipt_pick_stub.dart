/// Pick a payment screenshot — stub for non-web platforms.
Future<String?> pickPaymentReceiptImage() async => null;

/// Pick up to [limit] photos and scale the long edge to [maxEdge] pixels.
Future<List<String>> pickScaledImages({
  required int maxEdge,
  int limit = 1,
}) async =>
    const [];
