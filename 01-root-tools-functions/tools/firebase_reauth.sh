#!/usr/bin/env bash
# Clear stale Firebase CLI credentials and open a fresh browser login.
# Run this in Terminal.app (not by pasting comment lines with #).
set -euo pipefail

cd "$(dirname "$0")/.."
FIREBASE="tools/bin/firebase"

echo "==> Logging out of any stale Firebase CLI session"
"$FIREBASE" logout --non-interactive 2>/dev/null || true

# Remove corrupted tokens that cause: "credentials are no longer valid"
CFG="$HOME/.config/configstore/firebase-tools.json"
if [ -f "$CFG" ]; then
  echo "==> Clearing $CFG"
  rm -f "$CFG"
fi

echo
echo "==> Starting Firebase login (browser will open)"
echo "    Sign in as sports190531@gmail.com (project owner), then click Allow."
echo
exec "$FIREBASE" login --reauth
