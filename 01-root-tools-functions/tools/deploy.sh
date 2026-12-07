#!/usr/bin/env bash
# Build the web app and deploy it to **production** Firebase Hosting.
#
#   Project:  sportsone-f3648
#   URL:      https://sports1.co.in
#
# Staging (safe for experiments — never touches live matches):
#   ./tools/deploy_staging.sh  →  https://sportsone-testing.web.app
#
# Hosting is what makes Google Sign-In work: the app is served from the same
# origin as Firebase's /__/auth/* handler, so the sign-in handshake is
# same-origin and Safari's tracking prevention has nothing to block.
#
# One-time login (run alone — do not paste comments into the terminal):
#   ./tools/bin/firebase logout
#   ./tools/bin/firebase login
#   ./tools/deploy.sh
set -euo pipefail

cd "$(dirname "$0")/.."

# Flutter is often installed at ~/flutter but not on PATH in Terminal.
if ! command -v flutter >/dev/null 2>&1; then
  for candidate in \
    "$HOME/flutter/bin" \
    "$HOME/development/flutter/bin" \
    /opt/homebrew/Caskroom/flutter/*/flutter/bin \
    /usr/local/Caskroom/flutter/*/flutter/bin
  do
    # Expand globs safely
    for dir in $candidate; do
      if [ -x "$dir/flutter" ]; then
        export PATH="$dir:$PATH"
        break 2
      fi
    done
  done
fi

if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter not found. Add it to PATH, e.g.:"
  echo '  export PATH="$HOME/flutter/bin:$PATH"'
  exit 1
fi

FIREBASE="tools/bin/firebase"
if [ ! -x "$FIREBASE" ]; then
  echo "Firebase CLI missing. Fetching it…"
  mkdir -p tools/bin
  curl -sSL -o "$FIREBASE" https://firebase.tools/bin/macos/latest
  chmod +x "$FIREBASE"
fi

# A service-account key deploys without the interactive Google sign-in.
# Gitignored — never commit it.
if [ -f service-account.json ]; then
  export GOOGLE_APPLICATION_CREDENTIALS="$PWD/service-account.json"
  echo "==> Authenticating with service-account.json"
fi

# Cloud Functions (Razorpay) need Node + npm. Use a portable copy when none is installed.
if ! command -v npm >/dev/null 2>&1; then
  if [ ! -x tools/node/bin/npm ]; then
    echo "Node.js missing. Fetching a portable copy…"
    arch="$(uname -m)"; [ "$arch" = "x86_64" ] && arch="x64"
    file="$(curl -sSL https://nodejs.org/dist/latest-v22.x/SHASUMS256.txt | awk "/darwin-$arch.tar.gz/{print \$2}")"
    mkdir -p tools/node
    curl -sSL "https://nodejs.org/dist/latest-v22.x/$file" | tar -xz -C tools/node --strip-components=1
  fi
  export PATH="$PWD/tools/node/bin:$PATH"
fi

# Razorpay keys live only in functions/.env (gitignored). The Key ID is public
# and goes into the web build; the Key Secret stays on the server.
if [ ! -f functions/.env ]; then
  echo "functions/.env missing — copy functions/.env.example and add your Razorpay keys."
  exit 1
fi
RAZORPAY_KEY_ID="$(grep -E '^RAZORPAY_KEY_ID=' functions/.env | cut -d= -f2- | tr -d '[:space:]')"

echo "==> Installing Cloud Functions dependencies"
(cd functions && npm ci --no-fund --no-audit)

echo "==> Building web release (flutter: $(command -v flutter))"
# --wasm: WasmGC + JS fallback (better TBT than CanvasKit-only on modern browsers).
# No COOP/COEP same-origin headers: those break Google Sign-In popups.
# --source-maps: satisfies Lighthouse "missing source maps" for main.dart.js.
flutter build web --release --pwa-strategy=none --wasm --source-maps \
  --dart-define=RAZORPAY_KEY_ID="$RAZORPAY_KEY_ID"
python3 tools/fingerprint_fonts.py build/web
# Flutter --source-maps can emit a bare `sourceMappingURL=` that breaks parse.
python3 tools/fix_js_sourcemap.py build/web

echo "==> Deploying to Firebase Hosting + Realtime Database rules + Cloud Functions"
"$FIREBASE" deploy --only hosting,database,functions --project sportsone-f3648 --non-interactive --force

cat <<'DONE'

Deployed. Open the app at:

  https://sportsone-f3648.web.app
  https://sportsone-f3648.firebaseapp.com
  https://sports1.co.in   (once DNS is pointed at Firebase Hosting)

Live scores are public — anyone can watch without signing in.
Organizers still sign in with Google so points sync to every device.
DONE
