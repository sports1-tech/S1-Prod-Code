// Custom bootstrap so no service worker is registered.
//
// Flutter's default bootstrap passes serviceWorkerSettings to the loader, and
// that worker cached the app shell — a rebuilt main.dart.js kept being served
// from cache, which made code fixes look like they had no effect. Loading
// without those settings skips registration entirely.
//
// The {{...}} tokens are substituted by `flutter build web` / `flutter run`.
{{flutter_js}}
{{flutter_build_config}}

// Preload the engine the build will actually use (skwasm for --wasm builds,
// CanvasKit otherwise). Same URLs the loader requests, so the preload is reused.
(function () {
  var cfg = window._flutter && _flutter.buildConfig;
  if (!cfg || !cfg.engineRevision || cfg.useLocalCanvasKit) return;
  var compiles = cfg.builds || [];
  var wantsWasm = compiles.some(function (b) {
    return b && (b.renderer === 'skwasm' || b.compileTarget === 'dart2wasm');
  });
  // Prefer Intl.Segmenter (v8BreakIterator is deprecated and trips Lighthouse).
  var chromium = typeof ImageDecoder !== 'undefined' &&
    typeof Intl !== 'undefined' &&
    typeof Intl.Segmenter !== 'undefined' &&
    (navigator.vendor === 'Google Inc.' || navigator.userAgent.indexOf('Edg/') !== -1);
  var base = 'https://www.gstatic.com/flutter-canvaskit/' + cfg.engineRevision + '/';
  var files;
  if (wantsWasm) {
    files = ['skwasm.js', 'skwasm.wasm'];
  } else {
    base += chromium ? 'chromium/' : '';
    files = ['canvaskit.wasm', 'canvaskit.js'];
  }
  files.forEach(function (file) {
    var link = document.createElement('link');
    link.rel = 'preload';
    link.as = file.slice(-3) === '.js' ? 'script' : 'fetch';
    link.href = base + file;
    link.crossOrigin = 'anonymous';
    document.head.appendChild(link);
  });
})();

_flutter.loader.load();
