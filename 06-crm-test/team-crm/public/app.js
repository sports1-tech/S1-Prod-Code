import {
  analyticsStateDefaults,
  analyticsNavIcon,
  analyticsPage,
  loadAnalytics,
  startRealtimePolling,
  stopRealtimePolling,
} from "./analytics.js";
import {
  uptimeStateDefaults,
  uptimeNavIcon,
  uptimePage,
  loadUptime,
} from "./uptime.js";
import {
  trackerStateDefaults,
  trackerNavIcon,
  trackerPage,
  loadTracker,
  selectTrackerTournament,
  exportTrackerCsv,
} from "./tracker.js";
import {
  fixthisStateDefaults,
  fixthisNavIcon,
  fixthisPage,
  loadFixthis,
  saveFixthis,
} from "./fixthis.js";

const KEY = "sports1-crm-password";
const empty = () => ({ tasks: [], expenses: [], product: [], calls: [], meta: {} });

const statuses = [
  ["todo", "Not started"],
  ["doing", "In progress"],
  ["blocked", "Blocked"],
  ["done", "Done"],
];
const stages = [
  ["backlog", "Backlog"],
  ["todo", "To do"],
  ["doing", "In progress"],
  ["review", "In review"],
  ["done", "Shipped"],
];
const types = [
  ["feature", "Feature"],
  ["bug", "Bug"],
  ["improvement", "Improvement"],
  ["research", "Research"],
];
const priorities = [
  ["p0", "P0 · Urgent"],
  ["p1", "P1 · High"],
  ["p2", "P2 · Medium"],
  ["p3", "P3 · Low"],
];
const spenders = ["Yash Dubal", "Suraj Patel", "Benjim Mathew"];

function spenderOf(value) {
  const raw = String(value || "").trim();
  const first = raw.toLowerCase().split(/\s+/)[0] || "";
  if (!first) return "";
  const match = spenders.find((name) => {
    const own = name.toLowerCase().split(" ")[0];
    return own === first || (first.length >= 4 && own.startsWith(first.slice(0, 4)));
  });
  return match || raw;
}

const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

const state = {
  password: localStorage.getItem(KEY) || "",
  view: "overview",
  data: empty(),
  modal: null,
  error: "",
  taskFilter: "open",
  trackFilter: "all",
  query: "",
  financeMonth: monthKey(new Date()),
  productType: "all",
  productSprint: "all",
  productOwner: "all",
  callFilter: "due",
  busy: false,
  meta: null,
  metaLoading: false,
  metaFilter: "all",
  ...analyticsStateDefaults(),
  ...uptimeStateDefaults(),
  ...trackerStateDefaults(),
  ...fixthisStateDefaults(),
  render: null,
};

const app = document.querySelector("#app");
const toastNode = document.querySelector("#toast");

function monthKey(date) {
  return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}`;
}
function dayKey(date) {
  return `${monthKey(date)}-${String(date.getDate()).padStart(2, "0")}`;
}
function shiftDay(day, days) {
  const [y, m, d] = String(day || dayKey(new Date())).split("-").map(Number);
  const date = new Date(Date.UTC(y, (m || 1) - 1, d || 1));
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
}
function prettyDay(day) {
  if (!day) return "—";
  const [y, m, d] = day.split("-").map(Number);
  return `${d} ${months[m - 1]} ${y}`;
}
function etaMs(eta) {
  return eta ? new Date(`${eta}:00+05:30`).getTime() : NaN;
}
function prettyEta(eta) {
  const ms = etaMs(eta);
  if (Number.isNaN(ms)) return "—";
  return new Intl.DateTimeFormat("en-IN", {
    timeZone: "Asia/Kolkata",
    day: "numeric",
    month: "short",
    hour: "numeric",
    minute: "2-digit",
  }).format(new Date(ms));
}
function ago(ms) {
  const diff = Math.round((Date.now() - ms) / 60000);
  if (diff < 1) return "just now";
  if (diff < 60) return `${diff} min ago`;
  const hours = Math.round(diff / 60);
  if (hours < 24) return `${hours} h ago`;
  return `${Math.round(hours / 24)} d ago`;
}
function timing(task) {
  if (task.status === "done") return { kind: "done", text: "Done" };
  const ms = etaMs(task.eta);
  if (Number.isNaN(ms)) return { kind: "later", text: "No ETA" };
  const left = ms - Date.now();
  if (left < 0) return { kind: "overdue", text: `Overdue ${span(-left)}` };
  if (left <= 86400000) return { kind: "soon", text: `Due in ${span(left)}` };
  return { kind: "later", text: `Due in ${span(left)}` };
}
function span(ms) {
  const mins = Math.round(ms / 60000);
  if (mins < 60) return `${mins} min`;
  const hours = Math.round(mins / 60);
  if (hours < 48) return `${hours} h`;
  return `${Math.round(hours / 24)} days`;
}
function label(list, value) {
  return list.find((item) => item[0] === value)?.[1] || value;
}
function rupees(paise) {
  return new Intl.NumberFormat("en-IN", {
    style: "currency",
    currency: "INR",
    maximumFractionDigits: paise % 100 ? 2 : 0,
  }).format(paise / 100);
}
function uid() {
  return `t${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`;
}
function esc(value) {
  return String(value ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}
function toast(message) {
  toastNode.textContent = message;
  toastNode.classList.add("show");
  clearTimeout(toast.timer);
  toast.timer = setTimeout(() => toastNode.classList.remove("show"), 2600);
}

async function api(method, path = "/api/crm", body) {
  const response = await fetch(path, {
    method,
    headers: {
      Authorization: `Bearer ${state.password}`,
      ...(body ? { "Content-Type": "application/json" } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const json = await response.json().catch(() => ({}));
  if (response.status === 401) {
    state.password = "";
    localStorage.removeItem(KEY);
    state.error = "That password is not right.";
    render();
    throw new Error("auth");
  }
  if (!response.ok) throw new Error(json.error || "Something went wrong. Try again.");
  return json;
}

async function load() {
  state.data = { ...empty(), ...(await api("GET")) };
}

let chain = Promise.resolve();
function change(edit, message = "Saved") {
  const run = chain.then(async () => {
    await load();
    const next = structuredClone(state.data);
    delete next.meta;
    edit(next);
    state.data = { ...empty(), ...(await api("PUT", "/api/crm", next)) };
    toast(message);
    render();
  });
  chain = run.catch((error) => {
    if (error.message !== "auth") toast(error.message);
  });
  return chain;
}

const icons = {
  overview: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="3" width="7" height="9" rx="1.5"/><rect x="14" y="3" width="7" height="5" rx="1.5"/><rect x="14" y="12" width="7" height="9" rx="1.5"/><rect x="3" y="16" width="7" height="5" rx="1.5"/></svg>`,
  tasks: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="4" y="4" width="16" height="16" rx="3"/><path d="m8 12 2.5 2.5L16 9"/></svg>`,
  progress: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M4 19h16"/><rect x="5" y="11" width="3" height="6" rx="1"/><rect x="10.5" y="7" width="3" height="10" rx="1"/><rect x="16" y="4" width="3" height="13" rx="1"/></svg>`,
  finance: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="6" width="18" height="13" rx="2"/><path d="M3 10h18M7 15h3"/></svg>`,
  product: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="4" width="5" height="16" rx="1.5"/><rect x="10" y="4" width="5" height="11" rx="1.5"/><rect x="17" y="4" width="4" height="7" rx="1.5"/></svg>`,
  left: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><path d="m15 18-6-6 6-6"/></svg>`,
  right: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><path d="m9 18 6-6-6-6"/></svg>`,
  plus: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><path d="M12 5v14M5 12h14"/></svg>`,
  mail: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="5" width="18" height="14" rx="2"/><path d="m3 7 9 6 9-6"/></svg>`,
  meta: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 3 4 7v5c0 5 3.5 8.5 8 9 4.5-.5 8-4 8-9V7l-8-4Z"/><path d="M9 12h6M12 9v6"/></svg>`,
  calls: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M6.5 4.5h3l1.5 3.5-2 1.2a12 12 0 0 0 6 6l1.2-2 3.5 1.5v3A2 2 0 0 1 17.7 19 15 15 0 0 1 5 6.3a2 2 0 0 1 1.5-1.8Z"/></svg>`,
  analytics: null,
  uptime: null,
  refresh: `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><path d="M21 12a9 9 0 1 1-2.6-6.3"/><path d="M21 3v6h-6"/></svg>`,
};
icons.analytics = analyticsNavIcon();
icons.uptime = uptimeNavIcon();
icons.tracker = trackerNavIcon();
icons.fixthis = fixthisNavIcon();

const views = [
  ["overview", "Overview"],
  ["calls", "Lead Generator Tracker"],
  ["tracker", "Tournament Tracker"],
  ["tasks", "Task Manager"],
  ["product", "Product Tracker"],
  ["progress", "Progress Tracker"],
  ["finance", "Finance Manager"],
  ["analytics", "Analytics"],
  ["uptime", "Uptime"],
  ["fixthis", "Fix this"],
  ["meta", "META Campaign"],
];

