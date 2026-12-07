import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/payment_receipt_pick.dart';

/// Lets an organizer upload a UPI payment QR / barcode image (data URL).
class HostPaymentQrPicker extends StatelessWidget {
  final String? dataUrl;
  final ValueChanged<String?> onChanged;
  final bool compact;

  const HostPaymentQrPicker({
    super.key,
    required this.dataUrl,
    required this.onChanged,
    this.compact = false,
  });

  Future<void> _pick(BuildContext context) async {
    try {
      final url = await pickPaymentReceiptImage();
      if (url != null) onChanged(url);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final has = dataUrl != null && dataUrl!.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          compact ? 'Payment QR / barcode' : 'Payment QR / barcode (optional)',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: compact ? 13 : 14,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Upload the QR from PhonePe / GPay / Paytm so players can scan to pay.',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: compact ? 12 : 12.5,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 10),
        if (has) ...[
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                dataUrl!,
                height: compact ? 140 : 180,
                width: compact ? 140 : 180,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const ColoredBox(
                  color: Color(0xFFF1F5F9),
                  child: SizedBox(
                    height: 140,
                    width: 140,
                    child: Icon(Icons.broken_image_outlined),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => _pick(context),
              icon: Icon(has ? Icons.sync : Icons.qr_code_2, size: 18),
              label: Text(has ? 'Replace QR' : 'Upload QR / barcode'),
            ),
            if (has)
              TextButton(
                onPressed: () => onChanged(null),
                child: const Text('Remove'),
              ),
          ],
        ),
      ],
    );
  }
}
