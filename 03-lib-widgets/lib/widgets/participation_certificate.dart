import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';
import '../utils/download_file.dart';
import '../utils/e_certificate.dart';
import '../utils/open_url.dart';
import '../utils/share_file.dart';
import 'brand_logo.dart';

const _ink = Color(0xFF111111);
const _teal = Color(0xFF111111);
const _muted = Color(0xFF6B7280);
const _frame = Color(0xFF111111);

/// Landscape 16:9 participation certificate (same art as before, wide format).
class ParticipationCertificate extends StatelessWidget {
  final ECertificate certificate;
  final double width;

  const ParticipationCertificate({
    super.key,
    required this.certificate,
    this.width = 560,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: width * 9 / 16,
      child: FittedBox(
        child: _CertificateArt(certificate: certificate),
      ),
    );
  }
}

class _CertificateArt extends StatelessWidget {
  final ECertificate certificate;

  const _CertificateArt({required this.certificate});

  @override
  Widget build(BuildContext context) {
    final nameSize = certificate.playerName.length > 22 ? 26.0 : 34.0;
    final detail = [
      if (certificate.issuedOn.isNotEmpty) certificate.issuedOn,
      if (certificate.place.isNotEmpty) certificate.place,
    ].join(' · ');

    return SizedBox(
      width: 640,
      height: 360,
      child: CustomPaint(
        painter: const _CertificateFramePainter(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(48, 28, 48, 24),
          child: Column(
            children: [
              const BrandLogo(height: 28),
              const SizedBox(height: 6),
              Text(
                'CERTIFICATE OF PARTICIPATION',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  color: _teal,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.6,
                ),
              ),
              const Spacer(),
              Text(
                'This certificate is presented to',
                style: GoogleFonts.plusJakartaSans(
                  color: _muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                certificate.playerName,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.playfairDisplay(
                  color: _ink,
                  fontSize: nameSize,
                  fontWeight: FontWeight.w600,
                  height: 1.05,
                ),
              ),
              const SizedBox(height: 8),
              Container(width: 48, height: 1.5, color: _teal),
              const SizedBox(height: 8),
              Text(
                'for participating in',
                style: GoogleFonts.plusJakartaSans(
                  color: _muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                certificate.tournamentName,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              if (certificate.categories.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  certificate.categories,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    color: _muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (detail.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  detail,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    color: _muted,
                    fontSize: 11,
                  ),
                ),
              ],
              const Spacer(),
              Text(
                'sports1.co.in',
                style: GoogleFonts.plusJakartaSans(
                  color: _teal,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                BrandTagline.label,
                style: GoogleFonts.plusJakartaSans(
                  color: _muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                certificate.code,
                style: GoogleFonts.plusJakartaSans(
                  color: _teal,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CertificateFramePainter extends CustomPainter {
  const _CertificateFramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = Colors.white);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width * 0.08, size.height * 0.08),
          size.width * 0.7,
          const [Color(0xFFD7F5E4), Color(0x00D7F5E4)],
        ),
    );
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width * 0.95, size.height * 0.92),
          size.width * 0.7,
          const [Color(0xFFD6EBFF), Color(0x00D6EBFF)],
        ),
    );

    final frame = Paint()
      ..color = _frame
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final outer = Rect.fromLTWH(14, 14, size.width - 28, size.height - 28);
    canvas.drawRect(outer, frame);
    canvas.drawRect(outer.deflate(5), frame..strokeWidth = 0.7);

    final mark = Paint()
      ..color = _frame
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.square;
    const len = 12.0;
    for (final corner in [
      outer.topLeft,
      outer.topRight,
      outer.bottomLeft,
      outer.bottomRight,
    ]) {
      final dx = corner.dx <= outer.center.dx ? 1.0 : -1.0;
      final dy = corner.dy <= outer.center.dy ? 1.0 : -1.0;
      canvas.drawLine(corner, corner + Offset(len * dx, 0), mark);
      canvas.drawLine(corner, corner + Offset(0, len * dy), mark);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

Future<void> showParticipationCertificate(
  BuildContext context,
  ECertificate certificate,
) {
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: _CertificateDialog(certificate: certificate),
    ),
  );
}

class _CertificateDialog extends StatefulWidget {
  final ECertificate certificate;

  const _CertificateDialog({required this.certificate});

  @override
  State<_CertificateDialog> createState() => _CertificateDialogState();
}

class _CertificateDialogState extends State<_CertificateDialog> {
  final _boundaryKey = GlobalKey();
  bool _busy = false;

  Future<List<int>?> _capture() async {
    await GoogleFonts.pendingFonts([
      GoogleFonts.playfairDisplay(fontWeight: FontWeight.w600),
      GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
    ]);
    await WidgetsBinding.instance.endOfFrame;
    final boundary = _boundaryKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final width = boundary.size.width;
    final ratio = width <= 0 ? 3.0 : (1920 / width);
    final image = await boundary.toImage(pixelRatio: ratio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  Future<List<int>?> _pngOrExplain() async {
    try {
      final bytes = await _capture();
      if (bytes == null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Could not create the certificate image')),
        );
      }
      return bytes;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Could not create the certificate image')),
        );
      }
      return null;
    }
  }

  Future<void> _run(Future<void> Function(List<int> bytes) action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final bytes = await _pngOrExplain();
    if (bytes != null) await action(bytes);
    if (mounted) setState(() => _busy = false);
  }

  void _download(List<int> bytes) {
    downloadBytes(
      filename: widget.certificate.fileName,
      bytes: bytes,
      mimeType: 'image/png',
    );
  }

  Future<void> _share(List<int> bytes) async {
    final shared = await shareImageFile(
      filename: widget.certificate.fileName,
      bytes: bytes,
      title: 'sports1 certificate',
      text:
          '${widget.certificate.playerName} · ${widget.certificate.tournamentName}',
    );
    if (shared || !mounted) return;
    _download(bytes);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Certificate downloaded. Open your gallery to share it.',
        ),
      ),
    );
  }

  Future<void> _email(List<int> bytes) async {
    final certificate = widget.certificate;
    final shared = await shareImageFile(
      filename: certificate.fileName,
      bytes: bytes,
      title: 'Your sports1 certificate — ${certificate.tournamentName}',
      text:
          'Certificate of participation for ${certificate.playerName} at ${certificate.tournamentName}.',
    );
    if (shared || !mounted) return;
    _download(bytes);
    final mail = Uri(
      scheme: 'mailto',
      path: certificate.email,
      queryParameters: {
        'subject': 'Your sports1 certificate — ${certificate.tournamentName}',
        'body': 'Hi ${certificate.playerName},\n\n'
            'Your certificate of participation for ${certificate.tournamentName} '
            'is attached (it was also downloaded to this device).\n\n'
            'Play. Compete. Connect.\nsports1',
      },
    );
    openUrl(mail.toString());
  }

  @override
  Widget build(BuildContext context) {
    final certificate = widget.certificate;
    final maxW = MediaQuery.sizeOf(context).width.clamp(280.0, 720.0);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxW),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'My certificate',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Center(
              child: RepaintBoundary(
                key: _boundaryKey,
                child: ParticipationCertificate(
                  certificate: certificate,
                  width: (maxW - 32).clamp(260.0, 640.0),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Share, email, or download your landscape e-certificate.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            if (_busy)
              const Padding(
                padding: EdgeInsets.all(8),
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => _run(_share),
                    icon: const Icon(Icons.ios_share, size: 18),
                    label: const Text('Share'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _run(_email),
                    icon: const Icon(Icons.mail_outline, size: 18),
                    label: const Text('Email'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _run((bytes) async => _download(bytes)),
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: const Text('Download'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