function render() {
  if (!state.password) {
    stopRealtimePolling(state);
    app.innerHTML = lockScreen();
    return;
  }
  const nav = (cls) =>
    views
      .map(
        ([id, name]) =>
          `<button type="button" class="nav-btn ${state.view === id ? "on" : ""}" data-action="view" data-view="${id}">${icons[id]}<span>${cls === "mobile" ? name.split(" ")[0] : name}</span></button>`,
      )
      .join("");
  app.innerHTML = `
    <div class="shell">
      <aside class="side">
        <div class="brand"><img src="icon.svg" alt=""><div><b>Sports1 CRM</b><span>Team workspace</span></div></div>
        ${nav("side")}
        <div class="spacer"></div>
        ${mailState()}
        <button type="button" class="nav-btn" data-action="sign-out">Sign out</button>
      </aside>
      <main class="main">${page()}</main>
      <nav class="mobile-nav">${nav("mobile")}</nav>
    </div>
    ${state.modal ? modal() : ""}
  `;
}

function mailState() {
  const meta = state.data.meta || {};
  if (!meta.mailReady) {
    return `<div class="mail-state"><b><i class="dot off"></i>Email reminders paused</b>Email is not configured on this site.</div>`;
  }
  const run = meta.lastRun ? `Last check ${ago(meta.lastRun.at)}` : "First check runs within 15 min";
  return `<div class="mail-state"><b><i class="dot"></i>Auto reminders on</b>${esc(run)}. Owners get an email 24 h before the ETA, at the ETA, and daily while overdue.</div>`;
}

function lockScreen() {
  return `
    <div class="lock-wrap">
      <form class="lock" data-action="unlock">
        <img src="icon.svg" alt="">
        <h1>Sports1 CRM</h1>
        <p>Tasks, the product board, progress, and team expenses in one place, with automatic email reminders.</p>
        <label for="password">Team password</label>
        <input id="password" name="password" type="password" autocomplete="current-password" required autofocus>
        ${state.error ? `<p class="error">${esc(state.error)}</p>` : ""}
        <button class="btn primary" type="submit" style="width:100%;justify-content:center;margin-top:16px">Open CRM</button>
      </form>
    </div>`;
}

function page() {
  if (state.view === "calls") return callsPage();
  if (state.view === "tasks") return tasksPage();
  if (state.view === "product") return productPage();
  if (state.view === "progress") return progressPage();
  if (state.view === "finance") return financePage();
  if (state.view === "analytics") return analyticsPage(state, { header, icons });
  if (state.view === "uptime") return uptimePage(state, { header, icons });
  if (state.view === "tracker") return trackerPage(state, { header, icons });
  if (state.view === "meta") return metaPage();
  if (state.view === "fixthis") return fixthisPage(state, { header });
  return overviewPage();
}

function inr(amount) {
  const n = Number(amount) || 0;
  return new Intl.NumberFormat("en-IN", {
    style: "currency",
    currency: "INR",
    maximumFractionDigits: 2,
  }).format(n);
}

async function loadMeta(force = false, { quiet = false } = {}) {
  if (!state.password) return;
  if (state.metaLoading) return;
  state.metaLoading = true;
  if (!quiet) render();
  try {
    const path = force ? "/api/meta?refresh=1" : "/api/meta";
    state.meta = await api("GET", path);
  } catch (error) {
    if (error.message !== "auth") {
      state.meta = {
        configured: false,
        error: error.message || "Could not load Meta data.",
        refreshedAt: Date.now(),
      };
      if (!quiet) toast(error.message);
    }
  } finally {
    state.metaLoading = false;
    render();
  }
}

/** WhatsApp Meta spend for the current calendar month (INR). */
function whatsappSpendThisMonthInr() {
  const row = state.meta?.spend?.thisMonth || state.meta?.spend?.last30;
  if (!row || state.meta?.configured === false) return 0;
  return Number(row.cost) || 0;
}

function metaPage() {
  const data = state.meta;
  const tools = `<button class="btn soft" data-action="meta-refresh" ${state.metaLoading ? "disabled" : ""}>${icons.refresh}${state.metaLoading ? "Refreshing…" : "Refresh"}</button>`;
  if (!data && state.metaLoading) {
    return `${header("META Campaign", "WhatsApp + email campaign pulse from Meta.", tools)}<p class="empty">Loading Meta data…</p>`;
  }
  if (!data) {
    return `${header("META Campaign", "WhatsApp + email campaign pulse from Meta.", tools)}<p class="empty">Open this tab or tap Refresh to load campaign data.</p>`;
  }
  if (data.error && !data.configured) {
    return `${header("META Campaign", "WhatsApp + email campaign pulse from Meta.", tools)}
      <section class="panel"><p class="empty">${esc(data.error)}</p></section>`;
  }

  const counts = data.templates?.counts || {};
  const msg7 = data.messages?.last7 || {};
  const msg30 = data.messages?.last30 || {};
  const spend7 = data.spend?.last7 || {};
  const spend30 = data.spend?.last30 || {};
  const phone = (data.phones || [])[0] || {};
  const account = data.account || {};
  const email = data.email || {};
  const items = (data.templates?.items || []).filter((t) =>
    state.metaFilter === "all" ? true : t.bucket === state.metaFilter,
  );
  const daily = data.messages?.daily || [];
  const maxSent = Math.max(1, ...daily.map((d) => d.sent || 0));

  return `
    ${header(
      "META Campaign",
      `Live WhatsApp + email overview · updated ${data.refreshedAt ? ago(data.refreshedAt) : "—"}${data.cached ? " (cached)" : ""}`,
      tools,
    )}
    ${data.error ? `<p class="error" style="margin:0 0 14px">${esc(data.error)}</p>` : ""}
    <section class="metrics">
      ${metric("WA spend · month", inr((data.spend?.thisMonth || {}).cost), (data.spend?.thisMonth || {}).estimated ? "Estimated from deliveries" : `${(data.spend?.thisMonth || {}).volume || 0} billable msgs`, "var(--blue)")}
      ${metric("WA spend · 7d", inr(spend7.cost), spend7.estimated ? "Estimated from deliveries" : `${spend7.volume || 0} billable msgs`, "var(--violet)")}
      ${metric("WA spend · 30d", inr(spend30.cost), spend30.estimated ? "Estimated from deliveries" : `${spend30.volume || 0} billable msgs`, "var(--court)")}
      ${metric("Email spend", inr(email.spendInr || 0), email.smtpReady ? "Gmail SMTP · ₹0 / msg" : "SMTP not set on CRM", "var(--lime)")}
      ${metric("Sent · 7d", String(msg7.sent || 0), `${msg7.delivered || 0} delivered · ${msg7.failed || 0} failed`, "var(--court)")}
      ${metric("Templates OK", String(counts.approved || 0), `${counts.pending || 0} pending · ${counts.rejected || 0} rejected`, "var(--court)")}
      ${metric("Can send?", account.canSend === "AVAILABLE" ? "Yes" : account.canSend || "—", phone.display || "No phone", account.canSend === "AVAILABLE" ? "var(--lime)" : "var(--amber)")}
    </section>

    <div class="grid-2 meta-grid">
      <section class="panel">
        <h2>Account health <small>${esc(account.name || "Sports1")}</small></h2>
        <div class="meta-kv">
          <div><span>Verification</span><b class="badge ${account.verification === "verified" ? "done" : "soon"}">${esc(account.verification || "—")}</b></div>
          <div><span>WABA review</span><b class="badge ${account.review === "APPROVED" ? "done" : "soon"}">${esc(account.review || "—")}</b></div>
          <div><span>Phone</span><b>${esc(phone.display || "—")}</b></div>
          <div><span>Status</span><b>${esc(phone.status || "—")} · ${esc(phone.mode || "")}</b></div>
          <div><span>Quality</span><b class="badge ${String(phone.quality).toUpperCase() === "GREEN" ? "done" : "soon"}">${esc(phone.quality || "—")}</b></div>
          <div><span>Daily limit</span><b>${esc(phone.tier || "—")}</b></div>
        </div>
        ${(account.healthNotes || []).length ? `<ul class="meta-notes">${account.healthNotes.map((n) => `<li>${esc(n)}</li>`).join("")}</ul>` : ""}
      </section>
      <section class="panel">
        <h2>Spend mix <small>this month + 30d</small></h2>
        <div class="meta-spend-rows">
          <div class="list-row"><div><b>WhatsApp · this month</b><span class="sub">${esc(data.spend?.note || "")}</span></div><b>${esc(inr((data.spend?.thisMonth || {}).cost))}</b></div>
          <div class="list-row"><div><b>WhatsApp · 30 days</b><span class="sub">${spend30.volume || 0} billable msgs</span></div><b>${esc(inr(spend30.cost))}</b></div>
          <div class="list-row"><div><b>Email</b><span class="sub">${esc(email.note || "")}</span></div><b>${esc(inr(email.spend30Inr || 0))}</b></div>
          ${Object.entries((data.spend?.thisMonth || spend30).byCategory || {})
            .map(
              ([cat, row]) =>
                `<div class="list-row"><div><b>${esc(cat)}</b><span class="sub">${row.volume} messages · month</span></div><b>${esc(inr(row.cost))}</b></div>`,
            )
            .join("")}
          <div class="list-row"><div><b>Utility list rate</b><span class="sub">India · Meta</span></div><b>${esc(inr(data.spend?.utilityRateInr || 0.115))}/msg</b></div>
        </div>
      </section>
    </div>

    <section class="panel" style="margin-top:16px">
      <h2>Messages · last 30 days <small>${msg30.sent || 0} sent (incl. failed)</small></h2>
      ${
        daily.length
          ? `<div class="meta-bars">${daily
              .map(
                (d) => `<div class="meta-bar" title="${esc(d.day)}: ${d.sent} sent (${d.delivered} delivered · ${d.failed} failed)">
                <i style="height:${Math.max(8, Math.round((d.sent / maxSent) * 100))}%"></i>
                <span>${esc(d.day)}</span>
              </div>`,
              )
              .join("")}</div>
            <div class="meta-msg-stats">
              <span><b>${msg30.sent || 0}</b> sent (delivered + failed)</span>
              <span><b>${msg30.delivered || 0}</b> delivered</span>
              <span><b>${msg30.failed || 0}</b> failed / undelivered</span>
              <span><b>${msg7.sent || 0}</b> sent (7d)</span>
            </div>`
          : `<p class="empty">No message volume in the last 30 days yet.</p>`
      }
    </section>

    <section class="panel" style="margin-top:16px">
      <h2>Templates <small>${(data.templates?.items || []).length} total</small></h2>
      <div class="filters">
        ${[
          ["all", "All"],
          ["approved", `Approved (${counts.approved || 0})`],
          ["pending", `Pending (${counts.pending || 0})`],
          ["rejected", `Rejected (${counts.rejected || 0})`],
          ["failed", `Failed / paused (${counts.failed || 0})`],
        ]
          .map(
            ([id, name]) =>
              `<button type="button" class="pill ${state.metaFilter === id ? "on" : ""}" data-action="meta-filter" data-value="${id}">${esc(name)}</button>`,
          )
          .join("")}
      </div>
      <div class="table-wrap">
        <table>
          <thead><tr><th>Template</th><th>Message</th><th>Category</th><th>Status</th></tr></thead>
          <tbody>
            ${
              items.length
                ? items
                    .map(
                      (t) => `<tr>
                  <td class="first"><b>${esc(t.name)}</b>${t.buttons ? `<span class="sub">${esc(t.buttons)}</span>` : ""}</td>
                  <td class="meta-template-body">${esc(t.preview || t.body || "—").replaceAll("\n", "<br>")}</td>
                  <td>${esc(t.category || "—")}</td>
                  <td><span class="badge meta-${esc(t.bucket)}">${esc(t.status)}</span></td>
                </tr>`,
                    )
                    .join("")
                : `<tr><td colspan="4" class="empty">No templates in this filter.</td></tr>`
            }
          </tbody>
        </table>
      </div>
    </section>`;
}

