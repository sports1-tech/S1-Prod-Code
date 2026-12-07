# sports1

Badminton tournament platform: players find tournaments, register and pay,
follow live scores, draws and rankings; organisers host and run tournaments;
umpires score matches live on court.

| What | Where |
|---|---|
| Live website | https://sports1.co.in (also https://sportsone-f3648.web.app) |
| Team CRM (internal) | https://sports1-crm.netlify.app |
| Code (GitHub) | https://github.com/sports1-tech/Sports1-Prod-code — branch `main` |
| Code on the original Mac | `~/Desktop/SportsOne` |
| Firebase project | `sportsone-f3648` (Hosting, Realtime Database, Cloud Functions, Auth) |

The code lives in git, not in any Cursor account. A new Cursor account only
needs to open this folder (or a fresh clone of the GitHub repo).

---

## 1. Start here (new computer or new account)

```bash
git clone https://github.com/sports1-tech/Sports1-Prod-code.git SportsOne
cd SportsOne
```

On the original Mac, just `cd ~/Desktop/SportsOne && git pull origin main`.

Then copy the two secret files from the original Mac (AirDrop / USB — never
GitHub, chat or email). Both are gitignored:

| File | Contains |
|---|---|
| `functions/.env` | Razorpay keys, SMTP (email), WhatsApp Cloud API token. Template: `functions/.env.example` |
| `service-account.json` | Firebase deploy key (lets deploys run without an interactive login) |

Without `service-account.json`, log in once with `./tools/bin/firebase login`
(Google account that owns `sportsone-f3648`).

### Tools

- **Flutter 3.32.x** (stable) at `~/flutter` → `export PATH="$HOME/flutter/bin:$PATH"`
- **Node 22** — `tools/deploy.sh` downloads a portable copy into `tools/node/` if missing
- **Firebase CLI** — `tools/deploy.sh` downloads it into `tools/bin/firebase` if missing
- **Netlify CLI** (CRM only) — `npx netlify-cli` or `npm i -g netlify-cli`

```bash
flutter pub get
(cd functions && npm ci)
(cd team-crm && npm ci)
```

---

## 2. Project layout

```
lib/                      Flutter web app (also builds for iOS/Android)
  main.dart               entry point + all go_router routes
  config/app_config.dart  feature switches, contact email, social links
  state/app_state.dart    single ChangeNotifier: tournaments, matches,
                          registrations, Firebase RTDB sync (path v1/)
  models/                 Tournament, LiveMatch, Registration, PromoAd, …
  pages/                  one file per screen (home, tournaments, profile,
                          organizer desk, manage tournament, scoreboard, …)
  widgets/                shared UI (app shell/navbar, tournament hub,
                          live views, organiser dashboard, tour, …)
  utils/                  helpers (browser back, SEO meta, certificates, …)
functions/                Firebase Cloud Functions (Node 22)
  payments.js             Razorpay quote / create-order / verify-payment
  mail.js, notifications.js  tournament emails
  whatsapp.js             WhatsApp match reminders (Meta Cloud API)
  seo.js                  sitemap.xml
web/                      index.html, robots.txt, 404.html, icons, manifest
firebase.json             hosting rewrites, security headers, functions config
database.rules.json       Realtime Database security rules
team-crm/                 Team CRM (separate Netlify site, plain JS + Netlify Functions)
tools/                    deploy.sh, dev.sh, local auth proxy
test/                     Flutter tests
founders-crm/, netlify.toml  separate legacy site — do not touch
```

Key screens and where they live:

| Screen | File |
|---|---|
| Home | `lib/pages/landing_home_page.dart` |
| Tournament page (Overview / Schedule / Organiser tabs) | `lib/widgets/tournament_public_page.dart` |
| Players + Draws screens (`/tournament/:id?tab=teams` / `?tab=bracket`) | `lib/pages/tournament_detail_page.dart`, `lib/widgets/tournament_hub.dart` |
| Live scores of a tournament | `lib/widgets/live_tournament_view.dart` |
| Profile (upcoming / past tournaments, matches, certificates) | `lib/pages/profile_page.dart` |
| Organiser desk + dashboard + tour | `lib/pages/organizer_page.dart`, `lib/widgets/organizer_home_board.dart`, `lib/widgets/organizer_tour.dart` |
| Manage one tournament | `lib/pages/manage_tournament_page.dart` |
| Umpire scoreboard | `lib/pages/scoreboard_page.dart`, `lib/widgets/badminton_umpire_scoreboard.dart`, `lib/widgets/umpire_actions_panel.dart` |
| Sponsored carousel (hidden) | `lib/models/promo_ad.dart` → `showSponsoredAds` |

