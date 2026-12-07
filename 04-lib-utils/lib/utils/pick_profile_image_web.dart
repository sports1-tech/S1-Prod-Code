// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:html' as html;
import 'dart:math' as math;

/// Square JPEG data URL, cropped from the centre of a photo the player picks.
Future<String?> pickProfileImage() async {
  final input = html.FileUploadInputElement()..accept = 'image/*';
  input.click();
  final chosen = Completer<void>();
  late final StreamSubscription<html.Event> changeSub;
  late final StreamSubscription<html.Event> focusSub;
  changeSub = input.onChange.listen((_) {
    if (!chosen.isCompleted) chosen.complete();
  });
  focusSub = html.window.onFocus.listen((_) {
    Future<void>.delayed(const Duration(milliseconds: 400), () {
      if (!chosen.isCompleted) chosen.complete();
    });
  });
  await chosen.future.timeout(
    const Duration(minutes: 2),
    onTimeout: () {},
  );
  await changeSub.cancel();
  await focusSub.cancel();
  final file = input.files?.firstOrNull;
  if (file == null || file.size > 8 * 1024 * 1024) return null;

  final reader = html.FileReader();
  reader.readAsDataUrl(file);
  await reader.onLoad.first;
  final img = html.ImageElement();
  final loaded = img.onLoad.first;
  img.src = reader.result as String;
  await loaded.timeout(const Duration(seconds: 8));

  const size = 256;
  final canvas = html.CanvasElement(width: size, height: size);
  final side = math.min(img.width ?? size, img.height ?? size);
  final sx = (((img.width ?? side) - side) / 2).round();
  final sy = (((img.height ?? side) - side) / 2).round();
  canvas.context2D.drawImageScaledFromSource(
    img,
    sx,
    sy,
    side,
    side,
    0,
    0,
    size,
    size,
  );
  return canvas.toDataUrl('image/jpeg', 0.82);
}
