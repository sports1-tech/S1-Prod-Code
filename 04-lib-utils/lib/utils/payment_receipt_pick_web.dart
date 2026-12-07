// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:html' as html;

/// Opens a file picker and returns a JPEG/PNG data URL (max ~2 MB).
Future<String?> pickPaymentReceiptImage() async {
  final input = html.FileUploadInputElement()
    ..accept = 'image/jpeg,image/png,image/webp';
  input.click();

  await input.onChange.first;
  final file = input.files?.first;
  if (file == null) return null;

  if (file.size > 2 * 1024 * 1024) {
    throw StateError('Image must be under 2 MB');
  }

  final reader = html.FileReader();
  final completer = Completer<String?>();
  reader.onLoad.listen((_) {
    completer.complete(reader.result as String?);
  });
  reader.onError.listen((_) {
    completer.completeError(StateError('Could not read image'));
  });
  reader.readAsDataUrl(file);
  return completer.future;
}

/// Pick up to [limit] photos. Each is scaled so its long edge is at most
/// [maxEdge] pixels and stored as a JPEG data URL.
Future<List<String>> pickScaledImages({
  required int maxEdge,
  int limit = 1,
}) async {
  final input = html.FileUploadInputElement()
    ..accept = 'image/jpeg,image/png,image/webp'
    ..multiple = limit > 1;
  input.click();

  await input.onChange.first;
  final files = input.files;
  if (files == null || files.isEmpty) return const [];

  final take = files.length < limit ? files.length : limit;
  final out = <String>[];
  for (var i = 0; i < take; i++) {
    final file = files[i];
    if (file.size > 8 * 1024 * 1024) {
      throw StateError('Each image must be under 8 MB');
    }
    out.add(await _scaledFile(file, maxEdge));
  }
  return out;
}

Future<String> _scaledFile(html.File file, int maxEdge) async {
  final reader = html.FileReader();
  final raw = Completer<String>();
  reader.onLoad.first.then((_) {
    final result = reader.result;
    if (result is String) {
      raw.complete(result);
    } else {
      raw.completeError(StateError('Could not read image'));
    }
  });
  reader.onError.first.then((_) {
    if (!raw.isCompleted) {
      raw.completeError(StateError('Could not read image'));
    }
  });
  reader.readAsDataUrl(file);
  final dataUrl = await raw.future;

  final img = html.ImageElement();
  final loaded = Completer<void>();
  img.onLoad.first.then((_) {
    if (!loaded.isCompleted) loaded.complete();
  });
  img.onError.first.then((_) {
    if (!loaded.isCompleted) {
      loaded.completeError(StateError('Could not read image'));
    }
  });
  img.src = dataUrl;
  await loaded.future;

  var w = img.naturalWidth;
  var h = img.naturalHeight;
  if (w <= 0 || h <= 0) throw StateError('Could not read image');
  final long = w > h ? w : h;
  if (long > maxEdge) {
    final scale = maxEdge / long;
    w = (w * scale).round();
    h = (h * scale).round();
  }
  final canvas = html.CanvasElement(width: w, height: h);
  canvas.context2D.drawImageScaled(img, 0, 0, w.toDouble(), h.toDouble());
  var jpeg = canvas.toDataUrl('image/jpeg', 0.82);
  if (jpeg.length > 900000) {
    jpeg = canvas.toDataUrl('image/jpeg', 0.62);
  }
  return jpeg;
}