function header(title, subtitle, tools = "") {
  return `<div class="head"><div><h1>${esc(title)}</h1><p>${esc(subtitle)}</p></div><div class="tools">${tools}</div></div>`;
}

function metric(name, value, caption, accent) {
  return `<article class="metric" style="--accent:${accent}"><span>${esc(name)}</span><strong>${esc(value)}</strong><em>${esc(caption)}</em></article>`;
}

function openTasks() {
  return state.data.tasks.filter((task) => task.status !== "done");
}

function overviewPage() {
  const open = openTasks();
  const overdue = open.filter((task) => timing(task).kind === "overdue");
  const soon = open.filter((task) => timing(task).kind === "soon");
  const all = state.data.tasks;
  const avg = all.length ? Math.round(all.reduce((sum, task) => sum + task.progress, 0) / all.length) : 0;
  const month = monthKey(new Date());
  const monthLabel = new Date().toLocaleString("en-IN", { month: "long" });
  const expensePaise = state.data.expenses
    .filter((e) => e.day.startsWith(month))
    .reduce((sum, e) => sum + e.amountPaise, 0);
  const waInr = whatsappSpendThisMonthInr();
  const waPaise = Math.round(waInr * 100);
  const spentPaise = expensePaise + waPaise;
  const waEstimated = Boolean(state.meta?.spend?.thisMonth?.estimated);
  const spentCaption = state.metaLoading && !state.meta
    ? `${monthLabel} · loading WhatsApp…`
    : waInr > 0
      ? `${rupees(expensePaise)} expenses · ${inr(waInr)} WhatsApp${waEstimated ? " (est.)" : ""}`
      : state.meta?.configured === false
        ? `${monthLabel} · expenses only`
        : monthLabel;
  const upcoming = [...open]
    .sort((a, b) => (etaMs(a.eta) || Infinity) - (etaMs(b.eta) || Infinity))
    .slice(0, 6);
  const recent = [...state.data.expenses].sort((a, b) => b.day.localeCompare(a.day)).slice(0, 6);
  return `
    ${header("Overview", "Where the team stands today.", `<button class="btn soft" data-action="add-expense">${icons.plus}Expense</button><button class="btn primary" data-action="add-task">${icons.plus}New task</button>`)}
    <section class="metrics">
      ${metric("Open tasks", String(open.length), `${all.length - open.length} done`, "var(--court)")}
      ${metric("Due in 24 h", String(soon.length), "Owners get an email", "var(--amber)")}
      ${metric("Overdue", String(overdue.length), "Daily reminder emails", "var(--red)")}
      ${metric("Avg. completion", `${avg}%`, "Across all tasks", "var(--lime)")}
      ${metric("Product in progress", String(state.data.product.filter((p) => p.stage === "doing" || p.stage === "review").length), `${state.data.product.filter((p) => p.stage === "done").length} shipped`, "var(--violet)")}
      ${metric("Spent this month", rupees(spentPaise), spentCaption, "var(--blue)")}
    </section>
    <div class="grid-2">
      <section class="panel">
        <h2>Next up <small>by ETA</small></h2>
        ${upcoming.length ? upcoming.map(taskRow).join("") : `<p class="empty">No open tasks. Add one to get started.</p>`}
      </section>
      <section class="panel">
        <h2>Spend this month <small>${esc(rupees(spentPaise))} total</small></h2>
        <div class="list-row"><div><b>Team expenses</b><span class="sub">${esc(monthLabel)}</span></div><b>${esc(rupees(expensePaise))}</b></div>
        <div class="list-row"><div><b>WhatsApp</b><span class="sub">${
          state.metaLoading && !state.meta
            ? "Loading from Meta…"
            : waEstimated
              ? "Estimated from deliveries"
              : state.meta?.configured === false
                ? "Meta not configured"
                : `${state.meta?.spend?.thisMonth?.volume || 0} billable msgs`
        }</span></div><b>${esc(inr(waInr))}</b></div>
        ${recent.length ? `<h2 style="margin-top:18px">Recent expenses</h2>${recent.map((e) => `<div class="list-row"><div><b>${esc(e.name)}</b><span class="sub">${esc(spenderOf(e.spentBy) || "—")} · ${esc(prettyDay(e.day))}</span></div><b>${esc(rupees(e.amountPaise))}</b></div>`).join("")}` : `<p class="empty">No team expenses recorded yet.</p>`}
      </section>
    </div>
    <section class="panel" style="margin-top:18px">
      <h2>Calls to make <small>${dueCalls().length} due</small></h2>
      ${dueCalls().slice(0, 5).map(callRow).join("") || `<p class="empty">No calls due. Log a client call in Lead Generator Tracker.</p>`}
      <button class="btn soft" data-action="view" data-view="calls" style="margin-top:12px">Open Lead Generator Tracker</button>
    </section>`;
}

function taskRow(task) {
  const t = timing(task);
  return `
    <div class="list-row">
      <div style="min-width:0;flex:1">
        <button class="link" data-action="edit-task" data-id="${esc(task.id)}">${esc(task.name)}</button>
        <span class="sub">${esc(task.owner || "Unassigned")} · ETA ${esc(prettyEta(task.eta))}</span>
        <div class="bar ${task.status === "blocked" ? "blocked" : ""}" style="margin-top:8px"><i style="width:${task.progress}%"></i></div>
      </div>
      <span class="badge ${t.kind}">${esc(t.text)}</span>
    </div>`;
}

function filteredTasks(filter) {
  const q = state.query.trim().toLowerCase();
  return state.data.tasks
    .filter((task) => {
      if (filter === "open" && task.status === "done") return false;
      if (filter === "overdue" && timing(task).kind !== "overdue") return false;
      if (filter === "soon" && timing(task).kind !== "soon") return false;
      if (["todo", "doing", "blocked", "done"].includes(filter) && task.status !== filter) return false;
      if (!q) return true;
      return [task.name, task.owner, task.ownerEmail, task.notes].some((v) => (v || "").toLowerCase().includes(q));
    })
    .sort((a, b) => (etaMs(a.eta) || Infinity) - (etaMs(b.eta) || Infinity));
}

function pills(current, action, list) {
  return list
    .map(([id, name]) => `<button type="button" class="pill ${current === id ? "on" : ""}" data-action="${action}" data-value="${id}">${esc(name)}</button>`)
    .join("");
}

const callStatuses = [
  ["open", "Still talking"],
  ["won", "Won"],
  ["passed", "Passed"],
];

