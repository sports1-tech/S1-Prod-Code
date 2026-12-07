import { GoogleAuth } from "google-auth-library";
import { readKey, writeKey } from "./desk.mjs";

const SCOPES = ["https://www.googleapis.com/auth/analytics.readonly"];
const CACHE_MS = 5 * 60 * 1000;
const TZ = "Asia/Kolkata";

export function analyticsConfig() {
  const propertyId = String(process.env.GA4_PROPERTY_ID || "").trim();
  const jsonRaw = String(process.env.GOOGLE_SERVICE_ACCOUNT_JSON || "").trim();
  const email = String(process.env.GOOGLE_SERVICE_ACCOUNT_EMAIL || "").trim();
  let privateKey = String(process.env.GOOGLE_SERVICE_ACCOUNT_PRIVATE_KEY || "").trim();
  if (privateKey.includes("\\n")) privateKey = privateKey.replace(/\\n/g, "\n");

  let credentials = null;
  if (jsonRaw) {
    try {
      credentials = JSON.parse(jsonRaw);
    } catch {
      return { ok: false, error: "GOOGLE_SERVICE_ACCOUNT_JSON is not valid JSON." };
    }
  } else if (email && privateKey) {
    credentials = {
      client_email: email,
      private_key: privateKey,
    };
  }

  if (!propertyId) {
    return {
      ok: false,
      error:
        "GA4 is not configured. Set GA4_PROPERTY_ID and a Google service account with Analytics Viewer on the Sports1 GA4 property.",
    };
  }
  if (!credentials?.client_email || !credentials?.private_key) {
    return {
      ok: false,
      error:
        "GA4 credentials missing. Set GOOGLE_SERVICE_ACCOUNT_JSON (preferred) or GOOGLE_SERVICE_ACCOUNT_EMAIL + GOOGLE_SERVICE_ACCOUNT_PRIVATE_KEY on the Netlify site.",
    };
  }

  return {
    ok: true,
    propertyId: propertyId.replace(/^properties\//, ""),
    credentials,
    measurementId: String(process.env.GA4_MEASUREMENT_ID || "G-5KMGT2208H").trim(),
    databaseUrl: String(
      process.env.FIREBASE_DATABASE_URL ||
        "https://sportsone-f3648-default-rtdb.asia-southeast1.firebasedatabase.app",
    ).replace(/\/$/, ""),
  };
}

async function accessToken(credentials) {
  const auth = new GoogleAuth({
    credentials,
    scopes: SCOPES,
  });
  const client = await auth.getClient();
  const token = await client.getAccessToken();
  if (!token?.token) throw new Error("Could not mint a Google access token for GA4.");
  return token.token;
}

async function gaPost(config, path, body) {
  const token = await accessToken(config.credentials);
  const url = `https://analyticsdata.googleapis.com/v1beta/properties/${config.propertyId}:${path}`;
  const res = await fetch(url, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const message =
      data?.error?.message ||
      data?.error?.status ||
      `GA4 API ${res.status}`;
    const err = new Error(message);
    err.status = res.status;
    err.detail = data?.error || data;
    throw err;
  }
  return data;
}

function metricMap(row, headers) {
  const out = {};
  (headers || []).forEach((h, i) => {
    out[h.name] = row?.metricValues?.[i]?.value ?? "0";
  });
  return out;
}

function dimMap(row, headers) {
  const out = {};
  (headers || []).forEach((h, i) => {
    out[h.name] = row?.dimensionValues?.[i]?.value ?? "";
  });
  return out;
}

function num(value) {
  const n = Number(value);
  return Number.isFinite(n) ? n : 0;
}

function pct(part, whole) {
  if (!whole) return null;
  return Math.round((part / whole) * 1000) / 10;
}

function ymdInIst(date = new Date()) {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: TZ,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(date);
}

function addDaysYmd(ymd, delta) {
  const [y, m, d] = ymd.split("-").map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d));
  dt.setUTCDate(dt.getUTCDate() + delta);
  return dt.toISOString().slice(0, 10);
}

