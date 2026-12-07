#!/usr/bin/env bash
# Serves the sports1 web app locally on https://localhost:8443
#
# Builds first and serves the output as static files, because
# `flutter run -d web-server` always registers a service worker — that worker
# cached the app shell and kept serving an old main.dart.js, which made code
# changes look like they had no effect.
#
# Google Sign-In works on localhost when Firebase Auth has `localhost` in
# Authorized domains (see FIREBASE_SETUP.md). For offline UI without OAuth:
#   ./tools/dev.sh --dart-define=USE_FIREBASE=false
set -euo pipefail

cd "$(dirname "$0")/.."

if [[ ! -f tools/certs/localhost-cert.pem ]]; then
  echo "Generating dev certificate for localhost…"
  mkdir -p tools/certs
  openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 825 \
    -keyout tools/certs/localhost-key.pem \
    -out tools/certs/localhost-cert.pem \
    -subj "/CN=localhost" \
    -addext "subjectAltName=DNS:localhost,IP:127.0.0.1"
fi

echo "==> Building web release"
# Optional: export GOOGLE_MAPS_API_KEY=... for Places venue suggestions
if [[ -n "${GOOGLE_MAPS_API_KEY:-}" ]]; then
  flutter build web --release --pwa-strategy=none \
    --dart-define=GOOGLE_MAPS_API_KEY="$GOOGLE_MAPS_API_KEY" "$@"
else
  flutter build web --release --pwa-strategy=none "$@"
fi

echo
echo "Open → https://localhost:8443"
echo "(first visit: Advanced → Proceed to localhost)"
echo "Rerun this script after code changes."
echo

python3 tools/auth_proxy.py