function callTiming(call) {
  if (call.status === "won") return { kind: "done", text: "Won" };
  if (call.status === "passed") return { kind: "done", text: "Passed" };
  if (!call.nextCall) return { kind: "later", text: "Pick a follow-up" };
  const today = dayKey(new Date());
  if (call.nextCall < today) return { kind: "overdue", text: "Overdue" };
  if (call.nextCall === today) return { kind: "soon", text: "Call today" };
  return { kind: "later", text: prettyDay(call.nextCall) };
}

function dueCalls() {
  return (state.data.calls || [])
    .filter((call) => {
      const timing = callTiming(call);
      return timing.text === "Call today" || timing.kind === "overdue";
    })
    .sort((a, b) => (a.nextCall || "").localeCompare(b.nextCall || ""));
}

function filteredCalls() {
  const q = state.query.trim().toLowerCase();
  const today = dayKey(new Date());
  return (state.data.calls || [])
    .filter((call) => {
      const timing = callTiming(call);
      if (state.callFilter === "due" && timing.text !== "Call today" && timing.kind !== "overdue") return false;
      if (state.callFilter === "today" && call.nextCall !== today && call.calledOn !== today) return false;
      if (state.callFilter === "overdue" && timing.kind !== "overdue") return false;
      if (state.callFilter === "upcoming" && !(call.status === "open" && call.nextCall > today)) return false;
      if (state.callFilter === "undated" && (call.nextCall || call.status !== "open")) return false;
      if (state.callFilter === "closed" && call.status === "open") return false;
      if (!q) return true;
      return [call.name, call.phone, call.org, call.talkedBy, call.owner, call.discussed, call.notes].some((v) =>
        (v || "").toLowerCase().includes(q),
      );
    })
    .sort((a, b) => {
      const rank = (call) => {
        const timing = callTiming(call);
        if (timing.kind === "overdue") return 0;
        if (timing.text === "Call today") return 1;
        if (!call.nextCall && call.status === "open") return 2;
        if (call.status === "open") return 3;
        return 4;
      };
      return rank(a) - rank(b) || (a.nextCall || "9999").localeCompare(b.nextCall || "9999");
    });
}

function callRow(call) {
  const timing = callTiming(call);
  return `
    <div class="list-row">
      <div style="min-width:0;flex:1">
        <button class="link" data-action="edit-call" data-id="${esc(call.id)}">${esc(call.name)}</button>
        <span class="sub">${esc(call.org || call.phone || "No organisation")} · ${esc(call.talkedBy || "No one logged")} · next ${esc(call.nextCall ? prettyDay(call.nextCall) : "not set")}</span>
      </div>
      <span class="badge ${timing.kind}">${esc(timing.text)}</span>
    </div>`;
}

function callsPage() {
  const calls = state.data.calls || [];
  const today = dayKey(new Date());
  const due = calls.filter((call) => callTiming(call).text === "Call today").length;
  const overdue = calls.filter((call) => callTiming(call).kind === "overdue").length;
  const logged = calls.filter((call) => call.calledOn === today).length;
  const weekEnd = shiftDay(today, 7);
  const week = calls.filter((call) => call.status === "open" && call.nextCall > today && call.nextCall <= weekEnd).length;
  const rows = filteredCalls();
  return `
    ${header("Lead Generator Tracker", "Who you spoke to, what was said, and when to call again.", `<button class="btn primary" data-action="add-call">${icons.plus}Log a call</button>`)}
    <section class="metrics">
      ${metric("Call today", String(due), prettyDay(today), "var(--amber)")}
      ${metric("Overdue", String(overdue), "Email goes out each morning", "var(--red)")}
      ${metric("Logged today", String(logged), "Calls recorded with today's date", "var(--court)")}
      ${metric("Next 7 days", String(week), "Already scheduled", "var(--lime)")}
    </section>
    <section class="panel">
      <div class="filters">
        ${pills(state.callFilter, "call-filter", [["due", "Due"], ["today", "Today"], ["overdue", "Overdue"], ["upcoming", "Upcoming"], ["undated", "Needs a date"], ["closed", "Closed"], ["all", "All"]])}
        <input class="search" type="search" placeholder="Search clients, phones, notes…" value="${esc(state.query)}" data-action="search">
      </div>
      <div class="table-wrap">
        <table class="cards">
          <thead><tr><th>Client</th><th>Talked with</th><th>Called on</th><th>Next call</th><th>Discussed</th><th></th></tr></thead>
          <tbody>
            ${rows.map((call) => {
              const timing = callTiming(call);
              const mail = state.data.meta?.lastMail?.[call.id];
              const phone = call.phone ? `<a href="tel:${esc(call.phone.replace(/[^\d+]/g, ""))}">${esc(call.phone)}</a>` : "";
              return `<tr>
                <td class="first" data-label="Client"><button class="link" data-action="edit-call" data-id="${esc(call.id)}">${esc(call.name)}</button><span class="sub">${esc(call.org || "No organisation")}${phone ? ` · ${phone}` : ""} · next ${esc(call.owner || "Unassigned")}</span></td>
                <td data-label="Talked with">${esc(call.talkedBy || "—")}</td>
                <td data-label="Called on">${esc(prettyDay(call.calledOn))}</td>
                <td data-label="Next call"><span class="badge ${timing.kind}">${esc(timing.text)}</span>${call.nextTime ? `<span class="sub">${esc(call.nextTime)} IST</span>` : ""}</td>
                <td data-label="Discussed">${esc(call.discussed || "—")}${call.notes ? `<span class="sub">${esc(call.notes)}</span>` : ""}${mail ? `<span class="sub">Emailed ${esc(ago(mail.at))}</span>` : ""}</td>
                <td class="actions" data-label="">
                  <button class="btn soft small" data-action="call-follow" data-id="${esc(call.id)}" data-days="1" ${call.status === "open" ? "" : "disabled"}>Tomorrow</button>
                  <button class="btn soft small" data-action="call-follow" data-id="${esc(call.id)}" data-days="3" ${call.status === "open" ? "" : "disabled"}>+3 days</button>
                  <button class="btn soft small" data-action="call-follow" data-id="${esc(call.id)}" data-days="7" ${call.status === "open" ? "" : "disabled"}>Next week</button>
                  <button class="btn soft small" data-action="call-remind" data-id="${esc(call.id)}" ${call.ownerEmail && call.status === "open" ? "" : "disabled"} title="Email this follow-up now">${icons.mail}Remind</button>
                  <button class="btn soft small" data-action="edit-call" data-id="${esc(call.id)}">Edit</button>
                </td>
              </tr>`;
            }).join("") || `<tr><td colspan="6"><p class="empty">No calls in this view. Log one after you hang up.</p></td></tr>`}
          </tbody>
        </table>
      </div>
    </section>`;
}

function tasksPage() {
  const rows = filteredTasks(state.taskFilter);
  const lastMail = state.data.meta?.lastMail || {};
  return `
    ${header("Task Manager", "Who owns what, and when it is due.", `<button class="btn primary" data-action="add-task">${icons.plus}New task</button>`)}
    <div class="filters">
      ${pills(state.taskFilter, "task-filter", [["open", "Open"], ["soon", "Due in 24 h"], ["overdue", "Overdue"], ["done", "Done"], ["all", "All"]])}
      <input class="search" type="search" placeholder="Search tasks, owners, emails…" value="${esc(state.query)}" data-action="search">
    </div>
    <section class="panel">
      ${rows.length ? `
      <div class="table-wrap"><table class="cards">
        <thead><tr><th>Day</th><th>Task name</th><th>Task owner</th><th>ETA</th><th>Status</th><th></th></tr></thead>
        <tbody>
          ${rows
            .map((task) => {
              const t = timing(task);
              const mail = lastMail[task.id];
              return `<tr>
                <td data-label="Day">${esc(prettyDay(task.day))}</td>
                <td class="first"><button class="link" data-action="edit-task" data-id="${esc(task.id)}">${esc(task.name)}</button>${mail ? `<span class="sub">Emailed ${esc(ago(mail.at))}</span>` : ""}</td>
                <td data-label="Owner">${esc(task.owner || "—")}<span class="sub">${esc(task.ownerEmail || "No email")}</span></td>
                <td data-label="ETA">${esc(prettyEta(task.eta))}<span class="sub"><span class="badge ${t.kind}">${esc(t.text)}</span></span></td>
                <td data-label="Status"><span class="badge ${task.status}">${esc(label(statuses, task.status))}</span></td>
                <td class="actions">
                  <button class="btn soft small" data-action="remind" data-id="${esc(task.id)}" ${task.ownerEmail && task.status !== "done" ? "" : "disabled"} title="Email the owner now">${icons.mail}Remind</button>
                  <button class="btn soft small" data-action="edit-task" data-id="${esc(task.id)}">Edit</button>
                </td>
              </tr>`;
            })
            .join("")}
        </tbody>
      </table></div>` : `<p class="empty">No tasks here.</p>`}
    </section>`;
}