function daysBetween(a, b) {
  const t0 = Date.parse(`${a}T00:00:00Z`);
  const t1 = Date.parse(`${b}T00:00:00Z`);
  return Math.round((t1 - t0) / 86400000);
}

/** Resolve preset / custom ranges in Asia/Kolkata calendar days. */
export function resolveRange(query) {
  const today = ymdInIst();
  const preset = String(query.get("range") || "last7").trim();
  let start;
  let end = today;
  let label = "Last 7 days";

  if (preset === "custom") {
    start = String(query.get("start") || "").trim();
    end = String(query.get("end") || today).trim();
    if (!/^\d{4}-\d{2}-\d{2}$/.test(start) || !/^\d{4}-\d{2}-\d{2}$/.test(end)) {
      throw Object.assign(new Error("Custom range needs start and end as YYYY-MM-DD."), {
        status: 400,
      });
    }
    if (start > end) {
      throw Object.assign(new Error("Start date must be on or before end date."), {
        status: 400,
      });
    }
    label = `${start} → ${end}`;
  } else if (preset === "last30") {
    start = addDaysYmd(today, -29);
    label = "Last 30 days";
  } else if (preset === "last90") {
    start = addDaysYmd(today, -89);
    label = "Last 90 days";
  } else if (preset === "thisWeek") {
    const dow = new Date(`${today}T12:00:00+05:30`).getDay(); // 0 Sun
    const mondayOffset = dow === 0 ? -6 : 1 - dow;
    start = addDaysYmd(today, mondayOffset);
    label = "This week";
  } else if (preset === "thisMonth") {
    start = `${today.slice(0, 8)}01`;
    label = "This month";
  } else if (preset === "prevMonth") {
    const firstThis = `${today.slice(0, 8)}01`;
    end = addDaysYmd(firstThis, -1);
    start = `${end.slice(0, 8)}01`;
    label = "Previous month";
  } else {
    start = addDaysYmd(today, -6);
    label = "Last 7 days";
  }

  const span = daysBetween(start, end) + 1;
  const compareEnd = addDaysYmd(start, -1);
  const compareStart = addDaysYmd(compareEnd, -(span - 1));

  return {
    preset,
    start,
    end,
    label,
    compareStart,
    compareEnd,
    timezone: TZ,
  };
}

async function runReport(config, body) {
  return gaPost(config, "runReport", body);
}

async function runRealtime(config, body) {
  return gaPost(config, "runRealtimeReport", body);
}

function totalsFromReport(report) {
  const headers = report.metricHeaders || [];
  const totals = report.totals?.[0] || report.rows?.[0];
  if (!totals) {
    const empty = {};
    headers.forEach((h) => {
      empty[h.name] = 0;
    });
    return empty;
  }
  const map = metricMap(totals, headers);
  const out = {};
  for (const [k, v] of Object.entries(map)) out[k] = num(v);
  return out;
}

function rowsFromReport(report) {
  const dHeaders = report.dimensionHeaders || [];
  const mHeaders = report.metricHeaders || [];
  return (report.rows || []).map((row) => ({
    ...dimMap(row, dHeaders),
    ...Object.fromEntries(
      Object.entries(metricMap(row, mHeaders)).map(([k, v]) => [k, num(v)]),
    ),
  }));
}

function delta(current, previous) {
  if (previous == null || Number.isNaN(previous)) {
    return { abs: null, pct: null, direction: "neutral" };
  }
  const abs = Math.round((current - previous) * 100) / 100;
  const pctChange =
    previous === 0 ? (current === 0 ? 0 : null) : Math.round(((current - previous) / Math.abs(previous)) * 1000) / 10;
  return {
    abs,
    pct: pctChange,
    direction: abs > 0 ? "up" : abs < 0 ? "down" : "neutral",
  };
}

