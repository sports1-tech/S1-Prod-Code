/// Download a file — stub for non-web platforms.
void downloadBytes({
  required String filename,
  required List<int> bytes,
  String mimeType = 'application/octet-stream',
}) {
  throw UnsupportedError('File download is only available on web');
}