function progressPage() {
  const rows = filteredTasks(state.trackFilter);
  const all = state.data.tasks;
  const avg = all.length ? Math.round(all.reduce((s, t) => s + t.progress, 0) / all.length) : 0;
  const count = (s) => all.filter((t) => t.status === s).length;
  return `
    ${header("Progress Tracker", "Drag a bar to update completion. 100% marks the task done.", `<button class="btn primary" data-action="add-task">${icons.plus}New task</button>`)}
    <section class="metrics">
      ${metric("Overall", `${avg}%`, `${all.length} tasks`, "var(--lime)")}
      ${metric("In progress", String(count("doing")), "Being worked on", "var(--blue)")}
      ${metric("Blocked", String(count("blocked")), "Needs a hand", "var(--red)")}
      ${metric("Done", String(count("done")), "Completed", "var(--court)")}
    </section>
    <div class="filters">${pills(state.trackFilter, "track-filter", [["all", "All"], ...statuses])}</div>
    <div class="track-list">
      ${rows.length ? rows
        .map(
          (task) => `
        <article class="track">
          <div>
            <button class="link" data-action="edit-task" data-id="${esc(task.id)}"><b>${esc(task.name)}</b></button>
            <div class="sub">${esc(task.owner || "Unassigned")} · ETA ${esc(prettyEta(task.eta))}</div>
          </div>
          <div>
            <div class="pct"><div class="bar ${task.status === "blocked" ? "blocked" : ""}"><i style="width:${task.progress}%"></i></div><strong data-pct="${esc(task.id)}">${task.progress}%</strong></div>
            <input type="range" min="0" max="100" step="5" value="${task.progress}" data-action="progress" data-id="${esc(task.id)}" aria-label="Completion for ${esc(task.name)}">
          </div>
          <div class="right">
            <select data-action="status" data-id="${esc(task.id)}" aria-label="Status">${statuses.map(([v, n]) => `<option value="${v}" ${task.status === v ? "selected" : ""}>${n}</option>`).join("")}</select>
            <span class="badge ${timing(task).kind}">${esc(timing(task).text)}</span>
          </div>
        </article>`,
        )
        .join("") : `<section class="panel"><p class="empty">No tasks here.</p></section>`}
    </div>`;
}

function filteredProduct() {
  const q = state.query.trim().toLowerCase();
  return state.data.product.filter((item) => {
    if (state.productType !== "all" && item.type !== state.productType) return false;
    if (state.productSprint !== "all" && (item.sprint || "") !== state.productSprint) return false;
    if (state.productOwner !== "all" && (item.assignee || "") !== state.productOwner) return false;
    if (!q) return true;
    return [item.name, item.assignee, item.sprint, item.notes].some((v) => (v || "").toLowerCase().includes(q));
  });
}

const priorityRank = { p0: 0, p1: 1, p2: 2, p3: 3 };

function productPage() {
  const all = state.data.product;
  const rows = filteredProduct();
  const open = all.filter((p) => p.stage !== "done");
  const bugs = open.filter((p) => p.type === "bug").length;
  const urgent = open.filter((p) => p.priority === "p0").length;
  const pointsAll = rows.reduce((s, p) => s + p.points, 0);
  const pointsDone = rows.filter((p) => p.stage === "done").reduce((s, p) => s + p.points, 0);
  const today = dayKey(new Date());
  const late = open.filter((p) => p.due && p.due < today).length;
  const sprints = [...new Set(all.map((p) => p.sprint).filter(Boolean))].sort();
  const owners = [...new Set(all.map((p) => p.assignee).filter(Boolean))].sort();
  const option = (value, name, current) => `<option value="${esc(value)}" ${current === value ? "selected" : ""}>${esc(name)}</option>`;
  return `
    ${header("Product Tracker", "Plan, prioritise, and ship. To-do items are checked at 7:00 AM and 5:00 PM. Tap Yes on a card before anything is treated as approved to build.", `<button class="btn primary" data-action="add-product">${icons.plus}New item</button>`)}
    ${buildAskBanner(all)}
    <section class="metrics">
      ${metric("Open items", String(open.length), `${all.length - open.length} shipped`, "var(--court)")}
      ${metric("Urgent (P0)", String(urgent), "Needs attention now", "var(--red)")}
      ${metric("Open bugs", String(bugs), "Across all stages", "var(--amber)")}
      ${metric("Past due date", String(late), "Open items", "var(--violet)")}
      ${metric("Story points", `${pointsDone} / ${pointsAll}`, pointsAll ? `${Math.round((pointsDone / pointsAll) * 100)}% shipped` : "Add points to items", "var(--lime)")}
    </section>
    <div class="filters">
      ${pills(state.productType, "product-type", [["all", "All"], ...types])}
      <select data-action="product-sprint" class="filter-select" aria-label="Sprint">${option("all", "All sprints", state.productSprint)}${sprints.map((s) => option(s, s, state.productSprint)).join("")}</select>
      <select data-action="product-owner" class="filter-select" aria-label="Assignee">${option("all", "Everyone", state.productOwner)}${owners.map((s) => option(s, s, state.productOwner)).join("")}</select>
      <input class="search" type="search" placeholder="Search items, people, sprints…" value="${esc(state.query)}" data-action="search">
    </div>
    <div class="board">
      ${stages
        .map(([stage, name]) => {
          const cards = rows
            .filter((p) => p.stage === stage)
            .sort((a, b) => priorityRank[a.priority] - priorityRank[b.priority] || (a.due || "9999").localeCompare(b.due || "9999"));
          const pts = cards.reduce((s, p) => s + p.points, 0);
          return `
          <section class="column" data-stage="${stage}">
            <header><b>${esc(name)}</b><span>${cards.length}${pts ? ` · ${pts} pts` : ""}</span></header>
            <div class="column-body">
              ${cards.map(productCard).join("") || `<p class="column-empty">Drop items here</p>`}
            </div>
            ${stage === "backlog" ? `<button class="btn soft small add-in" data-action="add-product">${icons.plus}Add</button>` : ""}
          </section>`;
        })
        .join("")}
    </div>`;
}

function productCard(item) {
  const index = stages.findIndex(([s]) => s === item.stage);
  const today = dayKey(new Date());
  const late = item.stage !== "done" && item.due && item.due < today;
  return `
    <article class="card-item prio-${item.priority}" draggable="true" data-drag="${esc(item.id)}">
      <div class="card-top">
        <span class="tag ${item.type}">${esc(label(types, item.type))}</span>
        <span class="prio">${esc(item.priority.toUpperCase())}</span>
      </div>
      <button class="link card-title" data-action="edit-product" data-id="${esc(item.id)}">${esc(item.name)}</button>
      <div class="card-meta">
        <span>${esc(item.assignee || "Unassigned")}</span>
        ${item.due ? `<span class="${late ? "late" : ""}">${late ? "Late · " : ""}${esc(prettyDay(item.due))}</span>` : ""}
      </div>
      ${item.stage === "todo" && item.buildAsk === "waiting" ? `<div class="build-ask"><span>Build this?</span><button type="button" class="btn primary small" data-action="product-yes" data-id="${esc(item.id)}">Yes</button><button type="button" class="btn soft small" data-action="product-later" data-id="${esc(item.id)}">Not now</button></div>` : ""}
      ${item.buildAsk === "yes" ? `<div class="build-ask"><span>Yes — approved to build</span></div>` : ""}
      <div class="card-foot">
        <span class="chips">${item.sprint ? `<i>${esc(item.sprint)}</i>` : ""}${item.points ? `<i>${item.points} pts</i>` : ""}</span>
        <span class="moves">
          <button type="button" class="move" data-action="product-move" data-id="${esc(item.id)}" data-dir="-1" ${index <= 0 ? "disabled" : ""} aria-label="Move back">${icons.left}</button>
          <button type="button" class="move" data-action="product-move" data-id="${esc(item.id)}" data-dir="1" ${index >= stages.length - 1 ? "disabled" : ""} aria-label="Move forward">${icons.right}</button>
        </span>
      </div>
    </article>`;
}

function buildAskBanner(all) {
  const waiting = all.filter((item) => item.stage === "todo" && item.buildAsk === "waiting");
  const check = state.data.meta?.productCheck;
  if (!waiting.length && !check?.at) return "";
  const when = check?.at ? `${check.slot === "evening" ? "5:00 PM" : "7:00 AM"} check · ${esc(ago(check.at))}` : "Waiting for the next 7:00 AM or 5:00 PM check";
  const line = waiting.length
    ? `${waiting.length} to-do item${waiting.length === 1 ? "" : "s"} waiting for Yes. Nothing is built until you tap Yes.`
    : "No to-do item is waiting for Yes.";
  return `<p class="hint build-banner">${esc(line)} <span>${when}</span></p>`;
}

function answerBuild(id, yes) {
  return change((desk) => {
    const item = (desk.product || []).find((row) => row.id === id);
    if (!item || item.stage !== "todo") return;
    if (yes) {
      item.buildAsk = "yes";
      item.buildYesAt = Date.now();
      item.stage = "doing";
      item.doneAt = 0;
    } else {
      item.buildAsk = "later";
    }
  }, yes ? "Yes saved. It is in progress and approved to build. The website is not changed from here." : "Left in To do. It will be asked again at the next check.");
}

function moveProduct(id, stage) {
  return change((desk) => {
    const item = desk.product.find((p) => p.id === id);
    if (!item || item.stage === stage) return;
    item.stage = stage;
    item.doneAt = stage === "done" ? Date.now() : 0;
  }, `Moved to ${label(stages, stage)}`);
}