async function fetchBusiness(config, range) {
  const url = `${config.databaseUrl}/v1/registrations.json`;
  try {
    const res = await fetch(url, { signal: AbortSignal.timeout(12000) });
    if (!res.ok) {
      return {
        configured: true,
        available: false,
        error: `Could not read Sports1 registrations (${res.status}).`,
      };
    }
    const data = await res.json();
    const regs = Object.entries(data || {}).map(([id, row]) => ({ id, ...row }));
    const inRange = (iso) => {
      if (!iso || typeof iso !== "string") return false;
      const day = iso.slice(0, 10);
      return day >= range.start && day <= range.end;
    };
    const period = regs.filter((r) => inRange(r.registeredAt || r.createdAt || ""));
    const byTournament = {};
    const byCategory = {};
    const byDay = {};
    let paidPaise = 0;
    let paidCount = 0;
    let pendingCount = 0;
    const participantKeys = new Set();
    for (const r of period) {
      const tid = r.tournamentId || "unknown";
      byTournament[tid] = (byTournament[tid] || 0) + 1;
      const cat = r.category || "unknown";
      byCategory[cat] = (byCategory[cat] || 0) + 1;
      const day = String(r.registeredAt || "").slice(0, 10);
      if (day) byDay[day] = (byDay[day] || 0) + 1;
      const pKey =
        (r.userId && String(r.userId).trim()) ||
        (r.kyc?.email && String(r.kyc.email).trim().toLowerCase()) ||
        (r.playerName && String(r.playerName).trim().toLowerCase());
      if (pKey) participantKeys.add(`${tid}::${pKey}`);
      if (r.paymentStatus === "paid") {
        paidCount += 1;
        paidPaise += Number(r.amountPaidPaise) || Number(r.amountPaid || 0) * 100 || 0;
      } else if (r.paymentStatus === "pending") {
        pendingCount += 1;
      }
    }
    return {
      configured: true,
      available: true,
      source: "firebase_rtdb_v1_registrations",
      totalRegistrations: period.length,
      uniqueParticipants: participantKeys.size,
      paidCount,
      pendingCount,
      collectedPaise: paidPaise,
      byTournament: Object.entries(byTournament)
        .map(([tournamentId, count]) => ({ tournamentId, count }))
        .sort((a, b) => b.count - a.count)
        .slice(0, 20),
      byCategory: Object.entries(byCategory)
        .map(([category, count]) => ({ category, count }))
        .sort((a, b) => b.count - a.count),
      trend: Object.entries(byDay)
        .map(([date, count]) => ({ date, count }))
        .sort((a, b) => a.date.localeCompare(b.date)),
      note: "Authoritative Sports1 records (RTDB). Category entries can exceed unique participants when one player joins multiple events. Platform convenience fee is included in paid amounts when charged; it is not stored as a separate ledger field.",
    };
  } catch (error) {
    return {
      configured: true,
      available: false,
      error: error.message || "Business metrics unavailable.",
    };
  }
}

