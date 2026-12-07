/** Sports1 CRM — GA4 Analytics view (historical + realtime). */

function channelSummary(sources) {
  const buckets = { organic: 0, direct: 0, referral: 0, social: 0, paid: 0 };
  for (const row of sources) {
    const key = String(row.sourceMedium || "").toLowerCase();
    const users = Number(row.activeUsers) || 0;
    if (key.includes("organic")) buckets.organic += users;
    else if (key.includes("(direct)") || key === "direct / (none)") buckets.direct += users;
    else if (key.includes("referral")) buckets.referral += users;
    else if (key.includes("social")) buckets.social += users;
    else if (/\b(cpc|ppc|paid)\b/.test(key)) buckets.paid += users;
  }
  return buckets;
}

const KPI_META = {
  totalUsers: {
    label: "Total users",
    tip: "Users with at least one session in the selected period (GA4 totalUsers).",
  },
  registration_start: {
    label: "Registration starts",
    tip: "GA4 registration_start when the registration sheet opens (Flutter prod).",
  },
  payment_initiate: {
    label: "Payment initiated",
    tip: "GA4 payment_initiate / begin_checkout when Razorpay or offline UPI checkout starts.",
  },
  activeUsers: {
    label: "Active users",
    tip: "Users who engaged with the site in the selected period (GA4 activeUsers).",
  },
  newUsers: {
    label: "New users",
    tip: "Users who interacted with the site for the first time.",
  },
  sessions: {
    label: "Sessions",
    tip: "Session starts in the selected period.",
  },
  engagedSessions: {
    label: "Engaged sessions",
    tip: "Sessions that lasted >10s, had a conversion, or 2+ page/screen views.",
  },
  engagementRate: {
    label: "Engagement rate",
    tip: "Engaged sessions ÷ sessions.",
    unit: "percent",
  },
  averageSessionDuration: {
    label: "Avg engagement time",
    tip: "Average session duration reported by GA4 (seconds).",
    unit: "seconds",
  },
  screenPageViews: {
    label: "Views",
    tip: "Page / screen views in the period.",
  },
  screenPageViewsPerUser: {
    label: "Views / active user",
    tip: "Average views per active user.",
  },
  tournamentPageViews: {
    label: "Tournament page views",
    tip: "Views on paths containing /tournament.",
  },
  registrationsGa4: {
    label: "Participants (GA4 users)",
    tip: "Unique users with tournament_register in this period. Before Oct 2026 this could be inflated when one checkout logged multiple category events — use RTDB unique participants for ground truth.",
  },
  registrationsGa4Events: {
    label: "Registration events (GA4)",
    tip: "Raw tournament_register event count. Often equals checkouts; historically could count once per category.",
  },
  registrationConversionRate: {
    label: "Reg. conversion (views→users)",
    tip: "Unique tournament_register users ÷ tournament page views.",
    unit: "percent",
  },
  logins: {
    label: "Login events",
    tip: "GA4 login events from Google Sign-In.",
  },
};

function formatValue(value, unit) {
  if (value == null || Number.isNaN(value)) return "—";
  if (unit === "percent") return `${Number(value).toFixed(1)}%`;
  if (unit === "seconds") {
    const s = Math.round(Number(value));
    if (s < 60) return `${s}s`;
    return `${Math.floor(s / 60)}m ${s % 60}s`;
  }
  const n = Number(value);
  if (n >= 1000000) return `${(n / 1000000).toFixed(1)}M`;
  if (n >= 1000) return `${(n / 1000).toFixed(1)}k`;
  return Number.isInteger(n) ? String(n) : n.toFixed(1);
}

function formatDelta(compare) {
  if (!compare || compare.pct == null) return `<em class="delta neut">No comparison</em>`;
  const arrow = compare.direction === "up" ? "▲" : compare.direction === "down" ? "▼" : "•";
  const cls =
    compare.direction === "up" ? "up" : compare.direction === "down" ? "down" : "neut";
  const pct = compare.pct == null ? "n/a" : `${compare.pct > 0 ? "+" : ""}${compare.pct}%`;
  return `<em class="delta ${cls}">${arrow} ${pct} vs prior period</em>`;
}