function editProduct(existing) {
  const p = existing || {};
  state.error = "";
  const select = (name, text, list, value) =>
    `<div><label for="f-${name}">${esc(text)}</label><select id="f-${name}" name="${name}">${list.map(([v, n]) => `<option value="${v}" ${value === v ? "selected" : ""}>${esc(n)}</option>`).join("")}</select></div>`;
  state.modal = {
    title: existing ? "Edit product item" : "New product item",
    id: existing?.id,
    body: `
      ${input("name", "Title", p.name, "required maxlength=200 placeholder=\"e.g. Player stats profile page\"")}
      <div class="row-2">
        ${select("type", "Type", types, p.type || "feature")}
        ${select("priority", "Priority", priorities, p.priority || "p2")}
      </div>
      <div class="row-2">
        ${select("stage", "Stage", stages, p.stage || "backlog")}
        ${input("assignee", "Assignee", p.assignee, "maxlength=120")}
      </div>
      <div class="row-2">
        ${input("sprint", "Sprint / release", p.sprint, 'maxlength=60 placeholder="e.g. Sprint 12"')}
        ${input("due", "Due date", p.due, 'type="date"')}
      </div>
      ${input("points", "Story points", p.points ?? "", 'type="number" min="0" max="100" step="1" inputmode="numeric"')}
      <label for="f-notes">Details / acceptance criteria</label><textarea id="f-notes" name="notes" maxlength="4000">${esc(p.notes || "")}</textarea>`,
    save: (data) =>
      change((desk) => {
        const item = {
          id: existing?.id || uid(),
          name: data.name.trim(),
          type: data.type,
          priority: data.priority,
          stage: data.stage,
          assignee: data.assignee.trim(),
          sprint: data.sprint.trim(),
          due: data.due,
          points: Math.max(0, Math.round(Number(data.points) || 0)),
          notes: data.notes.trim(),
          createdAt: existing?.createdAt || Date.now(),
          doneAt: data.stage === "done" ? existing?.doneAt || Date.now() : 0,
          buildAsk: existing?.buildAsk || "",
          buildAskedAt: existing?.buildAskedAt || 0,
          buildYesAt: existing?.buildYesAt || 0,
        };
        const index = desk.product.findIndex((x) => x.id === item.id);
        if (index >= 0) desk.product[index] = item;
        else desk.product.push(item);
      }, existing ? "Item updated" : "Item added"),
    remove: () => change((desk) => {
      desk.product = desk.product.filter((x) => x.id !== existing.id);
    }, "Item deleted"),
  };
  render();
}

function financePage() {
  const month = state.financeMonth;
  const rows = state.data.expenses
    .filter((e) => month === "all" || e.day.startsWith(month))
    .sort((a, b) => b.day.localeCompare(a.day));
  const total = rows.reduce((s, e) => s + e.amountPaise, 0);
  const allTotal = state.data.expenses.reduce((s, e) => s + e.amountPaise, 0);
  const byPerson = new Map(spenders.map((name) => [name, 0]));
  for (const e of rows) {
    const name = spenderOf(e.spentBy);
    const key = spenders.includes(name) ? name : "Other";
    byPerson.set(key, (byPerson.get(key) || 0) + e.amountPaise);
  }
  const people = [...byPerson.entries()].filter(([name, amount]) => name !== "Other" || amount > 0);
  const ranked = [...people].sort((a, b) => b[1] - a[1]).filter(([, amount]) => amount > 0);
  const top = ranked[0]?.[1] || 1;
  const monthsSeen = [...new Set(state.data.expenses.map((e) => e.day.slice(0, 7)).concat(monthKey(new Date())))].sort().reverse();
  const monthName = (key) => {
    const [y, m] = key.split("-").map(Number);
    return `${months[m - 1]} ${y}`;
  };
  return `
    ${header("Finance Manager", "Every expense, who paid, and when.", `
      <select data-action="finance-month" style="width:auto">${[["all", "All time"], ...monthsSeen.map((k) => [k, monthName(k)])].map(([v, n]) => `<option value="${v}" ${month === v ? "selected" : ""}>${n}</option>`).join("")}</select>
      <button class="btn soft" data-action="export">Export CSV</button>
      <button class="btn primary" data-action="add-expense">${icons.plus}Add expense</button>`)}
    <section class="metrics">
      ${metric(month === "all" ? "Total spent" : `Spent in ${monthName(month)}`, rupees(total), `${rows.length} expenses`, "var(--blue)")}
      ${metric("All time", rupees(allTotal), `${state.data.expenses.length} expenses`, "var(--court)")}
      ${metric("Top spender", ranked[0]?.[0] || "—", ranked[0] ? rupees(ranked[0][1]) : "No expenses yet", "var(--amber)")}
    </section>
    <div class="grid-2">
      <section class="panel">
        <h2>Expenses</h2>
        ${rows.length ? `
        <div class="table-wrap"><table class="cards">
          <thead><tr><th>Expense name</th><th>Who did expense</th><th>Date</th><th style="text-align:right">Amount</th><th></th></tr></thead>
          <tbody>${rows
            .map(
              (e) => `<tr>
              <td class="first"><button class="link" data-action="edit-expense" data-id="${esc(e.id)}">${esc(e.name)}</button>${e.note ? `<span class="sub">${esc(e.note)}</span>` : ""}</td>
              <td data-label="Paid by">${esc(spenderOf(e.spentBy) || "—")}</td>
              <td data-label="Date">${esc(prettyDay(e.day))}</td>
              <td data-label="Amount" class="num">${esc(rupees(e.amountPaise))}</td>
              <td class="actions"><button class="btn soft small" data-action="edit-expense" data-id="${esc(e.id)}">Edit</button></td>
            </tr>`,
            )
            .join("")}</tbody>
        </table></div>` : `<p class="empty">No expenses for this period.</p>`}
      </section>
      <section class="panel">
        <h2>By person</h2>
        <div class="people">${people.map(([name, amount]) => `<div class="person"><b>${esc(name)}</b><b>${esc(rupees(amount))}</b><div class="bar"><i style="width:${Math.round((amount / top) * 100)}%"></i></div></div>`).join("")}</div>
      </section>
    </div>`;
}

function modal() {
  const spec = state.modal;
  return `
    <div class="modal" data-action="backdrop">
      <form data-action="save-modal">
        <h2>${esc(spec.title)}</h2>
        ${spec.body}
        ${state.error ? `<p class="error">${esc(state.error)}</p>` : ""}
        <div class="actions">
          ${spec.id ? `<button class="btn danger" type="button" data-action="delete-modal">Delete</button>` : ""}
          <span class="grow"></span>
          <button class="btn soft" type="button" data-action="close-modal">Cancel</button>
          <button class="btn primary" type="submit">Save</button>
        </div>
      </form>
    </div>`;
}

function input(name, text, value, attrs = "") {
  return `<label for="f-${name}">${esc(text)}</label><input id="f-${name}" name="${name}" value="${esc(value ?? "")}" ${attrs}>`;
}

function editCall(existing) {
  const c = existing || {};
  const today = dayKey(new Date());
  state.error = "";
  state.modal = {
    title: existing ? "Edit follow-up" : "Log a call",
    id: existing?.id,
    body: `
      ${input("name", "Client name", c.name, "required maxlength=200")}
      <div class="row-2">
        ${input("phone", "Phone", c.phone, 'type="tel" maxlength=24 placeholder="98765 43210"')}
        ${input("org", "Organisation or event", c.org, "maxlength=160 placeholder=\"Club, school, or tournament\"")}
      </div>
      <div class="row-2">
        ${input("calledOn", "Called on", c.calledOn || today, 'type="date" required')}
        <div><label for="f-talkedBy">Who was talking with the client</label><select id="f-talkedBy" name="talkedBy" required><option value="" disabled ${spenders.includes(spenderOf(c.talkedBy)) ? "" : "selected"}>Choose a name</option>${spenders.map((name) => `<option value="${esc(name)}" ${spenderOf(c.talkedBy) === name ? "selected" : ""}>${esc(name)}</option>`).join("")}</select></div>
      </div>
      <div><label for="f-status">Outcome</label><select id="f-status" name="status">${callStatuses.map(([v, n]) => `<option value="${v}" ${(c.status || "open") === v ? "selected" : ""}>${n}</option>`).join("")}</select></div>
      <label for="f-discussed">What was discussed</label><textarea id="f-discussed" name="discussed" maxlength="4000" placeholder="What they want, objections, and what you promised.">${esc(c.discussed || "")}</textarea>
      <div class="row-2">
        ${input("nextCall", "Next call date", c.nextCall, 'type="date"')}
        ${input("nextTime", "Time (IST)", c.nextTime, 'type="time"')}
      </div>
      <div class="filters" style="margin:0 0 12px">
        <button class="btn soft small" type="button" data-action="call-preset" data-days="1">Tomorrow</button>
        <button class="btn soft small" type="button" data-action="call-preset" data-days="3">In 3 days</button>
        <button class="btn soft small" type="button" data-action="call-preset" data-days="7">Next week</button>
      </div>
      <div class="row-2">
        ${input("owner", "Who will call", c.owner, "maxlength=120 placeholder=\"Yash Dubal\"")}
        ${input("ownerEmail", "Reminder email", c.ownerEmail, 'type="email" placeholder="name@example.com"')}
      </div>
      <p class="hint">The reminder email goes out on the morning of the next call, then once a day while it is overdue. Won and Passed stop the emails.</p>
      <label for="f-notes">Notes</label><textarea id="f-notes" name="notes" maxlength="4000" placeholder="Court options, budget, who else to loop in.">${esc(c.notes || "")}</textarea>`,
    save: (data) =>
      change((desk) => {
        desk.calls ||= [];
        const item = {
          id: existing?.id || uid(),
          name: data.name.trim(),
          phone: data.phone.trim(),
          org: data.org.trim(),
          talkedBy: spenders.includes(data.talkedBy) ? data.talkedBy : "",
          owner: data.owner.trim(),
          ownerEmail: data.ownerEmail.trim(),
          calledOn: data.calledOn,
          nextCall: data.nextCall,
          nextTime: data.nextTime,
          discussed: data.discussed.trim(),
          notes: data.notes.trim(),
          status: data.status,
          createdAt: existing?.createdAt || Date.now(),
          updatedAt: Date.now(),
        };
        const index = desk.calls.findIndex((row) => row.id === item.id);
        if (index >= 0) desk.calls[index] = item;
        else desk.calls.push(item);
      }, existing ? "Follow-up updated" : "Call logged"),
    remove: () => change((desk) => {
      desk.calls = (desk.calls || []).filter((item) => item.id !== existing.id);
    }, "Follow-up deleted"),
  };
  render();
}

