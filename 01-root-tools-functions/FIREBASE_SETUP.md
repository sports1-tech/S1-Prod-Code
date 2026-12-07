# Firebase + Google Sign-In (SportsOne)

Google Sign-In is **ON by default** (`AppConfig.useFirebase`, overridable with
`--dart-define=USE_FIREBASE=false` for offline UI work).

Project: **`sportsone-f3648`**  
Web config: `lib/firebase_options.dart`  
Login UI: official Google button on web (`Continue with Google`).

---

## What you must do (production checklist)

Do these in order. Auth will fail until steps 1–3 are done.

### 1. Enable Google Sign-In (Firebase Console)

1. Open [Firebase Console](https://console.firebase.google.com/) → project **sportsone-f3648**
2. **Build** → **Authentication** → **Sign-in method**
3. Open **Google** → **Enable**
4. Set a **Project support email** → **Save**

Without this you get `operation-not-allowed` / `CONFIGURATION_NOT_FOUND`.

### 2. Authorize your live domains

**Authentication** → **Settings** → **Authorized domains** — add every host
users will open the app on:

| Domain | Why |
|--------|-----|
| `localhost` | Local HTTPS / Flutter web |
| `sportsone-f3648.firebaseapp.com` | Firebase Hosting (default) |
| `sportsone-f3648.web.app` | Firebase Hosting alias |
| `sports1.co.in` | Custom domain on Firebase Hosting |
| `www.sports1.co.in` | www alias |
| `sports1local.netlify.app` | Legacy Netlify production |

Missing domain → `unauthorized-domain` on the login page.

### 3. Confirm the Web OAuth client ID

1. Firebase → **Authentication** → **Sign-in method** → **Google** → open
   **Web SDK configuration**
2. Copy the **Web client ID**
3. It must match both:
   - `DefaultFirebaseOptions.googleWebClientId` in `lib/firebase_options.dart`
   - `<meta name="google-signin-client_id" …>` in `web/index.html`

Mismatch → `invalid-credential` after picking a Google account.

Also in [Google Cloud Console](https://console.cloud.google.com/) → APIs & Services
→ Credentials → that OAuth 2.0 Client ID:

- Application type: **Web application**
- Authorized JavaScript origins should include:
  - `https://localhost:8443`
  - `http://localhost:*` / `http://127.0.0.1:*` if you use plain HTTP locally
  - `https://sports1.co.in`
  - `https://www.sports1.co.in`
  - `https://sports1local.netlify.app`
  - `https://sportsone-f3648.firebaseapp.com`
  - `https://sportsone-f3648.web.app`

### 4. Rebuild & deploy with Firebase ON

```bash
# Production (default — Google Sign-In enabled)
flutter build web --release --pwa-strategy=none
# then deploy build/web to Netlify / Firebase Hosting

# Offline / no Google (fake local user)
flutter build web --release --pwa-strategy=none --dart-define=USE_FIREBASE=false
```

Open the live URL → you should see the official **Continue with Google** button
(not one-click fake login). After sign-in, your Google name/photo appear in the
shell. Refresh — session stays (Firebase `Persistence.LOCAL`).

### 5. Realtime Database (live scores for every device)

Auth works without RTDB. **Anyone watching live scores on another phone needs it.**

1. Firebase → **Build** → **Realtime Database** → **Create Database**
2. Prefer region close to India, e.g. `asia-southeast1`
3. Paste the URL into `databaseUrl` in `lib/firebase_options.dart`
4. Publish rules from `database.rules.json` (`tournaments` / `matches` are **public read**, writes still need Google sign-in)
5. Rebuild & redeploy

Spectators do **not** need an account. Organizers sign in so their score taps sync to every visitor.

### 5b. User records (Google logins)

Every Google sign-in is stored in two places:

1. **Authentication → Users** — Firebase Auth’s own list (uid, email, name, photo).
2. **Realtime Database → `v1/users/{uid}`** — SportsOne profile (`name`, `email`, `photoUrl`, `firstSeenAt`, `lastSeenAt`, `loginCount`) plus indexes of tournaments / registrations / posts they created.
3. **`v1/events`** — append-only log (`login`, `tournament_create`, `registration`, `post_create`, `friendly_match_create`).

Open [Firebase Console](https://console.firebase.google.com/project/sportsone-f3648/database) → Realtime Database to browse records. User emails are readable only while signed in (not public).

### 6. Custom domain (`sports1.co.in`)

Host the site on **Firebase Hosting** (Google), then attach the domain:

```bash
./tools/deploy.sh
# then in Firebase Console → Hosting → Add custom domain → sports1.co.in
```

DNS at your registrar:

- Apex `sports1.co.in` → Firebase A records shown in the console
- `www.sports1.co.in` → CNAME to `sportsone-f3648.web.app`

Also add `sports1.co.in` and `www.sports1.co.in` under **Authorized domains** + OAuth JS origins. `sports1.co` is a different domain and is **not** this site unless you buy and point it separately.

### 7. Android / iOS later

Web is enough for Netlify. For stores:

1. Add Android / iOS apps in Firebase
2. Download `google-services.json` / `GoogleService-Info.plist`
3. Fill `android` / `ios` blocks in `firebase_options.dart`

---

## Local development

```bash
./tools/dev.sh
# → https://localhost:8443
```

With Firebase ON (default), use a real Google account. Ensure `localhost` is
authorized (step 2). First visit: trust the self-signed cert.

For UI-only work without Google:

```bash
flutter build web --release --pwa-strategy=none --dart-define=USE_FIREBASE=false
```

---

## Troubleshooting

Open DevTools → Console and look for `sports1 auth:` lines.

| Symptom | Fix |
|--------|-----|
| `operation-not-allowed` | Enable Google provider (step 1) |
| `unauthorized-domain` | Add hostname under Authorized domains (step 2) |
| `invalid-credential` | Align Web client ID (step 3) |
| Button never appears | Check network / console; tap **Retry connection** |
| Cancel / close picker | Quiet cancel — try again |
| Signed out after refresh | Private mode blocking storage, or Firebase init failed |

---

## Already filled in the repo

- Web `apiKey`, `appId`, `projectId`, `measurementId`
- `googleWebClientId`
- `fallbackAuthDomain` = `sportsone-f3648.firebaseapp.com`
- Official GIS button on `/login` when Firebase is enabled