export async function buildOverview(query) {
  const config = analyticsConfig();
  if (!config.ok) {
    return {
      configured: false,
      error: config.error,
      timezone: TZ,
      refreshedAt: Date.now(),
    };
  }

  const compare = query.get("compare") !== "0";
  const range = resolveRange(query);
  const cacheKey = `ga4-overview-v2:${range.start}:${range.end}:${compare ? 1 : 0}`;
  if (query.get("refresh") !== "1") {
    const cached = await readKey(cacheKey, null);
    if (cached && Date.now() - (cached.refreshedAt || 0) < CACHE_MS) {
      return { ...cached, cached: true };
    }
  }

  const kpiMetrics = [
    "totalUsers",
    "activeUsers",
    "newUsers",
    "sessions",
    "engagedSessions",
    "engagementRate",
    "averageSessionDuration",
    "screenPageViews",
    "screenPageViewsPerUser",
  ];

  const emptyReport = { rows: [], metricHeaders: [], dimensionHeaders: [], totals: [] };
  const soft = (promise, label) =>
    promise.catch((error) => {
      console.warn(`GA4 ${label}:`, error.message || error);
      return { ...emptyReport, _error: error.message || String(error) };
    });

  const [
    kpiReport,
    seriesReport,
    sourceReport,
    pageReport,
    landingReport,
    geoReport,
    cityReport,
    deviceReport,
    deviceNameReport,
    osReport,
    ageReport,
    genderReport,
    eventReport,
    business,
  ] = await Promise.all([
    soft(
      runReport(config, {
        dateRanges: [{ startDate: range.start, endDate: range.end }],
        metrics: kpiMetrics.map((name) => ({ name })),
        metricAggregations: ["TOTAL"],
      }),
      "kpis",
    ),
    soft(
      runReport(config, {
        dateRanges: [{ startDate: range.start, endDate: range.end }],
        dimensions: [{ name: "date" }],
        metrics: [
          { name: "activeUsers" },
          { name: "sessions" },
          { name: "screenPageViews" },
          { name: "engagementRate" },
        ],
        orderBys: [{ dimension: { dimensionName: "date" } }],
      }),
      "series",
    ),
    soft(
      runReport(config, {
        dateRanges: [{ startDate: range.start, endDate: range.end }],
        dimensions: [{ name: "sessionSourceMedium" }],
        metrics: [
          { name: "activeUsers" },
          { name: "sessions" },
          { name: "engagedSessions" },
          { name: "engagementRate" },
        ],
        orderBys: [{ metric: { metricName: "activeUsers" }, desc: true }],
        limit: 15,
      }),
      "sources",
    ),
    soft(
      runReport(config, {
        dateRanges: [{ startDate: range.start, endDate: range.end }],
        dimensions: [{ name: "pagePathPlusQueryString" }],
        metrics: [
          { name: "screenPageViews" },
          { name: "activeUsers" },
          { name: "engagementRate" },
        ],
        orderBys: [{ metric: { metricName: "screenPageViews" }, desc: true }],
        limit: 15,
      }),
      "pages",
    ),
    soft(
      runReport(config, {
        dateRanges: [{ startDate: range.start, endDate: range.end }],
        dimensions: [{ name: "landingPagePlusQueryString" }],
        metrics: [{ name: "sessions" }, { name: "engagedSessions" }, { name: "activeUsers" }],
        orderBys: [{ metric: { metricName: "sessions" }, desc: true }],
        limit: 12,
      }),
      "landings",
    ),
    soft(
      runReport(config, {
        dateRanges: [{ startDate: range.start, endDate: range.end }],
        dimensions: [{ name: "country" }],
        metrics: [{ name: "activeUsers" }, { name: "sessions" }],
        orderBys: [{ metric: { metricName: "activeUsers" }, desc: true }],
        limit: 12,
      }),
      "geo",
    ),
    soft(
      runReport(config, {
        dateRanges: [{ startDate: range.start, endDate: range.end }],
        dimensions: [{ name: "city" }, { name: "country" }],
        metrics: [{ name: "activeUsers" }, { name: "sessions" }],
        orderBys: [{ metric: { metricName: "activeUsers" }, desc: true }],
        limit: 15,
      }),
      "cities",
    ),
    soft(
      runReport(config, {
        dateRanges: [{ startDate: range.start, endDate: range.end }],
        dimensions: [{ name: "deviceCategory" }],
        metrics: [{ name: "activeUsers" }, { name: "sessions" }, { name: "engagementRate" }],
        orderBys: [{ metric: { metricName: "activeUsers" }, desc: true }],
      }),
      "devices",
    ),
    soft(
      runReport(config, {
        dateRanges: [{ startDate: range.start, endDate: range.end }],
        dimensions: [{ name: "mobileDeviceMarketingName" }],
        metrics: [{ name: "activeUsers" }, { name: "sessions" }],
        orderBys: [{ metric: { metricName: "activeUsers" }, desc: true }],
        limit: 20,
      }),
      "deviceNames",
    ),
    soft(
      runReport(config, {
        dateRanges: [{ startDate: range.start, endDate: range.end }],
        dimensions: [{ name: "operatingSystem" }, { name: "browser" }],
        metrics: [{ name: "activeUsers" }, { name: "sessions" }],
        orderBys: [{ metric: { metricName: "activeUsers" }, desc: true }],
        limit: 12,
      }),
      "osBrowsers",
    ),
    soft(
      runReport(config, {
        dateRanges: [{ startDate: range.start, endDate: range.end }],
        dimensions: [{ name: "userAgeBracket" }],
        metrics: [{ name: "activeUsers" }, { name: "sessions" }],
        orderBys: [{ metric: { metricName: "activeUsers" }, desc: true }],
        limit: 12,
      }),
      "demographicsAge",
    ),
    soft(
      runReport(config, {
        dateRanges: [{ startDate: range.start, endDate: range.end }],
        dimensions: [{ name: "userGender" }],
        metrics: [{ name: "activeUsers" }, { name: "sessions" }],
        orderBys: [{ metric: { metricName: "activeUsers" }, desc: true }],
        limit: 8,
      }),
      "demographicsGender",
    ),
    soft(
      runReport(config, {
        dateRanges: [{ startDate: range.start, endDate: range.end }],
        dimensions: [{ name: "eventName" }],
        metrics: [{ name: "eventCount" }, { name: "totalUsers" }],
        orderBys: [{ metric: { metricName: "eventCount" }, desc: true }],
        limit: 40,
      }),
      "events",
    ),
    fetchBusiness(config, range),
  ]);

  const sectionErrors = [
    kpiReport,
    seriesReport,
    sourceReport,
    pageReport,
    landingReport,
    geoReport,
    cityReport,
    deviceReport,
    deviceNameReport,
    osReport,
    ageReport,
    genderReport,
    eventReport,
  ]
    .map((r) => r._error)
    .filter(Boolean);

  /** GA4 returns engagementRate as a 0–1 fraction; surface as percent for the UI. */
  function normalizeKpis(raw) {
    const out = { ...raw };
    if (out.engagementRate != null) out.engagementRate = Math.round(out.engagementRate * 1000) / 10;
    return out;
  }

  let currentKpis = normalizeKpis(totalsFromReport(kpiReport));
  let previousKpis = null;
  if (compare) {
    const [cur, prev] = await Promise.all([
      soft(
        runReport(config, {
          dateRanges: [{ startDate: range.start, endDate: range.end }],
          metrics: kpiMetrics.map((name) => ({ name })),
          metricAggregations: ["TOTAL"],
        }),
        "kpi-current",
      ),
      soft(
        runReport(config, {
          dateRanges: [{ startDate: range.compareStart, endDate: range.compareEnd }],
          metrics: kpiMetrics.map((name) => ({ name })),
          metricAggregations: ["TOTAL"],
        }),
        "kpi-previous",
      ),
    ]);
    currentKpis = normalizeKpis(totalsFromReport(cur));
    previousKpis = normalizeKpis(totalsFromReport(prev));
  }

  const events = rowsFromReport(eventReport);
  const eventCount = (name) => events.find((e) => e.eventName === name)?.eventCount || 0;
  const eventUsers = (name) => events.find((e) => e.eventName === name)?.totalUsers || 0;

  const tournamentPageViews = rowsFromReport(pageReport)
    .filter((p) => String(p.pagePathPlusQueryString || "").includes("/tournament"))
    .reduce((sum, p) => sum + (p.screenPageViews || 0), 0);

  const registerCompleted = eventCount("tournament_register");
  const registerUsers = eventUsers("tournament_register");
  const loginEvents = eventCount("login");

  // Flutter AnalyticsService funnel (prod hosting).
  const tracking = {
    tournament_banner_click: {
      configured: true,
      count: eventCount("tournament_banner_click"),
      users: eventUsers("tournament_banner_click"),
      note: "Banner / cover card taps on home and tournaments list.",
    },
    register_click: {
      configured: true,
      count: eventCount("register_click"),
      users: eventUsers("register_click"),
      note: "Register CTA on tournament page / hub.",
    },
    tournament_register: {
      configured: true,
      count: registerCompleted,
      users: registerUsers,
      note: "One event per completed checkout (participant). Use registration_category for per-event counts.",
    },
    registration_category: {
      configured: true,
      count: eventCount("registration_category"),
      users: eventUsers("registration_category"),
      note: "One GA4 event per category row saved (can exceed participant count).",
    },
    login: {
      configured: true,
      count: loginEvents,
      note: "GA4 login event from Google Sign-In.",
    },
    registration_start: {
      configured: true,
      count: eventCount("registration_start"),
      users: eventUsers("registration_start"),
      note: "Fired when the registration sheet opens.",
    },
    payment_initiate: {
      configured: true,
      count: eventCount("payment_initiate") + eventCount("begin_checkout"),
      users: eventUsers("payment_initiate"),
      note: "Razorpay checkout open or offline UPI submit.",
    },
    payment_success: {
      configured: true,
      count: eventCount("payment_success") + eventCount("purchase"),
      users: eventUsers("payment_success"),
      note: "Online payment succeeded; prefer RTDB payment records for verified revenue.",
    },
  };

  const sessions = currentKpis.sessions || 0;
  const funnel = {
    stages: [
      {
        id: "visit",
        label: "Website visit (sessions)",
        value: sessions,
        available: true,
      },
      {
        id: "banner_click",
        label: "Tournament banner clicks",
        value: tracking.tournament_banner_click.count,
        available: tracking.tournament_banner_click.configured,
        note: tracking.tournament_banner_click.note,
      },
      {
        id: "tournament_view",
        label: "Tournament page views",
        value: tournamentPageViews,
        available: true,
        note: "Sum of screenPageViews on paths containing /tournament",
      },
      {
        id: "register_click",
        label: "Register clicks",
        value: tracking.register_click.count,
        available: tracking.register_click.configured,
        note: tracking.register_click.note,
      },
      {
        id: "registration_start",
        label: "Registration started",
        value: tracking.registration_start.count,
        available: tracking.registration_start.configured,
        needsSetup: !tracking.registration_start.configured,
        note: tracking.registration_start.note,
      },
      {
        id: "payment_initiate",
        label: "Payment initiated",
        value: tracking.payment_initiate.count,
        available: tracking.payment_initiate.configured,
        needsSetup: !tracking.payment_initiate.configured,
        note: tracking.payment_initiate.note,
      },
      {
        id: "registration_complete",
        label: "Participants (GA4 users)",
        value: registerUsers,
        available: tracking.tournament_register.configured,
        needsSetup: !tracking.tournament_register.configured,
        note: tracking.tournament_register.note,
      },
    ],
  };

  const conversionRate =
    tournamentPageViews > 0 ? pct(registerUsers, tournamentPageViews) : null;

  const kpis = Object.fromEntries(
    Object.entries(currentKpis).map(([key, value]) => [
      key,
      {
        value,
        compare: previousKpis ? delta(value, previousKpis[key] || 0) : null,
      },
    ]),
  );

  kpis.tournamentPageViews = {
    value: tournamentPageViews,
    compare: null,
  };
  kpis.registrationsGa4 = {
    value: registerUsers,
    compare: null,
    available: true,
  };
  kpis.registrationsGa4Events = {
    value: registerCompleted,
    compare: null,
    available: true,
  };
  kpis.registrationConversionRate = {
    value: conversionRate ?? 0,
    compare: null,
    available: true,
    unit: "percent",
  };
  kpis.logins = { value: loginEvents, compare: null };
  kpis.registration_start = {
    value: tracking.registration_start.count,
    compare: null,
    available: tracking.registration_start.configured,
  };
  kpis.payment_initiate = {
    value: tracking.payment_initiate.count,
    compare: null,
    available: tracking.payment_initiate.configured,
  };

  const payload = {
    configured: true,
    mode: "overview",
    timezone: TZ,
    range,
    compare,
    compareLabel: compare
      ? `${range.compareStart} → ${range.compareEnd}`
      : null,
    refreshedAt: Date.now(),
    measurementId: config.measurementId,
    propertyId: config.propertyId,
    error: sectionErrors.length
      ? `Some GA4 sections failed (${sectionErrors.length}). Available data is shown below.`
      : undefined,
    kpis,
    series: rowsFromReport(seriesReport).map((r) => ({
      date: `${r.date?.slice(0, 4)}-${r.date?.slice(4, 6)}-${r.date?.slice(6, 8)}`,
      activeUsers: r.activeUsers || 0,
      sessions: r.sessions || 0,
      views: r.screenPageViews || 0,
      engagementRate: Math.round((r.engagementRate || 0) * 1000) / 10,
    })),
    sources: rowsFromReport(sourceReport).map((r) => ({
      sourceMedium: r.sessionSourceMedium,
      activeUsers: r.activeUsers || 0,
      sessions: r.sessions || 0,
      engagedSessions: r.engagedSessions || 0,
      engagementRate: Math.round((r.engagementRate || 0) * 1000) / 10,
    })),
    pages: rowsFromReport(pageReport).map((r) => ({
      path: r.pagePathPlusQueryString,
      views: r.screenPageViews || 0,
      users: r.activeUsers || 0,
      engagementRate: Math.round((r.engagementRate || 0) * 1000) / 10,
    })),
    landings: rowsFromReport(landingReport).map((r) => ({
      path: r.landingPagePlusQueryString,
      sessions: r.sessions || 0,
      engagedSessions: r.engagedSessions || 0,
      users: r.activeUsers || 0,
    })),
    geo: rowsFromReport(geoReport),
    cities: rowsFromReport(cityReport)
      .filter((r) => {
        const city = String(r.city || "").trim();
        return city && city !== "(not set)" && city !== "(not provided)";
      })
      .map((r) => ({
        city: r.city,
        country: r.country || "",
        label: r.country ? `${r.city}, ${r.country}` : r.city,
        activeUsers: r.activeUsers || 0,
        sessions: r.sessions || 0,
      })),
    devices: rowsFromReport(deviceReport).map((r) => ({
      deviceCategory: r.deviceCategory,
      activeUsers: r.activeUsers || 0,
      sessions: r.sessions || 0,
      engagementRate: Math.round((r.engagementRate || 0) * 1000) / 10,
    })),
    deviceNames: rowsFromReport(deviceNameReport)
      .filter((r) => {
        const name = String(r.mobileDeviceMarketingName || "").trim();
        return name && name !== "(not set)" && name !== "(not provided)";
      })
      .map((r) => ({
        deviceName: r.mobileDeviceMarketingName,
        activeUsers: r.activeUsers || 0,
        sessions: r.sessions || 0,
      })),
    osBrowsers: rowsFromReport(osReport).map((r) => ({
      label: [r.operatingSystem, r.browser].filter(Boolean).join(" · ") || "—",
      operatingSystem: r.operatingSystem || "",
      browser: r.browser || "",
      activeUsers: r.activeUsers || 0,
      sessions: r.sessions || 0,
    })),
    demographics: (() => {
      const age = rowsFromReport(ageReport)
        .filter((r) => {
          const bracket = String(r.userAgeBracket || "").trim();
          return bracket && bracket !== "(not set)" && bracket !== "unknown";
        })
        .map((r) => ({
          ageBracket: r.userAgeBracket,
          activeUsers: r.activeUsers || 0,
          sessions: r.sessions || 0,
        }));
      const gender = rowsFromReport(genderReport)
        .filter((r) => {
          const g = String(r.userGender || "").trim().toLowerCase();
          return g && g !== "(not set)" && g !== "unknown";
        })
        .map((r) => ({
          gender: r.userGender,
          activeUsers: r.activeUsers || 0,
          sessions: r.sessions || 0,
        }));
      const demoErrors = [ageReport._error, genderReport._error].filter(Boolean);
      const available = age.length > 0 || gender.length > 0;
      return {
        age,
        gender,
        available,
        note: available
          ? "Age and gender from Google Signals (thresholded; small volumes may be hidden)."
          : demoErrors.length
            ? `Demographics unavailable: ${demoErrors[0]}. Enable Google Signals in GA4 Admin → Data collection.`
            : "No demographics yet. Enable Google Signals in GA4 Admin → Data collection, then wait for thresholded data.",
      };
    })(),
    events: events.slice(0, 20),
    funnel,
    tracking,
    business,
    cached: false,
  };

  await writeKey(cacheKey, payload).catch(() => {});
  return payload;
}

