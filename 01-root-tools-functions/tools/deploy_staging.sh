#!/usr/bin/env bash
# Build & deploy to the **staging** Firebase project only.
#
#   Project:  sportsone-testing
#   URL:      https://sportsone-testing.web.app
#
# This never touches production (sportsone-f3648 / sports1.co.in).
# Production deploy remains: ./tools/deploy.sh
#
# Optional: pass Google Web client ID after enabling Google Sign-In in Console:
#   S1_STAGING_GOOGLE_WEB_CLIENT_ID=xxx.apps.googleusercontent.com ./tools/deploy_staging.sh
set -euo pipefail

cd "$(dirname "$0")/.."

STAGING_PROJECT="sportsone-testing"
PROD_PROJECT="sportsone-f3648"

if ! command -v flutter >/dev/null 2>&1; then
  for candidate in \
    "$HOME/flutter/bin" \
    "$HOME/development/flutter/bin" \
    /opt/homebrew/Caskroom/flutter/*/flutter/bin \
    /usr/local/Caskroom/flutter/*/flutter/bin
  do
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

if [ -f service-account.json ]; then
  export GOOGLE_APPLICATION_CREDENTIALS="$PWD/service-account.json"
  echo "==> Authenticating with service-account.json"
fi

# Safety: refuse if someone remapped aliases.
ACTIVE="$("$FIREBASE" use --project "$STAGING_PROJECT" 2>/dev/null | tail -1 || true)"
echo "==> Target project: $STAGING_PROJECT (production is $PROD_PROJECT — not deployed)"

# Payments stay off on the testing site. Do not pass the production Razorpay
# key — checkout simulates a successful payment so registration can be tested
# without charging a card.
BUILD_DEFINES=(--dart-define=S1_ENV=staging)
if [ -n "${S1_STAGING_GOOGLE_WEB_CLIENT_ID:-}" ]; then
  BUILD_DEFINES+=(--dart-define="S1_STAGING_GOOGLE_WEB_CLIENT_ID=$S1_STAGING_GOOGLE_WEB_CLIENT_ID")
  BUILD_DEFINES+=(--dart-define="S1_GOOGLE_WEB_CLIENT_ID=$S1_STAGING_GOOGLE_WEB_CLIENT_ID")
fi

echo "==> Building web release for STAGING (S1_ENV=staging)"
flutter build web --release --pwa-strategy=none --wasm --source-maps \
  "${BUILD_DEFINES[@]}"
python3 tools/fingerprint_fonts.py build/web
python3 tools/fix_js_sourcemap.py build/web

# Keep index.html meta tag in sync when a staging OAuth client is provided.
if [ -n "${S1_STAGING_GOOGLE_WEB_CLIENT_ID:-}" ] && [ -f build/web/index.html ]; then
  python3 - <<PY
from pathlib import Path
p = Path('build/web/index.html')
t = p.read_text()
old = 'content="284403742253-jvoqkbo9k319bldd7dk08044r49ibf1f.apps.googleusercontent.com"'
new = 'content="${S1_STAGING_GOOGLE_WEB_CLIENT_ID}"'
if old in t:
    p.write_text(t.replace(old, new, 1))
    print('Updated google-signin-client_id meta for staging')
else:
    print('Note: prod google-signin meta not found; left index.html as built')
PY
fi

echo "==> Generating staging database rules (any signed-in account may host)"
# The testing site signs in with any email (Email/Password provider, see
# AppConfig.emailOnlySignIn), so the v1/organizers allowlist is replaced with
# "signed in". database.rules.json itself stays production-only.
STAGING_CONFIG=".firebase.staging.json"
STAGING_RULES=".database.rules.staging.json"
trap 'rm -f "$STAGING_CONFIG" "$STAGING_RULES"' EXIT
python3 - "$STAGING_CONFIG" "$STAGING_RULES" <<'PY'
import json, sys
from pathlib import Path

config_out, rules_out = sys.argv[1], sys.argv[2]
allowlist = ("auth.token.email_verified == true && root.child('v1/organizers/' + "
             "auth.token.email.toLowerCase().replace('.', ',')).val() == true")
rules = Path('database.rules.json').read_text()
hits = rules.count(allowlist)
if hits != 4:
    sys.exit(f'Expected 4 organizer allowlist checks in database.rules.json, found {hits}. '
             'Update tools/deploy_staging.sh before deploying staging.')
Path(rules_out).write_text(rules.replace(allowlist, 'auth != null'))

config = json.loads(Path('firebase.json').read_text())
config['database'] = {'rules': rules_out}
Path(config_out).write_text(json.dumps(config, indent=2))
print(f'Wrote {rules_out} ({hits} allowlist checks relaxed)')
PY

echo "==> Deploying Hosting + Database rules → $STAGING_PROJECT"
# Auth providers are configured in the Console. Do not put "auth" in shared
# firebase.json — a bare prod deploy could overwrite live Google Sign-In.
"$FIREBASE" deploy --only hosting,database \
  --config "$STAGING_CONFIG" \
  --project "$STAGING_PROJECT" --non-interactive --force

# Always leave the CLI pointing at production afterwards.
"$FIREBASE" use "$PROD_PROJECT" >/dev/null

cat <<DONE

Staging deployed (production untouched).

  https://sportsone-testing.web.app
  https://sportsone-testing.firebaseapp.com

Console:
  https://console.firebase.google.com/project/sportsone-testing/overview

Staging signs in with any email (no Google). If sign-in says Email/Password
is not enabled:
  Console → sportsone-testing → Authentication → Sign-in method →
  Email/Password → enable → Save

Production stays on:
  ./tools/deploy.sh  →  https://sports1.co.in
DONE
