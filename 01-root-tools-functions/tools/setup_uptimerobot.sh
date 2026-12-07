#!/usr/bin/env bash
# Create an UptimeRobot HTTP monitor for sports1.co.in.
#
# 1) Sign up at https://uptimerobot.com (free plan is enough)
# 2) My Settings → API → Create API Key (main / account key)
# 3) Run:
#      export UPTIMEROBOT_API_KEY='your-key'
#      ./tools/setup_uptimerobot.sh
#
# Optional:
#      UPTIMEROBOT_URL=https://sports1.co.in/health.json
#      UPTIMEROBOT_ALERT_EMAIL=you@example.com
set -euo pipefail

API_KEY="${UPTIMEROBOT_API_KEY:-}"
URL="${UPTIMEROBOT_URL:-https://sports1.co.in/health.json}"
NAME="${UPTIMEROBOT_MONITOR_NAME:-sports1.co.in}"
INTERVAL="${UPTIMEROBOT_INTERVAL:-300}" # free plan: 5 minutes

if [ -z "$API_KEY" ]; then
  echo "Missing UPTIMEROBOT_API_KEY."
  echo "Get one from https://uptimerobot.com → My Settings → API"
  exit 1
fi

echo "==> Creating HTTP monitor: $NAME → $URL (every ${INTERVAL}s)"

# Prefer v3 Bearer API; fall back to classic v2 form API if needed.
create_v3() {
  curl -sS -X POST 'https://api.uptimerobot.com/v3/monitors' \
    -H "Authorization: Bearer ${API_KEY}" \
    -H 'Content-Type: application/json' \
    -H 'Accept: application/json' \
    -d "$(cat <<EOF
{
  "friendlyName": "${NAME}",
  "type": "HTTP",
  "url": "${URL}",
  "interval": ${INTERVAL},
  "timeout": 30,
  "httpMethodType": "GET",
  "successHttpResponseCodes": ["2xx"],
  "followRedirections": true,
  "checkSSLErrors": true
}
EOF
)"
}

create_v2() {
  curl -sS -X POST 'https://api.uptimerobot.com/v2/newMonitor' \
    -H 'Content-Type: application/x-www-form-urlencoded' \
    --data-urlencode "api_key=${API_KEY}" \
    --data-urlencode 'format=json' \
    --data-urlencode "friendly_name=${NAME}" \
    --data-urlencode 'url='"${URL}" \
    --data-urlencode 'type=1' \
    --data-urlencode "interval=${INTERVAL}"
}

RESP="$(create_v3 || true)"
if echo "$RESP" | grep -qiE '"id"|friendlyName|created'; then
  echo "$RESP"
  echo
  echo "Monitor created (API v3)."
  echo "Alerts: set email/SMS contacts in the UptimeRobot dashboard."
  exit 0
fi

echo "v3 create failed or unexpected response; trying v2…"
echo "$RESP"
RESP2="$(create_v2)"
echo "$RESP2"
if echo "$RESP2" | grep -qiE '"stat":"ok"|monitor'; then
  echo
  echo "Monitor created (API v2)."
  exit 0
fi

echo
echo "Could not create the monitor. Check the API key and plan limits."
exit 1
