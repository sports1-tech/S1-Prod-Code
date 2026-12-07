/** Sports1 CRM — UptimeRobot status dashboard. */

export function uptimeStateDefaults() {
  return {
    uptime: null,
    uptimeLoading: false,
    uptimeError: "",
    uptimeFilter: "all",
  };
}

export function uptimeNavIcon() {
  return `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 3v3"/><path d="M12 18v3"/><path d="M3 12h3"/><path d="M18 12h3"/><circle cx="12" cy="12" r="4"/><path d="m16.2 7.8 2-2"/><path d="m5.8 16.2-2 2"/><path d="m16.2 16.2 2 2"/><path d="m5.8 7.8-2-2"/></svg>`;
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

function prettyTime(ms) {
  if (!ms) return "—";
  return new Intl.DateTimeFormat("en-IN", {
    timeZone: "Asia/Kolkata",
    day: "numeric",
    month: "short",
    hour: "numeric",
    minute: "2-digit",
  }).format(new Date(ms));
}

function msLabel(ms) {
  if (ms == null || Number.isNaN(ms)) return "—";
  return `${Math.round(ms)} ms`;
}

function pctLabel(value) {
  if (value == null || Number.isNaN(value)) return "—";
  return `${Number(value).toFixed(3)}%`;
}

function sparkline(values, color = "#0D9488") {
  const nums = values.map(Number).filter((n) => Number.isFinite(n));
  if (nums.length < 2) {
    return `<div class="spark empty-spark">Waiting for more checks</div>`;
  }
  const max = Math.max(...nums, 1);
  const min = Math.min(...nums, 0);
  const span = Math.max(max - min, 1);
  const w = 320;
  const h = 64;
  const pts = nums
    .map((v, i) => {
      const x = (i / (nums.length - 1)) * w;
      const y = h - ((v - min) / span) * (h - 10) - 5;
      return `${x},${y}`;
    })
    .join(" ");
  return `<svg class="spark" viewBox="0 0 ${w} ${h}" preserveAspectRatio="none" aria-hidden="true"><polyline fill="none" stroke="${color}" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" points="${pts}"/></svg>`;
}

async function fetchUptime(state, path) {
  const response = await fetch(path, {
    method: "GET",
    headers: { Authorization: `Bearer ${state.password}` },
  });
  const json = await response.json().catch(() => ({}));
  if (response.status === 401) throw new Error("auth");
  if (!response.ok) {
    return {
      configured: json.configured ?? false,
      error: json.error || "Could not load uptime.",
      detail: json.detail,
      refreshedAt: json.refreshedAt || Date.now(),
      ...json,
    };
  }
  return json;
}

export async function loadUptime(state, { force = false } = {}) {
  if (!state.password) return;
  state.uptimeLoading = true;
  state.uptimeError = "";
  if (typeof state.render === "function") state.render();
  try {
    const path = force ? "/api/uptime?refresh=1" : "/api/uptime";
    state.uptime = await fetchUptime(state, path);
  } catch (error) {
    if (error.message === "auth") {
      state.password = "";
      localStorage.removeItem("sports1-crm-password");
      state.error = "That password is not right.";
    } else {
      state.uptimeError = error.message || "Could not load uptime.";
      state.uptime = {
        configured: false,
        error: state.uptimeError,
        refreshedAt: Date.now(),
      };
    }
  } finally {
    state.uptimeLoading = false;
    if (typeof state.render === "function") state.render();
  }
}

function setupCard(data) {
  return `
    <section class="panel up-setup">
      <h2>Connect UptimeRobot</h2>
      <p>${esc(data?.error || "Add your UptimeRobot API key to show live site health.")}</p>
      <ol>
        <li>Open <b>UptimeRobot → My Settings → API</b> and copy the account API key.</li>
        <li>In Netlify → <b>sports1-crm</b> → Environment variables, set <code>UPTIMEROBOT_API_KEY</code>.</li>
        <li>Redeploy the CRM site, then tap Refresh.</li>
      </ol>
      <p class="up-hint">Health probe already live: <a href="https://sports1.co.in/health.json" target="_blank" rel="noreferrer">sports1.co.in/health.json</a></p>
    </section>
  `;
}

function hero(summary) {
  const allUp = summary?.allUp;
  const tone = allUp ? "good" : summary?.down > 0 ? "bad" : "warn";
  const title = allUp
    ? "All systems operational"
    : summary?.down > 0
      ? "Incidents detected"
      : "Monitoring sports1";
  const sub = allUp
    ? "sports1.co.in is responding normally."
    : summary?.down > 0
      ? "One or more monitors are down — check alerts on sports190531@gmail.com."
      : "Waiting for monitor status.";
  return `
    <section class="up-hero ${tone}">
      <div>
        <div class="up-hero-kicker"><span class="up-pulse"></span>${allUp ? "LIVE · UP" : "LIVE · ATTENTION"}</div>
        <h2>${title}</h2>
        <p>${esc(sub)}</p>
      </div>
      <div class="up-hero-links">
        <a class="btn soft" href="${esc(summary?.siteUrl || "https://sports1.co.in")}" target="_blank" rel="noreferrer">Open site</a>
        <a class="btn soft" href="${esc(summary?.healthUrl || "https://sports1.co.in/health.json")}" target="_blank" rel="noreferrer">Health JSON</a>
      </div>
    </section>
  `;
}

function kpiIcon(id) {
  const icons = {
    all: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/></svg>`,
    up: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M20 6 9 17l-5-5"/></svg>`,
    down: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="9"/><path d="M12 8v5"/><path d="M12 16h.01"/></svg>`,
    response: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M13 2 3 14h9l-1 8 10-12h-9l1-8z"/></svg>`,
    week: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M3 12a9 9 0 1 0 9-9"/><path d="M3 3v6h6"/></svg>`,
    paused: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="6" y="5" width="4" height="14" rx="1"/><rect x="14" y="5" width="4" height="14" rx="1"/></svg>`,
  };
  return icons[id] || icons.all;
}

function kpiGrid(summary, filter = "all") {
  const down = Number(summary?.down || 0);
  const paused = Number(summary?.paused || 0);
  const week = Number(summary?.weekUptime);
  const cards = [
    {
      id: "all",
      label: "Monitors",
      value: summary?.monitors ?? "—",
      tip: "Tracked endpoints",
      accent: "var(--court)",
      tone: "neutral",
    },
    {
      id: "up",
      label: "Up now",
      value: summary?.up ?? "—",
      tip: "Healthy checks",
      accent: "var(--lime)",
      tone: "good",
    },
    {
      id: "down",
      label: "Down",
      value: summary?.down ?? "—",
      tip: down > 0 ? "Needs attention" : "All clear",
      accent: down > 0 ? "var(--red)" : "#94A3B8",
      tone: down > 0 ? "bad" : "calm",
    },
    {
      id: "response",
      label: "Avg response",
      value: msLabel(summary?.averageResponseMs),
      tip: "Across monitors",
      accent: "var(--blue)",
      tone: "neutral",
    },
    {
      id: "week",
      label: "7-day uptime",
      value: pctLabel(summary?.weekUptime),
      tip: Number.isFinite(week) && week >= 99.9 ? "Rock solid" : "Custom ratio",
      accent: "var(--violet)",
      tone: "neutral",
    },
    {
      id: "paused",
      label: "Paused",
      value: summary?.paused ?? "—",
      tip: paused > 0 ? "Not checking" : "None paused",
      accent: paused > 0 ? "var(--amber)" : "#94A3B8",
      tone: paused > 0 ? "warn" : "calm",
    },
  ];
  return `
    <section class="metrics up-kpis" aria-label="Uptime KPIs">
      ${cards
        .map((card) => {
          const on = filter === card.id ? "on" : "";
          return `
        <button type="button" class="metric up-kpi ${esc(card.tone)} ${on}" style="--accent:${card.accent}"
          data-action="uptime-filter" data-filter="${esc(card.id)}"
          title="Show ${esc(card.label).toLowerCase()}">
          <div class="up-kpi-top">
            <span>${esc(card.label)}</span>
            <i class="up-kpi-icon" aria-hidden="true">${kpiIcon(card.id)}</i>
          </div>
          <strong>${esc(card.value)}</strong>
          <em>${esc(card.tip)}</em>
        </button>`;
        })
        .join("")}
    </section>
  `;
}

function filterMonitors(monitors, filter) {
  if (!filter || filter === "all" || filter === "response" || filter === "week") {
    return monitors;
  }
  return monitors.filter((m) => {
    const key = m.status?.key;
    if (filter === "up") return key === "up";
    if (filter === "down") return key === "down" || key === "seems_down";
    if (filter === "paused") return key === "paused";
    return true;
  });
}

function monitorCard(monitor) {
  const tone = monitor.status?.tone || "muted";
  const series = monitor.sparkline || [];
  const uptime = monitor.uptime || {};
  return `
    <article class="panel up-monitor">
      <div class="up-monitor-top">
        <div>
          <div class="up-status ${esc(tone)}">${esc(monitor.status?.label || "Unknown")}</div>
          <h3>${esc(monitor.name)}</h3>
          <a class="up-url" href="${esc(monitor.url)}" target="_blank" rel="noreferrer">${esc(monitor.url)}</a>
        </div>
        <div class="up-monitor-meta">
          <div><span>Interval</span><b>every ${Math.round((monitor.intervalSec || 300) / 60)} min</b></div>
          <div><span>Avg response</span><b>${esc(msLabel(monitor.averageResponseMs))}</b></div>
        </div>
      </div>
      <div class="up-chart">
        <div class="ga-section-title">Response time</div>
        ${sparkline(series, tone === "down" ? "#EF4444" : "#0D9488")}
        <div class="ga-legend">Latest checks · lower is faster</div>
      </div>
      <div class="up-ratios">
        <div><span>24h</span><b>${esc(pctLabel(uptime.day))}</b></div>
        <div><span>7d</span><b>${esc(pctLabel(uptime.week))}</b></div>
        <div><span>30d</span><b>${esc(pctLabel(uptime.month))}</b></div>
        <div><span>365d</span><b>${esc(pctLabel(uptime.year))}</b></div>
      </div>
      <div class="up-logs">
        <div class="ga-section-title">Recent events</div>
        ${
          (monitor.logs || []).length
            ? monitor.logs
                .slice(0, 6)
                .map(
                  (log) => `
              <div class="list-row">
                <div>
                  <b class="up-log-${esc(log.kind)}">${esc(log.label)}</b>
                  ${log.reason ? `<span class="sub">${esc(log.reason)}</span>` : ""}
                  ${log.durationSec ? `<span class="sub">Lasted ${esc(log.durationLabel)}</span>` : ""}
                </div>
                <span>${esc(prettyTime(log.at))}</span>
              </div>`,
                )
                .join("")
            : `<p class="empty">No downtime events yet — looking good.</p>`
        }
      </div>
    </article>
  `;
}

export function uptimePage(state, { header, icons }) {
  const tools = `
    <button class="btn soft" data-action="uptime-refresh" ${state.uptimeLoading ? "disabled" : ""}>
      ${icons.refresh}${state.uptimeLoading ? "Refreshing…" : "Refresh"}
    </button>
  `;
  const data = state.uptime;

  if (!data && state.uptimeLoading) {
    return `${header("Uptime", "Live site health from UptimeRobot.", tools)}
      <div class="ga-skeleton"><div></div><div></div><div></div><div></div></div>`;
  }

  if (!data?.configured) {
    return `${header("Uptime", "Live site health from UptimeRobot.", tools)}${setupCard(data)}`;
  }

  const filter = state.uptimeFilter || "all";
  const monitors = filterMonitors(data.monitors || [], filter);
  const filterLabel =
    filter === "up"
      ? "Up"
      : filter === "down"
        ? "Down"
        : filter === "paused"
          ? "Paused"
          : "All";
  return `
    ${header("Uptime", "Live site health from UptimeRobot for sports1.co.in.", tools)}
    <div class="ga-meta-line" style="margin-bottom:14px">
      <span>Updated <b>${data.refreshedAt ? ago(data.refreshedAt) : "—"}</b>${data.cached ? " · cached" : ""}</span>
      <span>Source <b>UptimeRobot</b></span>
    </div>
    ${hero(data.summary)}
    ${kpiGrid(data.summary, filter)}
    <div class="up-section-head">
      <div class="ga-section-title" style="margin:0">Monitors</div>
      <span class="up-filter-chip">${esc(filterLabel)} · ${monitors.length}</span>
    </div>
    <div class="up-monitor-grid" id="up-monitors">
      ${monitors.map(monitorCard).join("") || `<p class="empty">No monitors in this view. Tap a KPI card to change the filter.</p>`}
    </div>
  `;
}
