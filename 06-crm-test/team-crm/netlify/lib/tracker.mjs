import { GoogleAuth } from "google-auth-library";

const DB_SCOPES = [
  "https://www.googleapis.com/auth/firebase.database",
  "https://www.googleapis.com/auth/userinfo.email",
];
const LOG_SCOPES = ["https://www.googleapis.com/auth/logging.read"];
const CACHE_MS = 30 * 1000;
const LOG_LOOKBACK_MS = 30 * 24 * 60 * 60 * 1000;
/// A confirmed booking with no confirmation log after this long means the send never happened.
const GRACE_MS = 15 * 60 * 1000;

export const WA_TEMPLATES = [
  { id: "welcome", label: "Registration welcome", template: "sports1_registration_welcome" },
  { id: "draws", label: "Draws live", template: "sports1_draws_live" },
  { id: "schedule", label: "Schedule / updates", template: "sports1_schedule_alert_v2" },
  { id: "matchday", label: "Matchday tomorrow", template: "sports1_matchday_tomorrow" },
  { id: "match30", label: "Match in 30 min", template: "sports1_match_urgent_30min" },
  { id: "ecert", label: "E-certificate", template: "sports1_ecertificate_ready" },
];

function serviceAccount() {
  const raw = String(process.env.GOOGLE_SERVICE_ACCOUNT_JSON || "").trim();
  if (raw) {
    try {
      const parsed = JSON.parse(raw);
      if (parsed.client_email && parsed.private_key) return parsed;
    } catch {
      return null;
    }
  }
  const email = String(process.env.GOOGLE_SERVICE_ACCOUNT_EMAIL || "").trim();
  let key = String(process.env.GOOGLE_SERVICE_ACCOUNT_PRIVATE_KEY || "").trim();
  if (key.includes("\\n")) key = key.replace(/\\n/g, "\n");
  return email && key ? { client_email: email, private_key: key } : null;
}

function databaseUrl() {
  return String(
    process.env.FIREBASE_DATABASE_URL ||
      "https://sportsone-f3648-default-rtdb.asia-southeast1.firebasedatabase.app",
  ).replace(/\/$/, "");
}

const clients = new Map();
async function token(credentials, scopes) {
  const id = scopes.join(" ");
  if (!clients.has(id)) clients.set(id, new GoogleAuth({ credentials, scopes }).getClient());
  const result = await (await clients.get(id)).getAccessToken();
  if (!result?.token) throw new Error("Could not mint a Google access token.");
  return result.token;
}

async function rtdb(credentials, path, params = {}) {
  const query = new URLSearchParams(params);
  const res = await fetch(`${databaseUrl()}/${path}.json?${query}`, {
    headers: { Authorization: `Bearer ${await token(credentials, DB_SCOPES)}` },
    signal: AbortSignal.timeout(15000),
  });
  if (!res.ok) {
    const err = new Error(`Firebase read failed for ${path} (${res.status}).`);
    err.status = res.status === 401 || res.status === 403 ? 502 : res.status;
    throw err;
  }
  return res.json();
}