function editTask(existing) {
  const t = existing || {};
  state.error = "";
  state.modal = {
    title: existing ? "Edit task" : "New task",
    id: existing?.id,
    body: `
      ${input("name", "Task name", t.name, "required maxlength=200")}
      <div class="row-2">
        ${input("day", "Day", t.day || dayKey(new Date()), 'type="date" required')}
        ${input("eta", "ETA (IST)", t.eta, 'type="datetime-local" required')}
      </div>
      <div class="row-2">
        ${input("owner", "Task owner", t.owner, "required maxlength=120")}
        ${input("ownerEmail", "Owner email", t.ownerEmail, 'type="email" required placeholder="name@example.com"')}
      </div>
      <p class="hint">The owner gets an email when the task is assigned, 24 hours before the ETA, at the ETA, and once a day while it is overdue.</p>
      <div class="row-2">
        <div><label for="f-status">Status</label><select id="f-status" name="status">${statuses.map(([v, n]) => `<option value="${v}" ${(t.status || "todo") === v ? "selected" : ""}>${n}</option>`).join("")}</select></div>
        ${input("progress", "Completion %", t.progress ?? 0, 'type="number" min="0" max="100" step="5"')}
      </div>
      <label for="f-notes">Notes</label><textarea id="f-notes" name="notes" maxlength="2000">${esc(t.notes || "")}</textarea>`,
    save: (data) =>
      change((desk) => {
        let progress = Math.max(0, Math.min(100, Number(data.progress) || 0));
        let status = data.status;
        if (status === "done") progress = 100;
        else if (progress >= 100) status = "done";
        const task = {
          id: existing?.id || uid(),
          name: data.name.trim(),
          day: data.day,
          eta: data.eta,
          owner: data.owner.trim(),
          ownerEmail: data.ownerEmail.trim(),
          status,
          progress,
          notes: data.notes.trim(),
          createdAt: existing?.createdAt || Date.now(),
        };
        const index = desk.tasks.findIndex((item) => item.id === task.id);
        if (index >= 0) desk.tasks[index] = task;
        else desk.tasks.push(task);
      }, existing ? "Task updated" : "Task added. The owner will get an email."),
    remove: () => change((desk) => {
      desk.tasks = desk.tasks.filter((item) => item.id !== existing.id);
    }, "Task deleted"),
  };
  render();
}

function editExpense(existing) {
  const e = existing || {};
  state.error = "";
  state.modal = {
    title: existing ? "Edit expense" : "Add expense",
    id: existing?.id,
    body: `
      ${input("name", "Expense name", e.name, "required maxlength=200")}
      <div class="row-2">
        <div><label for="f-spentBy">Who did expense</label><select id="f-spentBy" name="spentBy" required><option value="" disabled ${spenders.includes(spenderOf(e.spentBy)) ? "" : "selected"}>Choose a name</option>${spenders.map((name) => `<option value="${esc(name)}" ${spenderOf(e.spentBy) === name ? "selected" : ""}>${esc(name)}</option>`).join("")}</select></div>
        ${input("amount", "Amount (₹)", existing ? e.amountPaise / 100 : "", 'type="number" min="0" step="0.01" inputmode="decimal" required')}
      </div>
      ${input("day", "Date", e.day || dayKey(new Date()), 'type="date" required')}
      <label for="f-note">Note</label><textarea id="f-note" name="note" maxlength="1000">${esc(e.note || "")}</textarea>`,
    save: (data) =>
      change((desk) => {
        const expense = {
          id: existing?.id || uid(),
          name: data.name.trim(),
          spentBy: spenders.includes(data.spentBy) ? data.spentBy : spenders[0],
          amountPaise: Math.round(Number(data.amount) * 100),
          day: data.day,
          note: data.note.trim(),
        };
        const index = desk.expenses.findIndex((item) => item.id === expense.id);
        if (index >= 0) desk.expenses[index] = expense;
        else desk.expenses.push(expense);
      }, existing ? "Expense updated" : "Expense added"),
    remove: () => change((desk) => {
      desk.expenses = desk.expenses.filter((item) => item.id !== existing.id);
    }, "Expense deleted"),
  };
  render();
}

function exportCsv() {
  const month = state.financeMonth;
  const rows = state.data.expenses.filter((e) => month === "all" || e.day.startsWith(month)).sort((a, b) => a.day.localeCompare(b.day));
  const cell = (v) => `"${String(v ?? "").replaceAll('"', '""')}"`;
  const csv = [["Date", "Expense name", "Who did expense", "Amount (INR)", "Note"], ...rows.map((e) => [e.day, e.name, spenderOf(e.spentBy), (e.amountPaise / 100).toFixed(2), e.note])]
    .map((r) => r.map(cell).join(","))
    .join("\n");
  const link = document.createElement("a");
  link.href = URL.createObjectURL(new Blob([csv], { type: "text/csv" }));
  link.download = `sports1-expenses-${month}.csv`;
  link.click();
  URL.revokeObjectURL(link.href);
}

app.addEventListener("submit", async (event) => {
  const form = event.target;
  event.preventDefault();
  if (form.dataset.action === "unlock") {
    state.password = new FormData(form).get("password").toString();
    state.error = "";
    try {
      await load();
      localStorage.setItem(KEY, state.password);
    } catch (error) {
      if (error.message !== "auth") {
        state.error = error.message;
        state.password = "";
      }
    }
    render();
    return;
  }
  if (form.dataset.action === "save-modal" && state.modal) {
    const data = Object.fromEntries(new FormData(form).entries());
    const spec = state.modal;
    state.modal = null;
    render();
    await spec.save(data);
  }
});