function sparkline(values, color = "#0D9488") {
  const nums = values.map(Number).filter((n) => Number.isFinite(n));
  if (nums.length < 2) return `<div class="spark empty-spark">Not enough points</div>`;
  const max = Math.max(...nums, 1);
  const min = Math.min(...nums, 0);
  const span = Math.max(max - min, 1);
  const w = 320;
  const h = 72;
  const pts = nums
    .map((v, i) => {
      const x = (i / (nums.length - 1)) * w;
      const y = h - ((v - min) / span) * (h - 8) - 4;
      return `${x},${y}`;
    })
    .join(" ");
  return `<svg class="spark" viewBox="0 0 ${w} ${h}" preserveAspectRatio="none" role="img" aria-label="Trend"><polyline fill="none" stroke="${color}" stroke-width="2.5" points="${pts}"/></svg>`;
}

function barRows(items, labelKey, valueKey) {
  const max = Math.max(1, ...items.map((i) => Number(i[valueKey]) || 0));
  if (!items.length) return `<p class="empty">No data for this filter.</p>`;
  return items
    .map((item) => {
      const value = Number(item[valueKey]) || 0;
      const pct = Math.round((value / max) * 100);
      return `<div class="bar-row"><div class="bar-meta"><b title="${esc(item[labelKey])}">${esc(truncate(item[labelKey], 42))}</b><span>${formatValue(value)}</span></div><div class="bar-track"><i style="width:${pct}%"></i></div></div>`;
    })
    .join("");
}

function truncate(value, n) {
  const s = String(value ?? "");
  return s.length > n ? `${s.slice(0, n - 1)}…` : s;
}