/// Failure lines the Cloud Functions write. Returns null when logs cannot be read.
async function failureLogs(credentials, sinceMs) {
  const projectId = credentials.project_id || "sportsone-f3648";
  const since = new Date(Math.max(sinceMs, Date.now() - LOG_LOOKBACK_MS)).toISOString();
  const filter = [
    `timestamp>="${since}"`,
    '(jsonPayload.message="Email send failed" OR jsonPayload.message="WhatsApp template send failed" OR jsonPayload.message:"Email skipped — SMTP")',
  ].join(" AND ");
  const entries = [];
  let pageToken;
  try {
    for (let page = 0; page < 5; page++) {
      const res = await fetch("https://logging.googleapis.com/v2/entries:list", {
        method: "POST",
        headers: {
          Authorization: `Bearer ${await token(credentials, LOG_SCOPES)}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          resourceNames: [`projects/${projectId}`],
          filter,
          orderBy: "timestamp desc",
          pageSize: 1000,
          pageToken,
        }),
        signal: AbortSignal.timeout(15000),
      });
      if (!res.ok) return null;
      const data = await res.json();
      for (const e of data.entries || []) {
        const p = e.jsonPayload || {};
        entries.push({
          at: Date.parse(e.timestamp),
          message: String(p.message || ""),
          to: String(p.to || "").trim().toLowerCase(),
          key: String(p.key || ""),
          phoneSuffix: String(p.phoneSuffix || ""),
          template: String(p.template || ""),
        });
      }
      pageToken = data.nextPageToken;
      if (!pageToken) break;
    }
  } catch {
    return null;
  }
  return entries;
}

export function safeKey(value) {
  return String(value).replace(/[.#$/[\]]/g, "_").slice(0, 200);
}

/// Mirrors functions/whatsapp.js — Indian mobiles become 91XXXXXXXXXX.
export function toWhatsAppNumber(raw) {
  let digits = String(raw ?? "").replace(/\D/g, "");
  if (digits.startsWith("00")) digits = digits.slice(2);
  if (digits.length === 11 && digits.startsWith("0")) digits = digits.slice(1);
  if (digits.length === 10) digits = `91${digits}`;
  return digits.length === 12 && digits.startsWith("91") ? digits : null;
}

const EMAIL_RE = /^[^\s@<>,;]+@[^\s@<>,;]+\.[^\s@<>,;]+$/;
const isEmail = (v) => typeof v === "string" && v.length <= 160 && EMAIL_RE.test(v.trim());

/// The app writes local wall-clock ISO strings without an offset; those are IST.
export function istMs(iso) {
  if (typeof iso === "number") return iso;
  if (typeof iso !== "string" || !iso) return NaN;
  const zoned = /(Z|[+-]\d{2}:?\d{2})$/.test(iso);
  return Date.parse(zoned ? iso : `${iso.slice(0, 19)}+05:30`);
}

const normalizeName = (v) => String(v ?? "").toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
const teamNames = (team) =>
  String(team ?? "").split(/\s*(?:\/|&|\+|\band\b)\s*/i).map(normalizeName).filter(Boolean);

export function splitName(full) {
  const clean = String(full ?? "").replace(/\s+/g, " ").trim();
  const space = clean.indexOf(" ");
  return space < 0 ? { first: clean, last: "" } : { first: clean.slice(0, space), last: clean.slice(space + 1) };
}

const isConfirmed = (r) => r?.paymentStatus === "paid" || r?.paymentStatus === "free";

function capacityOf(t) {
  const max = Number(t?.maxParticipants) || 0;
  const cats = Array.isArray(t?.categories) ? t.categories.length : 0;
  if (max <= 0) return 0;
  return cats ? max * cats : max;
}

function tournamentSummary(id, t) {
  return {
    id,
    name: String(t?.name || "Untitled").replace(/\s+/g, " ").trim(),
    status: t?.status || "",
    start: t?.start || "",
    end: t?.end || "",
    location: t?.location || "",
    isFriendly: Boolean(t?.isFriendly),
    categories: Array.isArray(t?.categories) ? t.categories : [],
    perCategoryCap: Number(t?.maxParticipants) || 0,
    capacity: capacityOf(t),
  };
}

/// One mailLog lookup per WhatsApp broadcast, keyed by template column.
function broadcastKeys(tid, mailLog, logKeys) {
  const out = { draws: [], schedule: [], matchday: [], ecert: [] };
  const prefixes = [
    ["draws", safeKey(`wa_draws_${tid}`), true],
    ["ecert", safeKey(`wa_ecert_${tid}`), true],
    ["schedule", safeKey(`wa_schedule_${tid}_`), false],
    ["schedule", safeKey(`wa_announce_${tid}_`), false],
    ["matchday", safeKey(`wa_dayrem_${tid}_`), false],
  ];
  const keys = new Set([...Object.keys(mailLog), ...logKeys]);
  for (const key of keys) {
    for (const [column, prefix, exact] of prefixes) {
      if (exact ? key === prefix : key.startsWith(prefix)) out[column].push(key);
    }
  }
  return out;
}

function cell(status, detail = "", at = null) {
  return { status, detail, at };
}

export function buildRows({ tournament, tid, registrations, matches, mailLog, waRetry, logs, accountEmails, now }) {
  const friendly = Boolean(tournament?.isFriendly);
  const logsByKey = new Map();
  const emailFailures = [];
  const smtpSkips = [];
  for (const entry of logs || []) {
    if (entry.message === "WhatsApp template send failed" && entry.key) {
      if (!logsByKey.has(entry.key)) logsByKey.set(entry.key, []);
      logsByKey.get(entry.key).push(entry);
    } else if (entry.message === "Email send failed") {
      emailFailures.push(entry);
    } else if (entry.message.startsWith("Email skipped")) {
      smtpSkips.push(entry);
    }
  }
  const broadcasts = broadcastKeys(tid, mailLog, logsByKey.keys());
  const matchKeys = (matches || [])
    .map((m) => ({ match: m, key: safeKey(`wa_match30_${m.id}`) }))
    .filter(({ key }) => mailLog[key] || logsByKey.has(key));

  const attempts = new Map();
  const note = (key, phone, ok) => {
    const id = `${key}|${phone}`;
    if (!attempts.has(id) || attempts.get(id) === true) attempts.set(id, ok);
  };

  const failedFor = (key, phone) =>
    (logsByKey.get(key) || []).some((e) => phone && e.phoneSuffix && phone.endsWith(e.phoneSuffix));

  function broadcastCell(keys, phone, registeredMs, eligible) {
    if (!keys.length) return cell("none");
    if (!eligible) return cell("skipped", "Opted out or no valid WhatsApp number");
    let sent = 0;
    let failed = 0;
    let after = 0;
    let sending = 0;
    let lastAt = null;
    for (const key of keys) {
      const log = mailLog[key];
      const at = Number(log?.at) || (logsByKey.get(key) || [])[0]?.at || null;
      if (at && Number.isFinite(registeredMs) && registeredMs > at) {
        after++;
        continue;
      }
      if (failedFor(key, phone)) {
        failed++;
        note(key, phone, false);
      } else if (log?.status === "sent" || (log && log.status == null)) {
        sent++;
        note(key, phone, true);
      } else if (log?.status === "sending" && now - Number(log.at || 0) < 2 * 60 * 1000) {
        sending++;
      } else {
        failed++;
        note(key, phone, false);
      }
      lastAt = Math.max(lastAt || 0, at || 0) || lastAt;
    }
    if (failed) return cell("failed", `${failed} failed${sent ? `, ${sent} sent` : ""}`, lastAt);
    if (sending) return cell("pending", "Sending now", lastAt);
    if (sent) return cell("sent", sent > 1 ? `${sent} sent` : "", lastAt);
    if (after) return cell("none", "Registered after this went out");
    return cell("none");
  }

  const rows = [];
  for (const [rid, r] of Object.entries(registrations)) {
    const confirmed = isConfirmed(r);
    const registeredMs = istMs(r.registeredAt || r.createdAt);
    const optedIn = r?.kyc?.whatsappUpdates !== false;
    const accountEmail = accountEmails[r.userId] || "";
    const regKey = safeKey(`reg_${rid}`);
    const waRegKey = safeKey(`wa_reg_${rid}`);
    const regLog = mailLog[regKey];
    const waRegLog = mailLog[waRegKey];
    const retry = waRetry[safeKey(rid)];

    const playerEmail = String(r?.kyc?.email || "").trim() || accountEmail;
    const confirmationTargets = [...new Set([r?.kyc?.email, accountEmail].filter(isEmail).map((e) => e.trim().toLowerCase()))];

    let emailCell;
    if (!confirmed) emailCell = cell("na", "Payment not confirmed");
    else if (friendly) emailCell = cell("na", "Friendly — no emails");
    else if (!confirmationTargets.length) emailCell = cell("skipped", "No email address");
    else if (!regLog) {
      emailCell = now - registeredMs > GRACE_MS || !Number.isFinite(registeredMs)
        ? cell("failed", "Confirmation never triggered")
        : cell("pending", "Waiting for trigger");
    } else {
      const at = Number(regLog.at) || null;
      const near = (e) => at && Math.abs(e.at - at) < 5 * 60 * 1000;
      const bounced = emailFailures.filter((e) => near(e) && confirmationTargets.includes(e.to));
      const skipped = smtpSkips.some(near);
      if (regLog.status === "failed" || skipped || bounced.length >= confirmationTargets.length) {
        emailCell = cell("failed", skipped ? "SMTP not configured" : "Mail server rejected it", at);
      } else if (bounced.length) {
        emailCell = cell("failed", `Failed for ${bounced.map((b) => b.to).join(", ")}`, at);
      } else {
        emailCell = cell("sent", confirmationTargets.join(", "), at);
      }
    }

    const people = [
      { role: "Player", name: r?.kyc?.name || r.playerName, email: playerEmail, phone: r?.kyc?.phone },
    ];
    if (r.partnerName || r.partnerPhone || r.partnerEmail) {
      people.push({ role: "Partner", name: r.partnerName, email: r.partnerEmail || "", phone: r.partnerPhone });
    }
    const seenPhones = new Set();
    for (const person of people) {
      const phone = toWhatsAppNumber(person.phone);
      const sharedPhone = phone && seenPhones.has(phone);
      if (phone) seenPhones.add(phone);
      const eligible = confirmed && optedIn && Boolean(phone) && !friendly;

      let welcome;
      if (!confirmed) welcome = cell("na", "Payment not confirmed");
      else if (friendly) welcome = cell("na", "Friendly — no WhatsApp");
      else if (!eligible) welcome = cell("skipped", optedIn ? "No valid WhatsApp number" : "Opted out of WhatsApp");
      else if (sharedPhone) welcome = cell("na", "Same number as player");
      else if (failedFor(waRegKey, phone)) {
        welcome = cell(retry ? "pending" : "failed", retry ? `Retrying (attempt ${Number(retry.attempts || 0) + 1})` : "Meta rejected it");
        note(waRegKey, phone, false);
      } else if (waRegLog?.status === "sent" || (waRegLog && waRegLog.status == null)) {
        const expected = new Set(people.map((p) => toWhatsAppNumber(p.phone)).filter(Boolean)).size;
        const accepted = waRegLog.sent == null ? expected : Number(waRegLog.sent);
        const partial = accepted < expected && !logsByKey.has(waRegKey);
        welcome = partial
          ? cell("unknown", `${accepted} of ${expected} accepted`, Number(waRegLog.at) || null)
          : cell("sent", "", Number(waRegLog.at) || null);
        note(waRegKey, phone, !partial);
      } else if (retry) {
        welcome = cell("pending", `Retrying (attempt ${Number(retry.attempts || 0) + 1})`);
        note(waRegKey, phone, false);
      } else if (now - registeredMs > GRACE_MS || !Number.isFinite(registeredMs)) {
        welcome = cell("failed", "Welcome never sent");
        note(waRegKey, phone, false);
      } else {
        welcome = cell("pending", "Waiting for trigger");
      }

      const shared = sharedPhone ? cell("na", "Same number as player") : null;
      const wa = {
        welcome,
        draws: shared || broadcastCell(broadcasts.draws, phone, registeredMs, eligible),
        schedule: shared || broadcastCell(broadcasts.schedule, phone, registeredMs, eligible),
        matchday: shared || broadcastCell(broadcasts.matchday, phone, registeredMs, eligible),
        match30: shared || broadcastCell(
          matchKeys
            .filter(({ match }) => {
              if (match.category && r.category && match.category !== r.category) return false;
              const sides = new Set([...teamNames(match.teamA), ...teamNames(match.teamB)]);
              return [r.playerName, r.partnerName].map(normalizeName).some((n) => n && sides.has(n));
            })
            .map(({ key }) => key),
          phone,
          registeredMs,
          eligible,
        ),
        ecert: shared || broadcastCell(broadcasts.ecert, phone, registeredMs, eligible),
      };

      const { first, last } = splitName(person.name);
      rows.push({
        id: `${rid}:${person.role}`,
        registrationId: rid,
        tournamentId: tid,
        tournamentName: String(tournament?.name || "").replace(/\s+/g, " ").trim(),
        role: person.role,
        firstName: first,
        lastName: last,
        email: String(person.email || "").trim(),
        phone: String(person.phone || "").trim(),
        category: r.category || "",
        paymentStatus: r.paymentStatus || "",
        onWaitlist: Boolean(r.onWaitlist),
        amountPaid: Number(r.amountPaid) || 0,
        registeredAt: Number.isFinite(registeredMs) ? registeredMs : null,
        whatsappOptIn: optedIn,
        email_: person.role === "Player" ? emailCell : cell("na", "Confirmation goes to the player only"),
        wa,
      });
    }
  }

  let waSent = 0;
  let waFailed = 0;
  for (const ok of attempts.values()) ok ? waSent++ : waFailed++;
  return { rows, waSent, waFailed };
}

function templateTotals(rows) {
  const totals = {};
  for (const t of WA_TEMPLATES) totals[t.id] = { sent: 0, failed: 0, pending: 0 };
  for (const row of rows) {
    for (const t of WA_TEMPLATES) {
      const s = row.wa[t.id]?.status;
      if (s === "sent") totals[t.id].sent++;
      else if (s === "failed" || s === "unknown") totals[t.id].failed++;
      else if (s === "pending") totals[t.id].pending++;
    }
  }
  return totals;
}

const pct = (ok, total) => (total ? Math.round((ok / total) * 1000) / 10 : null);

const cache = new Map();

export async function buildTracker({ tid = "", force = false } = {}) {
  const credentials = serviceAccount();
  if (!credentials) {
    const err = new Error("Set GOOGLE_SERVICE_ACCOUNT_JSON on the CRM site so it can read tournament data.");
    err.status = 503;
    throw err;
  }
  const cacheKey = tid || "_default";
  const hit = cache.get(cacheKey);
  if (!force && hit && Date.now() - hit.at < CACHE_MS) return { ...hit.data, cached: true };

  const tournamentsRaw = (await rtdb(credentials, "v1/tournaments")) || {};
  const tournaments = Object.entries(tournamentsRaw)
    .filter(([, t]) => t && typeof t === "object")
    .map(([id, t]) => tournamentSummary(id, t))
    .sort((a, b) => String(b.start).localeCompare(String(a.start)));

  const statusRank = { live: 0, upcoming: 1, completed: 2 };
  const fallback = [...tournaments]
    .filter((t) => !t.isFriendly)
    .sort((a, b) => (statusRank[a.status] ?? 3) - (statusRank[b.status] ?? 3) || String(a.start).localeCompare(String(b.start)))[0];
  const selected = tid === "all" ? "all" : tournaments.some((t) => t.id === tid) ? tid : fallback?.id || tournaments[0]?.id || "";
  const ids = selected === "all" ? tournaments.map((t) => t.id) : selected ? [selected] : [];

  const [mailLog, waRetry, regsByTournament, matchesByTournament] = await Promise.all([
    rtdb(credentials, "v1/mailLog").then((v) => v || {}),
    rtdb(credentials, "v1/waRetry").then((v) => v || {}),
    Promise.all(ids.map((id) =>
      rtdb(credentials, "v1/registrations", { orderBy: '"tournamentId"', equalTo: JSON.stringify(id) }).then((v) => [id, v || {}]))),
    Promise.all(ids.map((id) =>
      rtdb(credentials, "v1/matches", { orderBy: '"tournamentId"', equalTo: JSON.stringify(id) }).then((v) => [id, Object.entries(v || {}).map(([mid, m]) => ({ ...m, id: m?.id || mid }))]))),
  ]);

  const allRegs = regsByTournament.flatMap(([, regs]) => Object.values(regs));
  const earliest = Math.min(...allRegs.map((r) => istMs(r.registeredAt)).filter(Number.isFinite), Date.now());
  const uids = [...new Set(allRegs.filter((r) => !isEmail(r?.kyc?.email) && r.userId).map((r) => r.userId))];
  const paymentIds = [...new Set(allRegs.filter((r) => r.paymentStatus === "paid" && r.paymentId).map((r) => r.paymentId))];

  const [logs, emailPairs, paymentPairs] = await Promise.all([
    failureLogs(credentials, earliest - 60 * 60 * 1000),
    Promise.all(uids.map((uid) => rtdb(credentials, `v1/users/${uid}/email`).then((e) => [uid, e || ""]).catch(() => [uid, ""]))),
    Promise.all(paymentIds.map((id) => rtdb(credentials, `v1/payments/${safeKey(id)}`).then((p) => [id, p]).catch(() => [id, null]))),
  ]);
  const accountEmails = Object.fromEntries(emailPairs);
  const payments = Object.fromEntries(paymentPairs);

  const now = Date.now();
  const rows = [];
  let waSent = 0;
  let waFailed = 0;
  const regsMap = Object.fromEntries(regsByTournament);
  const matchesMap = Object.fromEntries(matchesByTournament);
  for (const id of ids) {
    const built = buildRows({
      tournament: tournamentsRaw[id],
      tid: id,
      registrations: regsMap[id] || {},
      matches: matchesMap[id] || [],
      mailLog,
      waRetry,
      logs,
      accountEmails,
      now,
    });
    rows.push(...built.rows);
    waSent += built.waSent;
    waFailed += built.waFailed;
  }
  rows.sort((a, b) => (b.registeredAt || 0) - (a.registeredAt || 0));

  const scoped = tournaments.filter((t) => ids.includes(t.id));
  const capacity = scoped.reduce((sum, t) => sum + t.capacity, 0);
  const regs = regsByTournament.flatMap(([, list]) => Object.values(list));
  const entries = regs.filter((r) => isConfirmed(r) && !r.onWaitlist).length;
  const pendingPayment = regs.filter((r) => r.paymentStatus === "pending").length;
  const waitlist = regs.filter((r) => r.onWaitlist && r.paymentStatus !== "failed").length;

  let gatewayPaise = 0;
  let offlinePaise = 0;
  let entryFeePaise = 0;
  const countedPayments = new Set();
  for (const r of regs) {
    if (r.paymentStatus !== "paid") continue;
    entryFeePaise += (Number(r.amountPaid) || 0) * 100;
    const payment = r.paymentId ? payments[r.paymentId] : null;
    if (payment && !countedPayments.has(r.paymentId)) {
      countedPayments.add(r.paymentId);
      gatewayPaise += Number(payment.amountPaise) || 0;
    } else if (!payment) {
      offlinePaise += (Number(r.amountPaid) || 0) * 100;
    }
  }

  const emailCells = rows.map((r) => r.email_.status);
  const emailSent = emailCells.filter((s) => s === "sent").length;
  const emailFailed = emailCells.filter((s) => s === "failed").length;

  const byCategory = {};
  for (const t of scoped) {
    for (const c of t.categories) {
      byCategory[c] = byCategory[c] || { category: c, entries: 0, capacity: 0, pending: 0 };
      byCategory[c].capacity += t.perCategoryCap;
    }
  }
  for (const r of regs) {
    const c = r.category || "unknown";
    byCategory[c] = byCategory[c] || { category: c, entries: 0, capacity: 0, pending: 0 };
    if (isConfirmed(r) && !r.onWaitlist) byCategory[c].entries++;
    else if (r.paymentStatus === "pending") byCategory[c].pending++;
  }

  const participants = new Set(rows.filter((r) => r.paymentStatus === "paid" || r.paymentStatus === "free").map((r) => toWhatsAppNumber(r.phone) || r.email.toLowerCase() || r.id));
  const issues = rows.filter((r) => r.email_.status === "failed" || Object.values(r.wa).some((c) => c.status === "failed" || c.status === "unknown")).length;

  const data = {
    configured: true,
    refreshedAt: now,
    selected,
    tournaments: tournaments.map(({ id, name, status, start, isFriendly }) => ({ id, name, status, start, isFriendly })),
    tournament: selected === "all" ? null : scoped[0] || null,
    logsAvailable: logs !== null,
    templates: WA_TEMPLATES,
    kpis: {
      entries,
      capacity,
      pendingPayment,
      waitlist,
      registrations: regs.length,
      participants: participants.size,
      receivedPaise: gatewayPaise + offlinePaise,
      gatewayPaise,
      offlinePaise,
      entryFeePaise,
      paidEntries: regs.filter((r) => r.paymentStatus === "paid").length,
      freeEntries: regs.filter((r) => r.paymentStatus === "free").length,
      emailSent,
      emailFailed,
      emailPct: pct(emailSent, emailSent + emailFailed),
      waSent,
      waFailed,
      waPct: pct(waSent, waSent + waFailed),
      waOptedOut: rows.filter((r) => !r.whatsappOptIn).length,
      waRetrying: rows.filter((r) => r.wa.welcome.status === "pending" && /Retrying/.test(r.wa.welcome.detail)).length,
      issues,
    },
    templateTotals: templateTotals(rows),
    categories: Object.values(byCategory).sort((a, b) => b.entries - a.entries),
    rows,
  };
  cache.set(cacheKey, { at: now, data });
  return data;
}