export async function buildRealtime() {
  const config = analyticsConfig();
  if (!config.ok) {
    return {
      configured: false,
      error: config.error,
      timezone: TZ,
      refreshedAt: Date.now(),
      mode: "realtime",
    };
  }

  const cacheKey = "ga4-realtime";
  const cached = await readKey(cacheKey, null);
  if (cached && Date.now() - (cached.refreshedAt || 0) < 30_000) {
    return { ...cached, cached: true };
  }

  const emptyRt = { rows: [], metricHeaders: [], dimensionHeaders: [], totals: [] };
  const softRt = (promise, label) =>
    promise.catch((error) => {
      console.warn(`GA4 realtime ${label}:`, error.message || error);
      return { ...emptyRt, _error: error.message || String(error) };
    });

  const [summary, byMinute, pages, sources, devices, geo, cities, events] = await Promise.all([
    softRt(
      runRealtime(config, {
        metrics: [{ name: "activeUsers" }],
      }),
      "summary",
    ),
    softRt(
      runRealtime(config, {
        dimensions: [{ name: "minutesAgo" }],
        metrics: [{ name: "activeUsers" }],
        orderBys: [{ dimension: { dimensionName: "minutesAgo" } }],
        limit: 30,
      }),
      "byMinute",
    ),
    softRt(
      runRealtime(config, {
        dimensions: [{ name: "unifiedScreenName" }],
        metrics: [{ name: "activeUsers" }, { name: "screenPageViews" }],
        orderBys: [{ metric: { metricName: "activeUsers" }, desc: true }],
        limit: 10,
      }).catch(() =>
        runRealtime(config, {
          dimensions: [{ name: "eventName" }],
          metrics: [{ name: "eventCount" }],
          limit: 10,
        }),
      ),
      "pages",
    ),
    softRt(
      runRealtime(config, {
        dimensions: [{ name: "sessionSource" }],
        metrics: [{ name: "activeUsers" }],
        orderBys: [{ metric: { metricName: "activeUsers" }, desc: true }],
        limit: 10,
      }),
      "sources",
    ),
    softRt(
      runRealtime(config, {
        dimensions: [{ name: "deviceCategory" }],
        metrics: [{ name: "activeUsers" }],
        orderBys: [{ metric: { metricName: "activeUsers" }, desc: true }],
      }),
      "devices",
    ),
    softRt(
      runRealtime(config, {
        dimensions: [{ name: "country" }],
        metrics: [{ name: "activeUsers" }],
        orderBys: [{ metric: { metricName: "activeUsers" }, desc: true }],
        limit: 10,
      }),
      "geo",
    ),
    softRt(
      runRealtime(config, {
        dimensions: [{ name: "city" }, { name: "country" }],
        metrics: [{ name: "activeUsers" }],
        orderBys: [{ metric: { metricName: "activeUsers" }, desc: true }],
        limit: 12,
      }),
      "cities",
    ),
    softRt(
      runRealtime(config, {
        dimensions: [{ name: "eventName" }],
        metrics: [{ name: "eventCount" }],
        orderBys: [{ metric: { metricName: "eventCount" }, desc: true }],
        limit: 15,
      }),
      "events",
    ),
  ]);

  const payload = {
    configured: true,
    mode: "realtime",
    timezone: TZ,
    window: "Last 30 minutes (GA4 Realtime)",
    refreshedAt: Date.now(),
    activeUsers: totalsFromReport(summary).activeUsers || 0,
    byMinute: rowsFromReport(byMinute).map((r) => ({
      minutesAgo: Number(r.minutesAgo) || 0,
      activeUsers: r.activeUsers || 0,
    })),
    pages: rowsFromReport(pages),
    sources: rowsFromReport(sources),
    devices: rowsFromReport(devices),
    geo: rowsFromReport(geo),
    cities: rowsFromReport(cities)
      .filter((r) => {
        const city = String(r.city || "").trim();
        return city && city !== "(not set)" && city !== "(not provided)";
      })
      .map((r) => ({
        city: r.city,
        country: r.country || "",
        label: r.country ? `${r.city}, ${r.country}` : r.city,
        activeUsers: r.activeUsers || 0,
      })),
    events: rowsFromReport(events),
    note: "GA4 Realtime can lag by up to a few minutes; this is not instantaneous.",
    cached: false,
  };

  await writeKey(cacheKey, payload).catch(() => {});
  return payload;
}