---

## 3. Run locally

```bash
export PATH="$HOME/flutter/bin:$PATH"
./tools/dev.sh                                  # builds, serves https://localhost:8443
./tools/dev.sh --dart-define=USE_FIREBASE=false # offline UI, fake local sign-in
```

`flutter run -d chrome` also works, but `dev.sh` avoids stale service-worker caching.

Checks before every deploy:

```bash
dart format lib
flutter analyze lib      # baseline: 2 old infos in registration_flow_sheet.dart
flutter test
(cd functions && npm test)
```

---

## 4. Build and deploy to production

### Website + database rules + Cloud Functions (all in one)

```bash
./tools/deploy.sh
```

### Website only (faster, most UI changes)

```bash
export PATH="$HOME/flutter/bin:$PWD/tools/node/bin:$PATH"
[ -f service-account.json ] && export GOOGLE_APPLICATION_CREDENTIALS="$PWD/service-account.json"
RAZORPAY_KEY_ID="$(grep -E '^RAZORPAY_KEY_ID=' functions/.env | cut -d= -f2- | tr -d '[:space:]')"
flutter build web --release --pwa-strategy=none --dart-define=RAZORPAY_KEY_ID="$RAZORPAY_KEY_ID"
tools/bin/firebase deploy --only hosting --project sportsone-f3648 --non-interactive --force
```

A web build takes about 4–10 minutes. Only the public Razorpay **Key ID** goes
into the web build; the Key Secret stays in `functions/.env` on the server.

### Team CRM (Netlify)

```bash
cd team-crm
npx netlify-cli link      # first time on a new machine → pick site "sports1-crm"
npx netlify-cli deploy --prod
```

CRM server settings (`CRM_PASSWORD`, `SMTP_*`, `MAIL_FROM`) live in the
Netlify site's environment variables, not in git.

---

## 5. Git workflow

```bash
git pull origin main          # before starting
# …work…
git add -A
git commit -m "Short description"
git push origin main
```

First push on a new machine asks for GitHub login: use Cursor's Source Control
**Sync Changes** button, or a GitHub Personal Access Token (repo scope) as the
password in Terminal.

---

## 6. Rules for anyone working on this code

- Brand is lowercase **sports1** in all user-facing text. Do not rename the
  internal ids: Firebase `sportsone-f3648`, Dart package `sportsone`, class
  `SportsOneApp`, storage keys, `@sportsone.ind`, `facebook.com/sportsone`.
- Never commit `functions/.env` or `service-account.json`. Never put secrets
  (Razorpay Key Secret, WhatsApp token, SMTP password) in the Flutter app.
- Don't invent fake data on the live site, and never delete tournaments.
- Use clear, affirmative wording in the UI.
- Check UI changes in the browser before calling them done.
- Don't touch `founders-crm/` or the root `netlify.toml`.
- New top-level page? Add its first path segment to the hosting rewrite regex in
  `firebase.json`, otherwise it returns 404 (unknown paths 404 on purpose).
- New match fields need no rule change (`matches` allow extra fields).

---

## 7. Current state (October 2026)

Recently shipped:

- Organiser dashboard: umpire activity feed (shuttle, tubes, faults, injuries…)
  with a red alert for major calls on live matches.
- Back buttons return to the previous page (`AppBackButton.goBack` in `app_shell.dart`).
- Organiser tour: 10 lessons (`organizer_tour.dart`, key `organizer_tour_v5`).
- Tournament page: categories hidden once live; Rules & guidelines on Overview;
  Players screen has no extra tabs; Draws has a category dropdown; Live Scores has no Draws tab.
- Profile: Upcoming / Past Tournaments; tap a past tournament to see your matches.
- Hosting: real 404s for unknown paths, security headers.
- CRM Finance: spender is one of Yash Dubal, Suraj Patel, Benjim Mathew.

Open items:

- `flutter test`: 3 old failures — `organizer_tour_test` still expects 7 slides
  (tour now has 10), `widget_test.dart` no longer compiles, and one case in
  `scoring_point_log_test.dart`.
- WhatsApp templates (`sports1_match_reminder`, `sports1_fixture_update`,
  `sports1_score_link` + `_text` variants) were pending Meta approval.
  WhatsApp group invite is on hold.
- Sponsored carousel is hidden until a real sponsor signs up
  (`showSponsoredAds` in `lib/models/promo_ad.dart`).
- `AppConfig.whatsAppUrl` still uses a placeholder number (`919876543210`).

More setup detail: `FIREBASE_SETUP.md` (sign-in, database) and `PAYMENTS_SETUP.md` (Razorpay).