function esc(value) {
  return String(value ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

function ago(ms) {
  const diff = Math.round((Date.now() - ms) / 60000);
  if (diff < 1) return "just now";
  if (diff < 60) return `${diff} min ago`;
  const hours = Math.round(diff / 60);
  if (hours < 24) return `${hours} h ago`;
  return `${Math.round(hours / 24)} d ago`;
}

function inrFromPaise(paise) {
  return new Intl.NumberFormat("en-IN", {
    style: "currency",
    currency: "INR",
    maximumFractionDigits: 0,
  }).format((Number(paise) || 0) / 100);
}

function kpiCard(key, block) {
  const meta = KPI_META[key] || { label: key, tip: "" };
  if (block?.available === false) {
    return `<article class="metric ga-kpi needs-setup" title="${esc(meta.tip)}"><span>${esc(meta.label)}</span><strong>Not tracked</strong><em>Configure event · see Tracking status</em></article>`;
  }
  const unit = block?.unit || meta.unit;
  return `<article class="metric ga-kpi" title="${esc(meta.tip)}"><span>${esc(meta.label)}</span><strong>${esc(formatValue(block?.value, unit))}</strong>${formatDelta(block?.compare)}</article>`;
}

function funnelHtml(funnel) {
  const stages = funnel?.stages || [];
  if (!stages.length) return `<p class="empty">Funnel unavailable.</p>`;
  return `<div class="funnel">${stages
    .map((stage, i) => {
      const next = stages[i + 1];
      let drop = "";
      if (next && stage.available && next.available && stage.value > 0) {
        const rate = Math.round((next.value / stage.value) * 1000) / 10;
        drop = `<div class="funnel-drop">${rate}% continue</div>`;
      } else if (next?.needsSetup || stage.needsSetup) {
        drop = `<div class="funnel-drop muted">Setup required</div>`;
      }
      const value = stage.needsSetup ? "—" : formatValue(stage.value);
      return `<div class="funnel-step ${stage.needsSetup ? "needs" : ""}"><b>${esc(stage.label)}</b><strong>${esc(value)}</strong>${stage.note ? `<span>${esc(stage.note)}</span>` : ""}${drop}</div>`;
    })
    .join("")}</div>`;
}

function trackingHtml(tracking) {
  const rows = Object.entries(tracking || {}).map(([id, row]) => {
    const status = row.configured
      ? `<b class="badge done">Live</b>`
      : `<b class="badge soon">Needs setup</b>`;
    return `<div class="list-row"><div><b>${esc(id)}</b><span class="sub">${esc(row.note || "")}</span></div>${status}</div>`;
  });
  return rows.join("") || `<p class="empty">No event status.</p>`;
}

export function analyticsStateDefaults() {
  return {
    analyticsTab: "overview", // overview | realtime
    analyticsRange: "last7",
    analyticsCompare: true,
    analyticsCustomStart: "",
    analyticsCustomEnd: "",
    analyticsSeriesMetric: "activeUsers",
    analytics: null,
    analyticsRealtime: null,
    analyticsLoading: false,
    analyticsError: "",
    analyticsRealtimeTimer: null,
  };
}

export function analyticsNavIcon() {
  return `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M4 19V5"/><path d="M4 19h16"/><path d="M8 16v-5"/><path d="M12 16V8"/><path d="M16 16v-3"/><circle cx="18.5" cy="6.5" r="2.5"/></svg>`;
}

async function fetchAnalytics(state, path) {
  const response = await fetch(path, {
    method: "GET",
    headers: { Authorization: `Bearer ${state.password}` },
  });
  const json = await response.json().catch(() => ({}));
  if (response.status === 401) {
    const err = new Error("auth");
    throw err;
  }
  if (!response.ok) {
    return {
      configured: json.configured ?? false,
      error: json.error || "Could not load analytics.",
      detail: json.detail,
      refreshedAt: json.refreshedAt || Date.now(),
      ...json,
    };
  }
  return json;
}

export async function loadAnalytics(state, _api, { force = false, mode } = {}) {
  if (!state.password) return;
  const tab = mode || state.analyticsTab;
  state.analyticsLoading = true;
  state.analyticsError = "";
  if (typeof state.render === "function") state.render();

  try {
    if (tab === "realtime") {
      const path = force
        ? "/api/analytics?mode=realtime&refresh=1"
        : "/api/analytics?mode=realtime";
      state.analyticsRealtime = await fetchAnalytics(state, path);
    } else {
      const params = new URLSearchParams({
        mode: "overview",
        range: state.analyticsRange,
        compare: state.analyticsCompare ? "1" : "0",
      });
      if (state.analyticsRange === "custom") {
        params.set("start", state.analyticsCustomStart);
        params.set("end", state.analyticsCustomEnd);
      }
      if (force) params.set("refresh", "1");
      state.analytics = await fetchAnalytics(state, `/api/analytics?${params}`);
    }
  } catch (error) {
    if (error.message === "auth") {
      state.password = "";
      localStorage.removeItem("sports1-crm-password");
      state.error = "That password is not right.";
    } else {
      state.analyticsError = error.message || "Could not load analytics.";
      const payload = {
        configured: false,
        error: state.analyticsError,
        refreshedAt: Date.now(),
      };
      if (tab === "realtime") state.analyticsRealtime = payload;
      else state.analytics = payload;
    }
  } finally {
    state.analyticsLoading = false;
    if (typeof state.render === "function") state.render();
  }
}

export function startRealtimePolling(state, api) {
  stopRealtimePolling(state);
  state.analyticsRealtimeTimer = setInterval(() => {
    if (state.view !== "analytics" || state.analyticsTab !== "realtime") return;
    if (state.analyticsLoading || state.modal) return;
    loadAnalytics(state, api, { mode: "realtime" });
  }, 45000);
}

export function stopRealtimePolling(state) {
  if (state.analyticsRealtimeTimer) {
    clearInterval(state.analyticsRealtimeTimer);
    state.analyticsRealtimeTimer = null;
  }
}

export function analyticsPage(state, { header, icons }) {
  const tools = `
    <div class="ga-tabs">
      <button type="button" class="btn soft ${state.analyticsTab === "overview" ? "on" : ""}" data-action="ga-tab" data-tab="overview">Historical</button>
      <button type="button" class="btn soft ${state.analyticsTab === "realtime" ? "on" : ""}" data-action="ga-tab" data-tab="realtime"><span class="live-dot"></span>Real-Time</button>
    </div>
    <button class="btn soft" data-action="ga-refresh" ${state.analyticsLoading ? "disabled" : ""}>${icons.refresh}${state.analyticsLoading ? "Refreshing…" : "Refresh"}</button>
  `;

  if (state.analyticsTab === "realtime") {
    return realtimePage(state, header, tools);
  }
  return overviewPage(state, header, tools);
}

function filterBar(state, data) {
  const range = data?.range;
  return `
    <section class="ga-filters panel">
      <div class="ga-filter-row">
        <label>Date range
          <select data-action="ga-range">
            <option value="last7" ${state.analyticsRange === "last7" ? "selected" : ""}>Last 7 days</option>
            <option value="last30" ${state.analyticsRange === "last30" ? "selected" : ""}>Last 30 days</option>
            <option value="last90" ${state.analyticsRange === "last90" ? "selected" : ""}>Last 90 days</option>
            <option value="thisWeek" ${state.analyticsRange === "thisWeek" ? "selected" : ""}>This week</option>
            <option value="thisMonth" ${state.analyticsRange === "thisMonth" ? "selected" : ""}>This month</option>
            <option value="prevMonth" ${state.analyticsRange === "prevMonth" ? "selected" : ""}>Previous month</option>
            <option value="custom" ${state.analyticsRange === "custom" ? "selected" : ""}>Custom range</option>
          </select>
        </label>
        <label class="ga-check"><input type="checkbox" data-action="ga-compare" ${state.analyticsCompare ? "checked" : ""}> Compare to previous period</label>
        <div class="ga-meta-line">
          <span>Timezone <b>Asia/Kolkata (IST)</b></span>
          <span>Updated <b>${data?.refreshedAt ? ago(data.refreshedAt) : "—"}</b>${data?.cached ? " · cached" : ""}</span>
          ${range ? `<span>Showing <b>${esc(range.label)}</b></span>` : ""}
          ${data?.compareLabel ? `<span>vs <b>${esc(data.compareLabel)}</b></span>` : ""}
        </div>
      </div>
      ${
        state.analyticsRange === "custom"
          ? `<div class="ga-filter-row"><label>Start <input type="date" data-action="ga-start" value="${esc(state.analyticsCustomStart)}"></label>
             <label>End <input type="date" data-action="ga-end" value="${esc(state.analyticsCustomEnd)}"></label>
             <button type="button" class="btn primary small" data-action="ga-apply-custom">Apply</button></div>`
          : ""
      }
    </section>`;
}

function overviewPage(state, header, tools) {
  const data = state.analytics;
  if (!data && state.analyticsLoading) {
    return `${header("Analytics", "Website traffic & behaviour from GA4.", tools)}${filterBar(state, null)}<div class="ga-skeleton"><div></div><div></div><div></div><div></div></div>`;
  }
  if (!data) {
    return `${header("Analytics", "Website traffic & behaviour from GA4.", tools)}${filterBar(state, null)}<p class="empty">Open Analytics or tap Refresh to load GA4.</p>`;
  }
  if (data.error && data.configured === false) {
    return `${header("Analytics", "Website traffic & behaviour from GA4.", tools)}
      ${filterBar(state, data)}
      <section class="panel ga-setup">
        <h2>Connect GA4 to finish setup</h2>
        <p>${esc(data.error)}</p>
        <ol>
          <li>In GA4 Admin → Property settings, copy the numeric <b>Property ID</b>.</li>
          <li>Create a Google Cloud service account and grant it <b>Viewer</b> on that GA4 property.</li>
          <li>On Netlify site <b>sports1-crm</b>, set <code>GA4_PROPERTY_ID</code> and <code>GOOGLE_SERVICE_ACCOUNT_JSON</code>.</li>
          <li>Redeploy the CRM, then tap Refresh.</li>
        </ol>
        <p class="sub">Measurement ID on the site is <code>G-5KMGT2208H</code>. Secrets stay on the server — never in the browser.</p>
      </section>`;
  }

  const kpis = data.kpis || {};
  const seriesMetric = state.analyticsSeriesMetric || "activeUsers";
  const seriesValues = (data.series || []).map((r) => r[seriesMetric] || 0);
  const business = data.business || {};
  const channels = channelSummary(data.sources || []);

  return `
    ${header(
      "Analytics",
      `GA4 property ${esc(data.propertyId || "—")} · ${esc(data.measurementId || "")}`,
      tools,
    )}
    ${filterBar(state, data)}
    ${data.error ? `<p class="error" style="margin:0 0 14px">${esc(data.error)}</p>` : ""}

    <h2 class="ga-section-title">Website traffic</h2>
    <section class="metrics">
      ${["totalUsers", "activeUsers", "newUsers", "sessions", "engagedSessions", "engagementRate", "averageSessionDuration", "screenPageViews", "screenPageViewsPerUser"]
        .map((k) => kpiCard(k, kpis[k]))
        .join("")}
    </section>

    <h2 class="ga-section-title">Acquisition</h2>
    <section class="metrics">
      ${metricLite("Organic search", channels.organic, "source/medium contains organic")}
      ${metricLite("Direct", channels.direct, "(direct) / (none)")}
      ${metricLite("Referral", channels.referral, "referral medium")}
      ${metricLite("Social", channels.social, "social / social-media")}
      ${metricLite("Paid", channels.paid, "cpc / paid / ppc")}
    </section>

    <h2 class="ga-section-title">Conversion signals (GA4)</h2>
    <section class="metrics">
      ${[
        "tournamentPageViews",
        "registrationsGa4",
        "registrationsGa4Events",
        "registrationConversionRate",
        "logins",
        "registration_start",
        "payment_initiate",
      ]
        .map((k) => kpiCard(k, kpis[k]))
        .join("")}
    </section>

    <div class="grid-2 ga-grid">
      <section class="panel">
        <h2>Traffic overview
          <small>
            <select data-action="ga-series">
              <option value="activeUsers" ${seriesMetric === "activeUsers" ? "selected" : ""}>Active users</option>
              <option value="sessions" ${seriesMetric === "sessions" ? "selected" : ""}>Sessions</option>
              <option value="views" ${seriesMetric === "views" ? "selected" : ""}>Views</option>
              <option value="engagementRate" ${seriesMetric === "engagementRate" ? "selected" : ""}>Engagement rate</option>
            </select>
          </small>
        </h2>
        ${sparkline(seriesValues)}
        <div class="ga-legend">${esc(KPI_META[seriesMetric === "views" ? "screenPageViews" : seriesMetric]?.label || seriesMetric)} by day</div>
      </section>
      <section class="panel">
        <h2>User acquisition <small>source / medium</small></h2>
        ${barRows(data.sources || [], "sourceMedium", "activeUsers")}
      </section>
    </div>

    <div class="grid-2 ga-grid">
      <section class="panel">
        <h2>Top pages <small>by views</small></h2>
        ${barRows(data.pages || [], "path", "views")}
      </section>
      <section class="panel">
        <h2>Top landing pages <small>by sessions</small></h2>
        ${barRows(data.landings || [], "path", "sessions")}
      </section>
    </div>

    <div class="grid-2 ga-grid">
      <section class="panel">
        <h2>Conversion funnel <small>available stages only</small></h2>
        ${funnelHtml(data.funnel)}
      </section>
      <section class="panel">
        <h2>Tracking status <small>event instrumentation</small></h2>
        ${trackingHtml(data.tracking)}
      </section>
    </div>

    <h2 class="ga-section-title">Audience · location &amp; devices</h2>
    <div class="grid-2 ga-grid">
      <section class="panel">
        <h2>Top cities <small>active users</small></h2>
        ${barRows(data.cities || [], "label", "activeUsers")}
      </section>
      <section class="panel">
        <h2>Geography <small>by country</small></h2>
        ${barRows(data.geo || [], "country", "activeUsers")}
      </section>
    </div>

    <div class="grid-2 ga-grid">
      <section class="panel">
        <h2>Device category <small>desktop / mobile / tablet</small></h2>
        ${barRows(data.devices || [], "deviceCategory", "activeUsers")}
      </section>
      <section class="panel">
        <h2>Device names <small>mobile marketing name</small></h2>
        ${
          (data.deviceNames || []).length
            ? barRows(data.deviceNames, "deviceName", "activeUsers")
            : `<p class="empty">No named mobile devices in this range (desktops often show as not set).</p>`
        }
      </section>
    </div>

    <div class="grid-2 ga-grid">
      <section class="panel">
        <h2>OS &amp; browser <small>active users</small></h2>
        ${barRows(data.osBrowsers || [], "label", "activeUsers")}
      </section>
      <section class="panel">
        <h2>Demographics <small>age &amp; gender</small></h2>
        ${demographicsHtml(data.demographics)}
      </section>
    </div>

    <section class="panel ga-business">
      <h2>Business performance <small>Sports1 RTDB · not GA4</small></h2>
      ${
        !business.available
          ? `<p class="empty">${esc(business.error || "Registration records unavailable.")}</p>`
          : `<section class="metrics">
              ${metricLite("Unique participants", business.uniqueParticipants, "Distinct players in period (RTDB)")}
              ${metricLite("Category entries", business.totalRegistrations, "Registration rows (one per event/category)")}
              ${metricLite("Paid", business.paidCount, "paymentStatus = paid")}
              ${metricLite("Pending payment", business.pendingCount, "Awaiting confirmation")}
              ${metricLite("Collected fees", inrFromPaise(business.collectedPaise), "Sum of amountPaidPaise")}
            </section>
            <div class="grid-2">
              <div><h3 class="ga-h3">By tournament</h3>${barRows(business.byTournament || [], "tournamentId", "count")}</div>
              <div><h3 class="ga-h3">By category</h3>${barRows(business.byCategory || [], "category", "count")}</div>
            </div>
            <p class="sub">${esc(business.note || "")}</p>`
      }
    </section>
  `;
}

function metricLite(label, value, sub) {
  return `<article class="metric"><span>${esc(label)}</span><strong>${esc(formatValue(value))}</strong><em>${esc(sub || "")}</em></article>`;
}

function realtimePage(state, header, tools) {
  const data = state.analyticsRealtime;
  if (!data && state.analyticsLoading) {
    return `${header("Analytics · Real-Time", "Last ~30 minutes from GA4 Realtime.", tools)}<div class="ga-skeleton"><div></div><div></div></div>`;
  }
  if (!data) {
    return `${header("Analytics · Real-Time", "Last ~30 minutes from GA4 Realtime.", tools)}<p class="empty">Tap Refresh to load live activity.</p>`;
  }
  if (data.error && data.configured === false) {
    return `${header("Analytics · Real-Time", "Last ~30 minutes from GA4 Realtime.", tools)}
      <section class="panel ga-setup"><h2>GA4 not connected</h2><p>${esc(data.error)}</p></section>`;
  }

  const minutes = [...(data.byMinute || [])].sort((a, b) => b.minutesAgo - a.minutesAgo);
  return `
    ${header(
      "Analytics · Real-Time",
      `${esc(data.window || "Last 30 minutes")} · updated ${data.refreshedAt ? ago(data.refreshedAt) : "—"}`,
      tools,
    )}
    <div class="ga-live-banner"><span class="live-pill">LIVE</span> ${esc(data.note || "GA4 Realtime may lag by a few minutes.")}</div>
    ${data.error ? `<p class="error">${esc(data.error)}</p>` : ""}
    <section class="metrics">
      <article class="metric" style="--accent:var(--lime)"><span>Active users · 30 min</span><strong>${esc(formatValue(data.activeUsers))}</strong><em>GA4 Realtime</em></article>
    </section>
    <div class="grid-2 ga-grid">
      <section class="panel">
        <h2>Active users by minute</h2>
        ${sparkline(minutes.map((m) => m.activeUsers), "#84CC16")}
      </section>
      <section class="panel">
        <h2>Top active screens / events</h2>
        ${barRows(
          (data.pages || []).map((p) => ({
            label: p.unifiedScreenName || p.eventName || "—",
            value: p.activeUsers || p.eventCount || p.screenPageViews || 0,
          })),
          "label",
          "value",
        )}
      </section>
    </div>
    <div class="grid-2 ga-grid">
      <section class="panel"><h2>Sources</h2>${barRows(data.sources || [], "sessionSource", "activeUsers")}</section>
      <section class="panel"><h2>Devices</h2>${barRows(data.devices || [], "deviceCategory", "activeUsers")}</section>
    </div>
    <div class="grid-2 ga-grid">
      <section class="panel"><h2>Top cities</h2>${barRows(data.cities || [], "label", "activeUsers")}</section>
      <section class="panel"><h2>Geography</h2>${barRows(data.geo || [], "country", "activeUsers")}</section>
    </div>
    <div class="grid-2 ga-grid">
      <section class="panel"><h2>Recent events</h2>${barRows(data.events || [], "eventName", "eventCount")}</section>
    </div>
  `;
}

function demographicsHtml(demo) {
  if (!demo) return `<p class="empty">Demographics unavailable.</p>`;
  if (!demo.available) {
    return `<p class="empty">${esc(demo.note || "No demographics data yet.")}</p>`;
  }
  return `
    <div class="ga-demo-block">
      <h3 class="ga-h3">Age</h3>
      ${(demo.age || []).length ? barRows(demo.age, "ageBracket", "activeUsers") : `<p class="empty">No age brackets.</p>`}
    </div>
    <div class="ga-demo-block">
      <h3 class="ga-h3">Gender</h3>
      ${(demo.gender || []).length ? barRows(demo.gender, "gender", "activeUsers") : `<p class="empty">No gender split.</p>`}
    </div>
    <p class="sub">${esc(demo.note || "")}</p>
  `;
}
