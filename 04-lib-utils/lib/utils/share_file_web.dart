// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;
import 'dart:js_util' as js_util;
import 'dart:typed_data';

/// Opens the browser share sheet with a PNG attached.
///
/// Returns true when the sheet was shown (including if the player dismisses
/// it). Returns false when this browser cannot share files, so the caller
/// can fall back to a download.
Future<bool> shareImageFile({
  required String filename,
  required List<int> bytes,
  required String title,
  required String text,
}) async {
  try {
    final blob = html.Blob([Uint8List.fromList(bytes)], 'image/png');
    final file = html.File([blob], filename, {'type': 'image/png'});
    final data = js_util.newObject();
    js_util.setProperty(data, 'files', js_util.jsify([file]));
    js_util.setProperty(data, 'title', title);
    js_util.setProperty(data, 'text', text);

    final nav = html.window.navigator;
    if (!js_util.hasProperty(nav, 'canShare')) return false;
    final can = js_util.callMethod(nav, 'canShare', [data]);
    if (can != true) return false;
    await js_util.promiseToFuture(js_util.callMethod(nav, 'share', [data]));
    return true;
  } catch (error) {
    final message = error.toString().toLowerCase();
    if (message.contains('abort')) return true;
    return false;
  }
}
