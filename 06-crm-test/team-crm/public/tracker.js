/** Sports1 CRM — Tournament Tracker: entries, money, and notification delivery. */

export function trackerStateDefaults() {
  return {
    tracker: null,
    trackerLoading: false,
    trackerTid: localStorage.getItem("sports1-crm-tracker-tid") || "",
    trackerFilter: "all",
    trackerCategory: "all",
  };
}

export function trackerNavIcon() {
  return `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M8 21h8"/><path d="M12 17v4"/><path d="M7 4h10v5a5 5 0 0 1-10 0V4Z"/><path d="M17 5h3v2a3 3 0 0 1-3 3"/><path d="M7 5H4v2a3 3 0 0 0 3 3"/></svg>`;
}

function esc(value) {
  return String(value ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

function rupees(paise) {
  return new Intl.NumberFormat("en-IN", {
    style: "currency",
    currency: "INR",
    maximumFractionDigits: paise % 100 ? 2 : 0,
  }).format((Number(paise) || 0) / 100);
}

function ago(ms) {
  const diff = Math.round((Date.now() - ms) / 60000);
  if (diff < 1) return "just now";
  if (diff < 60) return `${diff} min ago`;
  const hours = Math.round(diff / 60);
  if (hours < 24) return `${hours} h ago`;
  return `${Math.round(hours / 24)} d ago`;
}

function when(ms) {
  if (!ms) return "";
  return new Intl.DateTimeFormat("en-IN", {
    timeZone: "Asia/Kolkata",
    day: "numeric",
    month: "short",
    hour: "numeric",
    minute: "2-digit",
  }).format(new Date(ms));
}

function startDate(iso) {
  if (!iso) return "—";
  const [y, m, d] = String(iso).slice(0, 10).split("-").map(Number);
  if (!y) return "—";
  return new Intl.DateTimeFormat("en-IN", { day: "numeric", month: "short", year: "numeric", timeZone: "UTC" }).format(Date.UTC(y, m - 1, d));
}

function daysUntil(iso) {
  if (!iso) return null;
  const start = Date.parse(`${String(iso).slice(0, 10)}T00:00:00+05:30`);
  if (Number.isNaN(start)) return null;
  return Math.ceil((start - Date.now()) / 86400000);
}

/// `mixedDoubles` → "Mixed Doubles", `plus35MensDoubles` → "35+ Men's Doubles", `u19BoysSingles` → "U19 Boys Singles".
export function categoryLabel(name) {
  if (!name) return "—";
  return String(name)
    .replace(/^plus(\d+)/i, "$1+ ")
    .replace(/^(u|o)(\d+)/i, (_, a, n) => `${a.toUpperCase()}${n} `)
    .replace(/([a-z])([A-Z])/g, "$1 $2")
    .replace(/\bmens\b/i, "Men's")
    .replace(/\bwomens\b/i, "Women's")
    .replace(/\s+/g, " ")
    .trim()
    .replace(/^./, (c) => c.toUpperCase());
}

const STATUS_TEXT = {
  sent: "Sent",
  failed: "Failed",
  pending: "Pending",
  unknown: "Check",
  skipped: "Skipped",
  na: "N/A",
  none: "Not sent yet",
};

function chip(cell) {
  const status = cell?.status || "none";
  const mark = { sent: "✓", failed: "✕", pending: "…", unknown: "?", skipped: "⦸", na: "–", none: "—" }[status];
  const tip = [STATUS_TEXT[status], cell?.detail, cell?.at ? when(cell.at) : ""].filter(Boolean).join(" · ");
  return `<span class="tt-chip ${status}" title="${esc(tip)}">${mark}${cell?.detail && status !== "sent" && status !== "na" && status !== "none" ? `<small>${esc(cell.detail)}</small>` : ""}</span>`;
}

export async function loadTracker(state, api, { force = false } = {}) {
  if (!state.password || state.trackerLoading) return;
  state.trackerLoading = true;
  state.render?.();
  try {
    const params = new URLSearchParams();
    if (state.trackerTid) params.set("tid", state.trackerTid);
    if (force) params.set("refresh", "1");
    state.tracker = await api("GET", `/api/tracker?${params}`);
    state.trackerTid = state.tracker.selected || state.trackerTid;
  } catch (error) {
    if (error.message !== "auth") {
      state.tracker = { configured: false, error: error.message || "Could not load the tracker.", refreshedAt: Date.now() };
    }
  } finally {
    state.trackerLoading = false;
    state.render?.();
  }
}

export function selectTrackerTournament(state, api, tid) {
  state.trackerTid = tid;
  state.trackerCategory = "all";
  localStorage.setItem("sports1-crm-tracker-tid", tid);
  return loadTracker(state, api);
}

function hasIssue(row) {
  return row.email_.status === "failed" || Object.values(row.wa).some((c) => c.status === "failed" || c.status === "unknown");
}

function visibleRows(state) {
  const rows = state.tracker?.rows || [];
  const q = String(state.query || "").trim().toLowerCase();
  return rows.filter((row) => {
    if (state.trackerCategory !== "all" && row.category !== state.trackerCategory) return false;
    if (state.trackerFilter === "confirmed" && !["paid", "free"].includes(row.paymentStatus)) return false;
    if (state.trackerFilter === "pending" && row.paymentStatus !== "pending") return false;
    if (state.trackerFilter === "issues" && !hasIssue(row)) return false;
    if (!q) return true;
    return [row.firstName, row.lastName, row.email, row.phone, row.category, categoryLabel(row.category), row.tournamentName]
      .some((v) => String(v || "").toLowerCase().includes(q));
  });
}

function healthTone(value) {
  if (value == null) return "calm";
  if (value >= 100) return "good";
  if (value >= 90) return "warn";
  return "bad";
}

function kpiCard({ label, value, caption, accent, tone = "neutral", bar = null }) {
  return `
    <article class="metric tt-kpi ${tone}" style="--accent:${accent}">
      <span>${esc(label)}</span>
      <strong>${value}</strong>
      ${bar == null ? "" : `<div class="bar tt-bar"><i style="width:${Math.max(0, Math.min(100, bar))}%"></i></div>`}
      <em>${esc(caption)}</em>
    </article>`;
}

function kpis(data) {
  const k = data.kpis;
  const t = data.tournament;
  const fill = k.capacity ? (k.entries / k.capacity) * 100 : 0;
  const days = t ? daysUntil(t.start) : null;
  const pctText = (v) => (v == null ? "—" : `${v % 1 ? v.toFixed(1) : v}%`);
  const statusCaption = (v, ok, failed, noun) =>
    v == null ? `No ${noun} attempted yet` : failed ? `${failed} failed · ${ok} delivered` : `All ${ok} ${noun} working`;
  return `
    <section class="metrics tt-kpis" aria-label="Tournament KPIs">
      ${kpiCard({
        label: "Entries",
        value: `${k.entries}<small>/${k.capacity || "—"}</small>`,
        caption: `${Math.round(fill)}% full · across all categories`,
        accent: "var(--court)",
        bar: fill,
      })}
      ${kpiCard({
        label: "Money received",
        value: esc(rupees(k.receivedPaise)),
        caption: k.offlinePaise
          ? `Razorpay ${rupees(k.gatewayPaise)} · UPI ${rupees(k.offlinePaise)}`
          : `${k.paidEntries} paid entr${k.paidEntries === 1 ? "y" : "ies"} · fees ${rupees(k.entryFeePaise)}`,
        accent: "var(--lime)",
      })}
      ${kpiCard({
        label: "Email sent success",
        value: esc(pctText(k.emailPct)),
        caption: statusCaption(k.emailPct, k.emailSent, k.emailFailed, "emails"),
        accent: k.emailPct == null ? "#94A3B8" : k.emailPct >= 100 ? "var(--lime)" : "var(--red)",
        tone: healthTone(k.emailPct),
      })}
      ${kpiCard({
        label: "WhatsApp sent success",
        value: esc(pctText(k.waPct)),
        caption: statusCaption(k.waPct, k.waSent, k.waFailed, "messages"),
        accent: k.waPct == null ? "#94A3B8" : k.waPct >= 100 ? "var(--lime)" : "var(--red)",
        tone: healthTone(k.waPct),
      })}
      ${kpiCard({
        label: "Participants",
        value: esc(k.participants),
        caption: `${k.registrations} registration${k.registrations === 1 ? "" : "s"} · ${k.waOptedOut} opted out of WhatsApp`,
        accent: "var(--blue)",
      })}
      ${kpiCard({
        label: "Pending payment",
        value: esc(k.pendingPayment),
        caption: k.waitlist ? `${k.waitlist} on waitlist` : "Not counted in entries",
        accent: k.pendingPayment ? "var(--amber)" : "#94A3B8",
        tone: k.pendingPayment ? "warn" : "calm",
      })}
      ${kpiCard({
        label: "Needs attention",
        value: esc(k.issues),
        caption: k.issues ? "People with a failed email or WhatsApp" : k.waRetrying ? `${k.waRetrying} WhatsApp retrying` : "Nothing failed",
        accent: k.issues ? "var(--red)" : "#94A3B8",
        tone: k.issues ? "bad" : "calm",
      })}
      ${t ? kpiCard({
        label: days != null && days >= 0 ? "Starts in" : "Started",
        value: esc(days == null ? "—" : days > 0 ? `${days} day${days === 1 ? "" : "s"}` : days === 0 ? "Today" : `${-days} d ago`),
        caption: `${startDate(t.start)} · ${t.status || "—"}`,
        accent: "var(--violet)",
      }) : ""}
    </section>`;
}

function templatePanel(data) {
  const totals = data.templateTotals || {};
  return `
    <section class="panel">
      <h2>WhatsApp by template <small>${data.logsAvailable ? "Failures read from Cloud Functions logs" : "Function logs unavailable — failures inferred from send logs only"}</small></h2>
      <div class="tt-templates">
        ${(data.templates || [])
          .map((t) => {
            const row = totals[t.id] || { sent: 0, failed: 0, pending: 0 };
            const total = row.sent + row.failed;
            const pct = total ? Math.round((row.sent / total) * 100) : null;
            const tone = pct == null ? "calm" : pct >= 100 ? "good" : "bad";
            return `
            <div class="tt-template ${tone}">
              <b>${esc(t.label)}</b>
              <code>${esc(t.template)}</code>
              <div class="tt-template-nums">
                <span class="ok">✓ ${row.sent}</span>
                <span class="bad">✕ ${row.failed}</span>
                ${row.pending ? `<span class="wait">… ${row.pending}</span>` : ""}
                <strong>${pct == null ? "Not sent yet" : `${pct}%`}</strong>
              </div>
            </div>`;
          })
          .join("")}
      </div>
    </section>`;
}

function categoryPanel(data) {
  const cats = data.categories || [];
  if (!cats.length) return "";
  return `
    <section class="panel">
      <h2>Entries by category <small>Confirmed / capacity</small></h2>
      <div class="people">
        ${cats
          .map((c) => {
            const pct = c.capacity ? Math.round((c.entries / c.capacity) * 100) : 0;
            return `<div class="person"><b>${esc(categoryLabel(c.category))}</b><b>${c.entries}/${c.capacity || "—"}${c.pending ? ` <small class="tt-muted">+${c.pending} pending</small>` : ""}</b><div class="bar"><i style="width:${pct}%"></i></div></div>`;
          })
          .join("")}
      </div>
    </section>`;
}

function paymentBadge(row) {
  const map = { paid: "done", free: "doing", pending: "soon", failed: "blocked" };
  const text = row.onWaitlist ? `${row.paymentStatus || "—"} · waitlist` : row.paymentStatus || "—";
  return `<span class="badge ${map[row.paymentStatus] || "todo"}">${esc(text)}</span>`;
}

function table(state, data) {
  const rows = visibleRows(state);
  const all = data.rows || [];
  const issues = all.filter(hasIssue).length;
  const cats = [...new Set(all.map((r) => r.category).filter(Boolean))].sort();
  const pills = [
    ["all", `All · ${all.length}`],
    ["confirmed", "Confirmed"],
    ["pending", "Pending payment"],
    ["issues", `Issues · ${issues}`],
  ];
  const showTournament = data.selected === "all";
  return `
    <section class="panel tt-table-panel">
      <h2>Participants <small>${rows.length} of ${all.length} people · players and partners</small></h2>
      <div class="filters">
        ${pills.map(([id, name]) => `<button type="button" class="pill ${state.trackerFilter === id ? "on" : ""}" data-action="tracker-filter" data-value="${id}">${esc(name)}</button>`).join("")}
        <select class="filter-select" data-action="tracker-category" aria-label="Category">
          <option value="all">All categories</option>
          ${cats.map((c) => `<option value="${esc(c)}" ${state.trackerCategory === c ? "selected" : ""}>${esc(categoryLabel(c))}</option>`).join("")}
        </select>
        <input class="search" type="search" placeholder="Search name, email, phone…" value="${esc(state.query)}" data-action="search">
      </div>
      ${rows.length ? `
      <div class="table-wrap tt-wrap"><table class="tt-table">
        <thead>
          <tr>
            <th rowspan="2">First name</th>
            <th rowspan="2">Last name</th>
            <th rowspan="2">Email</th>
            <th rowspan="2">Phone</th>
            ${showTournament ? `<th rowspan="2">Tournament</th>` : ""}
            <th rowspan="2">Category</th>
            <th rowspan="2">Payment</th>
            <th rowspan="2" class="tt-c">Email sent</th>
            <th colspan="${(data.templates || []).length}" class="tt-c tt-group">WhatsApp sent</th>
            <th rowspan="2">Registered</th>
          </tr>
          <tr>${(data.templates || []).map((t) => `<th class="tt-c tt-sub" title="${esc(t.template)}">${esc(t.label)}</th>`).join("")}</tr>
        </thead>
        <tbody>
          ${rows
            .map(
              (row) => `<tr class="${hasIssue(row) ? "tt-issue" : ""}">
              <td class="first"><b>${esc(row.firstName || "—")}</b><span class="sub">${esc(row.role)}</span></td>
              <td>${esc(row.lastName || "—")}</td>
              <td>${row.email ? `<a href="mailto:${esc(row.email)}">${esc(row.email)}</a>` : "—"}</td>
              <td class="tt-nowrap">${row.phone ? `<a href="tel:${esc(row.phone)}">${esc(row.phone)}</a>` : "—"}</td>
              ${showTournament ? `<td>${esc(row.tournamentName)}</td>` : ""}
              <td class="tt-nowrap">${esc(categoryLabel(row.category))}</td>
              <td>${paymentBadge(row)}</td>
              <td class="tt-c">${chip(row.email_)}</td>
              ${(data.templates || []).map((t) => `<td class="tt-c">${chip(row.wa[t.id])}</td>`).join("")}
              <td class="tt-nowrap">${esc(when(row.registeredAt) || "—")}</td>
            </tr>`,
            )
            .join("")}
        </tbody>
      </table></div>
      <div class="tt-legend">
        <span class="tt-chip sent">✓</span> Sent
        <span class="tt-chip failed">✕</span> Failed
        <span class="tt-chip pending">…</span> Pending / retrying
        <span class="tt-chip unknown">?</span> Partly delivered
        <span class="tt-chip skipped">⦸</span> Opted out / no number
        <span class="tt-chip none">—</span> Not sent yet
        <span class="tt-chip na">–</span> Not applicable
      </div>` : `<p class="empty">${all.length ? "No participants match these filters." : "No registrations for this tournament yet."}</p>`}
    </section>`;
}

export function trackerPage(state, { header, icons }) {
  const data = state.tracker;
  const tournaments = data?.tournaments || [];
  const select = `
    <select class="filter-select tt-tournament" data-action="tracker-tournament" aria-label="Tournament" ${tournaments.length ? "" : "disabled"}>
      ${tournaments.length ? "" : `<option selected>Loading tournaments…</option>`}
      <option value="all" ${state.trackerTid === "all" && tournaments.length ? "selected" : ""}>All tournaments</option>
      ${tournaments.map((t) => `<option value="${esc(t.id)}" ${data?.selected === t.id ? "selected" : ""}>${esc(t.name)}${t.isFriendly ? " (friendly)" : ""} · ${esc(startDate(t.start))}</option>`).join("")}
    </select>`;
  const tools = `
    ${select}
    <button class="btn soft" data-action="tracker-export" ${data?.rows?.length ? "" : "disabled"}>Export CSV</button>
    <button class="btn soft" data-action="tracker-refresh" ${state.trackerLoading ? "disabled" : ""}>${icons.refresh}${state.trackerLoading ? "Refreshing…" : "Refresh"}</button>`;
  const title = "Tournament Tracker";
  const subtitle = "Entries, money, and whether every player got their email and WhatsApp.";

  if (!data && state.trackerLoading) {
    return `${header(title, subtitle, tools)}<div class="ga-skeleton"><div></div><div></div><div></div><div></div></div>`;
  }
  if (!data || data.configured === false || data.error) {
    return `${header(title, subtitle, tools)}<section class="panel"><h2>Could not load tournaments</h2><p class="empty">${esc(data?.error || "Tap Refresh to try again.")}</p></section>`;
  }
  return `
    ${header(title, subtitle, tools)}
    <div class="ga-meta-line" style="margin-bottom:14px">
      <span>Updated <b>${ago(data.refreshedAt)}</b>${data.cached ? " · cached" : ""}</span>
      ${data.tournament ? `<span>Venue <b>${esc(data.tournament.location || "—")}</b></span>` : ""}
      <span>Source <b>Firebase + Cloud Functions logs</b></span>
    </div>
    ${kpis(data)}
    <div class="grid-2 tt-grid">
      ${templatePanel(data)}
      ${categoryPanel(data)}
    </div>
    ${table(state, data)}`;
}

export function exportTrackerCsv(state) {
  const data = state.tracker;
  if (!data?.rows?.length) return;
  const rows = visibleRows(state);
  const templates = data.templates || [];
  const text = (cell) => {
    const s = STATUS_TEXT[cell?.status || "none"];
    return cell?.detail && cell.status !== "sent" ? `${s} (${cell.detail})` : s;
  };
  const head = [
    "Tournament", "First Name", "Last Name", "Email", "Phone", "Role", "Category", "Payment Status",
    "Amount Paid (INR)", "Registered At (IST)", "Email Confirmation",
    ...templates.map((t) => `WhatsApp: ${t.label}`),
  ];
  const body = rows.map((r) => [
    r.tournamentName, r.firstName, r.lastName, r.email, r.phone, r.role, categoryLabel(r.category),
    r.onWaitlist ? `${r.paymentStatus} (waitlist)` : r.paymentStatus, r.role === "Player" ? r.amountPaid : "",
    when(r.registeredAt), text(r.email_), ...templates.map((t) => text(r.wa[t.id])),
  ]);
  const cell = (v) => `"${String(v ?? "").replaceAll('"', '""')}"`;
  const csv = [head, ...body].map((r) => r.map(cell).join(",")).join("\n");
  const name = data.selected === "all" ? "all-tournaments" : (data.tournament?.name || "tournament").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
  const link = document.createElement("a");
  link.href = URL.createObjectURL(new Blob(["\ufeff", csv], { type: "text/csv;charset=utf-8" }));
  link.download = `sports1-${name}-participants.csv`;
  link.click();
  URL.revokeObjectURL(link.href);
}