app.addEventListener("click", async (event) => {
  const node = event.target.closest("[data-action]");
  if (!node) return;
  const action = node.dataset.action;
  const find = (list) => (state.data[list] || []).find((item) => item.id === node.dataset.id);
  if (action === "backdrop" && event.target === node) {
    state.modal = null;
    render();
  } else if (action === "view") {
    state.view = node.dataset.view;
    state.query = "";
    window.scrollTo(0, 0);
    if (state.view !== "analytics") stopRealtimePolling(state);
    render();
    if (
      (state.view === "meta" || state.view === "overview") &&
      !state.meta &&
      !state.metaLoading
    ) {
      loadMeta(false, { quiet: state.view === "overview" });
    }
    if (state.view === "analytics") {
      if (state.analyticsTab === "realtime") {
        if (!state.analyticsRealtime) loadAnalytics(state, api, { mode: "realtime" });
        startRealtimePolling(state, api);
      } else if (!state.analytics) {
        loadAnalytics(state, api, { mode: "overview" });
      }
    }
    if (state.view === "uptime" && !state.uptime && !state.uptimeLoading) {
      loadUptime(state);
    }
    if (state.view === "tracker" && !state.tracker) loadTracker(state, api);
    if (state.view === "fixthis") loadFixthis(state, api);
  } else if (action === "fixthis-toggle") {
    saveFixthis(state, api, { enabled: !state.fixthis?.enabled }, state.fixthis?.enabled ? "Fix this watch stopped" : "Fix this watch on");
  } else if (action === "fixthis-interval") {
    saveFixthis(state, api, { intervalMinutes: Number(node.dataset.minutes) }, "Interval saved");
  } else if (action === "fixthis-now") {
    saveFixthis(state, api, { runNow: true }, "Mailbox checked");
  } else if (action === "fixthis-done") {
    const checked = Boolean(node.checked);
    saveFixthis(
      state,
      api,
      { cateredId: node.dataset.id, catered: checked },
      checked ? "Marked done. The next check will skip it." : "Marked open",
    );
  } else if (action === "tracker-refresh") {
    loadTracker(state, api, { force: true });
  } else if (action === "tracker-export") {
    exportTrackerCsv(state);
  } else if (action === "tracker-filter") {
    state.trackerFilter = node.dataset.value;
    render();
  } else if (action === "uptime-refresh") {
    loadUptime(state, { force: true });
  } else if (action === "uptime-filter") {
    const next = node.dataset.filter || "all";
    state.uptimeFilter = state.uptimeFilter === next && next !== "all" ? "all" : next;
    render();
    document.getElementById("up-monitors")?.scrollIntoView({ behavior: "smooth", block: "nearest" });
  } else if (action === "meta-refresh") {
    loadMeta(true);
  } else if (action === "meta-filter") {
    state.metaFilter = node.dataset.value;
    render();
  } else if (action === "ga-tab") {
    state.analyticsTab = node.dataset.tab;
    render();
    if (state.analyticsTab === "realtime") {
      loadAnalytics(state, api, { mode: "realtime" });
      startRealtimePolling(state, api);
    } else {
      stopRealtimePolling(state);
      if (!state.analytics) loadAnalytics(state, api, { mode: "overview" });
    }
  } else if (action === "ga-refresh") {
    loadAnalytics(state, api, { force: true });
  } else if (action === "ga-apply-custom") {
    if (!state.analyticsCustomStart || !state.analyticsCustomEnd) {
      toast("Pick a start and end date.");
      return;
    }
    loadAnalytics(state, api, { force: true, mode: "overview" });
  } else if (action === "sign-out") {
    stopRealtimePolling(state);
    state.password = "";
    localStorage.removeItem(KEY);
    state.data = empty();
    state.meta = null;
    state.analytics = null;
    state.analyticsRealtime = null;
    state.uptime = null;
    state.tracker = null;
    render();
  } else if (action === "call-filter") {
    state.callFilter = node.dataset.value;
    render();
  } else if (action === "add-call") editCall(null);
  else if (action === "edit-call") editCall(find("calls"));
  else if (action === "call-preset") {
    const field = app.querySelector("#f-nextCall");
    if (field) field.value = shiftDay(dayKey(new Date()), Number(node.dataset.days) || 1);
  } else if (action === "call-follow") {
    const days = Number(node.dataset.days) || 1;
    const id = node.dataset.id;
    change((desk) => {
      const call = (desk.calls || []).find((item) => item.id === id);
      if (!call || call.status !== "open") return;
      call.nextCall = shiftDay(dayKey(new Date()), days);
      call.updatedAt = Date.now();
    }, days === 1 ? "Follow-up set for tomorrow" : `Follow-up set for ${prettyDay(shiftDay(dayKey(new Date()), days))}`);
  } else if (action === "call-remind") {
    const call = find("calls");
    if (!call) return;
    node.disabled = true;
    try {
      const result = await api("POST", "/api/remind", { callId: call.id });
      toast(`Reminder sent to ${result.to}`);
      await load();
      render();
    } catch (error) {
      node.disabled = false;
      if (error.message !== "auth") toast(error.message);
    }
  } else if (action === "add-task") editTask(null);
  else if (action === "add-expense") editExpense(null);
  else if (action === "edit-task") editTask(find("tasks"));
  else if (action === "edit-expense") editExpense(find("expenses"));
  else if (action === "add-product") editProduct(null);
  else if (action === "edit-product") editProduct(find("product"));
  else if (action === "product-yes") answerBuild(node.dataset.id, true);
  else if (action === "product-later") answerBuild(node.dataset.id, false);
  else if (action === "product-move") {
    const item = find("product");
    if (!item) return;
    const index = stages.findIndex(([s]) => s === item.stage) + Number(node.dataset.dir);
    if (index >= 0 && index < stages.length) moveProduct(item.id, stages[index][0]);
  } else if (action === "product-type") {
    state.productType = node.dataset.value;
    render();
  }
  else if (action === "close-modal") {
    state.modal = null;
    render();
  } else if (action === "delete-modal" && state.modal) {
    const spec = state.modal;
    if (!confirm("Delete this for everyone?")) return;
    state.modal = null;
    render();
    await spec.remove();
  } else if (action === "task-filter") {
    state.taskFilter = node.dataset.value;
    render();
  } else if (action === "track-filter") {
    state.trackFilter = node.dataset.value;
    render();
  } else if (action === "export") exportCsv();
  else if (action === "remind") {
    const task = find("tasks");
    if (!task) return;
    node.disabled = true;
    try {
      const result = await api("POST", "/api/remind", { taskId: task.id });
      toast(`Reminder sent to ${result.to}`);
      await load();
      render();
    } catch (error) {
      node.disabled = false;
      if (error.message !== "auth") toast(error.message);
    }
  }
});

app.addEventListener("input", (event) => {
  const node = event.target;
  if (node.dataset.action === "search") {
    state.query = node.value;
    const caret = node.selectionStart;
    render();
    const again = app.querySelector("[data-action=search]");
    again.focus();
    again.setSelectionRange(caret, caret);
  } else if (node.dataset.action === "progress") {
    state.busy = true;
    const row = node.closest(".track");
    row.querySelector(".bar i").style.width = `${node.value}%`;
    row.querySelector("[data-pct]").textContent = `${node.value}%`;
  }
});

app.addEventListener("change", (event) => {
  const node = event.target;
  const id = node.dataset.id;
  if (node.dataset.action === "progress") {
    state.busy = false;
    const value = Number(node.value);
    change((desk) => {
      const task = desk.tasks.find((item) => item.id === id);
      if (!task) return;
      task.progress = value;
      if (value >= 100) task.status = "done";
      else if (task.status === "done") task.status = "doing";
      else if (value > 0 && task.status === "todo") task.status = "doing";
    }, value >= 100 ? "Marked done" : `Progress set to ${value}%`);
  } else if (node.dataset.action === "status") {
    change((desk) => {
      const task = desk.tasks.find((item) => item.id === id);
      if (!task) return;
      task.status = node.value;
      if (node.value === "done") task.progress = 100;
      else if (task.progress >= 100) task.progress = 90;
    }, `Status: ${label(statuses, node.value)}`);
  } else if (node.dataset.action === "finance-month") {
    state.financeMonth = node.value;
    render();
  } else if (node.dataset.action === "tracker-tournament") {
    selectTrackerTournament(state, api, node.value);
  } else if (node.dataset.action === "tracker-category") {
    state.trackerCategory = node.value;
    render();
  } else if (node.dataset.action === "product-sprint") {
    state.productSprint = node.value;
    render();
  } else if (node.dataset.action === "product-owner") {
    state.productOwner = node.value;
    render();
  } else if (node.dataset.action === "ga-range") {
    state.analyticsRange = node.value;
    if (node.value !== "custom") loadAnalytics(state, api, { force: true, mode: "overview" });
    else render();
  } else if (node.dataset.action === "ga-compare") {
    state.analyticsCompare = node.checked;
    loadAnalytics(state, api, { force: true, mode: "overview" });
  } else if (node.dataset.action === "ga-start") {
    state.analyticsCustomStart = node.value;
  } else if (node.dataset.action === "ga-end") {
    state.analyticsCustomEnd = node.value;
  } else if (node.dataset.action === "ga-series") {
    state.analyticsSeriesMetric = node.value;
    render();
  }
});

app.addEventListener("dragstart", (event) => {
  const card = event.target.closest?.("[data-drag]");
  if (!card) return;
  state.busy = true;
  event.dataTransfer.setData("text/plain", card.dataset.drag);
  event.dataTransfer.effectAllowed = "move";
  card.classList.add("dragging");
});
app.addEventListener("dragend", (event) => {
  state.busy = false;
  event.target.closest?.("[data-drag]")?.classList.remove("dragging");
  app.querySelectorAll(".column.over").forEach((c) => c.classList.remove("over"));
});
app.addEventListener("dragover", (event) => {
  const column = event.target.closest?.(".column");
  if (!column) return;
  event.preventDefault();
  app.querySelectorAll(".column.over").forEach((c) => c !== column && c.classList.remove("over"));
  column.classList.add("over");
});
app.addEventListener("drop", (event) => {
  const column = event.target.closest?.(".column");
  if (!column) return;
  event.preventDefault();
  column.classList.remove("over");
  state.busy = false;
  const id = event.dataTransfer.getData("text/plain");
  if (id) moveProduct(id, column.dataset.stage);
});

document.addEventListener("keydown", (event) => {
  if (event.key === "Escape" && state.modal) {
    state.modal = null;
    render();
  }
});

state.render = render;

async function boot() {
  render();
  if (!state.password) return;
  try {
    await load();
  } catch (error) {
    if (error.message !== "auth") toast(error.message);
  }
  render();
  if (state.view === "overview" || state.view === "meta") {
    loadMeta(false, { quiet: true });
  }
}

setInterval(() => {
  if (!state.password || state.modal || state.busy || document.activeElement?.dataset?.action === "search") return;
  const before = JSON.stringify(state.data);
  load()
    .then(() => {
      if (JSON.stringify(state.data) !== before) render();
    })
    .catch(() => {});
}, 20000);

boot();
