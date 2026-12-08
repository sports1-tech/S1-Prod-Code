/** Sports1 CRM — Fix this mailbox watch. Runs in the cloud, not on a laptop. */

export function fixthisStateDefaults() {
  return { fixthis: null, fixthisLoading: false, fixthisError: "" };
}

export function fixthisNavIcon() {
  return `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="5" width="18" height="14" rx="2"/><path d="m3 7 9 6 9-6"/><path d="m15 13 2 2 4-4"/></svg>`;
}

function esc(value) {
  return String(value ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

function when(ms) {
  if (!ms) return "Not yet";
  return new Intl.DateTimeFormat("en-IN", {
    timeZone: "Asia/Kolkata",
    day: "numeric",
    month: "short",
    hour: "numeric",
    minute: "2-digit",
  }).format(new Date(ms));
}

function clock(ms) {
  if (!ms) return "—";
  return new Intl.DateTimeFormat("en-IN", {
    timeZone: "Asia/Kolkata",
    hour: "numeric",
    minute: "2-digit",
  }).format(new Date(ms));
}

function prettyDate(value) {
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return String(value || "").trim();
  return when(date.getTime());
}

function cleanMailBody(value) {
  let text = String(value || "");
  const charset = text.match(/charset\s*=\s*"[^"]+"\s*/i);
  if (charset && text.indexOf(charset[0]) < 220) {
    text = text.slice(text.indexOf(charset[0]) + charset[0].length);
  }
  text = text
    .replace(/\*\s*\d+\s+FETCH\b[^A-Za-z]*/g, " ")
    .replace(/\bUID\s+\d+\b/gi, " ")
    .replace(/\bBODY\[[^\]]*\](?:<[^>]*>)?(?:\s*\{\d+\})?/gi, " ")
    .replace(/\bContent-Type\s*:[^;]{0,80};?/gi, " ")
    .replace(/\bContent-Transfer-Encoding\s*:\s*\S+/gi, " ")
    .replace(/\bboundary\s*=\s*"[^"]*"/gi, " ")
    .replace(/multipart\/[\w.+-]+/gi, " ")
    .replace(/\{\d+\}/g, " ")
    // Screenshot attachments show up as JPEG base64 (/9j/…) — drop them.
    .replace(/data:image\/[a-z0-9.+-]+;base64,[A-Za-z0-9+/=\s]+/gi, " ")
    .replace(/\/9j\/[A-Za-z0-9+/=\s]{80,}/g, " ")
    .replace(/(?:^|\n)(?:[A-Za-z0-9+/]{60,}={0,2}\s*){3,}/g, "\n")
    .replace(/\b[A-Za-z0-9+/]{200,}={0,2}\b/g, " ")
    .replace(/[ \t]+\n/g, "\n")
    .replace(/\n{3,}/g, "\n\n")
    .replace(/[ \t]{2,}/g, " ")
    .trim();
  if (!text || /^[A-Za-z0-9+/=]{40,}$/.test(text)) {
    return "No message text (screenshot attached — see image count).";
  }
  return text;
}

export function fixthisPage(state, { header }) {
  const watch = state.fixthis;
  if (state.fixthisLoading && !watch) {
    return `${header("Fix this", "Checks Sports1 mail while this laptop is off.", "")}<p class="empty">Loading…</p>`;
  }
  if (!watch) {
    return `${header("Fix this", "Checks Sports1 mail while this laptop is off.", "")}<p class="empty">${esc(state.fixthisError || "Open this tab to load the watch.")}</p>`;
  }
  const on = Boolean(watch.enabled);
  const open = watch.items || [];
  const running = watch.running || [];
  const done = watch.done || [];
  const tools = `<button class="btn primary" data-action="fixthis-now" ${state.fixthisLoading ? "disabled" : ""}>${state.fixthisLoading ? "Checking…" : "Check now"}</button>`;
  const intervals = [15, 30, 60]
    .map(
      (minutes) =>
        `<button type="button" class="pill ${watch.intervalMinutes === minutes ? "on" : ""}" data-action="fixthis-interval" data-minutes="${minutes}">${minutes} min</button>`,
    )
    .join("");
  const images = (count) => {
    const n = Number(count) || 0;
    return n === 1 ? "1 image" : `${n} images`;
  };
  const badgeFor = (status) => {
    if (status === "done") return `<span class="badge done">Done</span>`;
    if (status === "running") return `<span class="badge soon">Running</span>`;
    return `<span class="badge doing">Open</span>`;
  };
  const card = (item) => {
    const status = item.status || "open";
    const entered = Number(item.startedAt)
      ? `<p class="fix-entered">Entered the automation · ${esc(when(item.startedAt))}</p>`
      : "";
    return `<article class="fix-card ${status === "done" ? "is-done" : status === "running" ? "is-running" : ""}">
      <div class="fix-card-top">
        ${badgeFor(status)}
        <label class="fix-check">
          <input type="checkbox" data-action="fixthis-done" data-id="${esc(item.id)}" ${status === "done" ? "checked" : ""}>
          <span>${status === "done" ? "Skipped next run" : status === "running" ? "Cloud agent is fixing this" : "Mark done"}</span>
        </label>
      </div>
      <h3>${esc(item.subject || "Fix this")}</h3>
      <p class="fix-meta">${esc(prettyDate(item.date))} · ${esc(images(item.imageCount))}</p>
      ${entered}
      <p class="fix-body">${esc(cleanMailBody(item.body || item.snippet))}</p>
    </article>`;
  };
  const openRows = open.length
    ? open.map((item) => card(item)).join("")
    : `<section class="panel"><p class="empty">Nothing open. New Fix this mail will show up here.</p></section>`;
  const runningRows = running.length
    ? `<div class="fix-section">
        <div class="fix-head"><h2>Running</h2><span class="badge soon">${running.length}</span></div>
        <div class="fix-list">${running.map((item) => card(item)).join("")}</div>
      </div>`
    : "";
  const doneRows = done.length
    ? `<div class="fix-section">
        <div class="fix-head"><h2>Already worked on</h2><span class="badge done">${done.length}</span></div>
        <div class="fix-list">${done.map((item) => card(item)).join("")}</div>
      </div>`
    : "";
  return `
    ${header("Fix this", "The mailbox is checked in the cloud. Open mail waits, Running is being fixed, Done is skipped next run.", tools)}
    <div class="fix-board">
      <div class="metrics">
        <article class="metric" style="--accent:${on ? "var(--court)" : "var(--amber)"}"><span>Watch</span><strong>${on ? "On" : "Off"}</strong><em>Every ${esc(watch.intervalMinutes)} min</em></article>
        <article class="metric" style="--accent:${open.length ? "var(--amber)" : "var(--court)"}"><span>Open</span><strong>${open.length}</strong><em>${open.length ? "Still to do" : "All clear"}</em></article>
        <article class="metric" style="--accent:var(--amber)"><span>Running</span><strong>${running.length}</strong><em>Being fixed now</em></article>
        <article class="metric" style="--accent:#10B981"><span>Done</span><strong>${done.length}</strong><em>Skipped next run</em></article>
      </div>
      <section class="panel fix-bar">
        <div class="fix-watch">
          <button type="button" class="fix-toggle ${on ? "on" : ""}" data-action="fixthis-toggle" aria-pressed="${on ? "true" : "false"}" aria-label="${on ? "Turn the watch off" : "Turn the watch on"}"><span></span></button>
          <div>
            <b>${on ? "Watching the mailbox" : "Watch is paused"}</b>
            <p>${on ? "Runs in the cloud, even when the laptop is off." : "Turn it on to keep checking Fix this mail."}</p>
          </div>
        </div>
        <div class="fix-gap">
          <span>Every</span>
          <div class="fix-pills">${intervals}</div>
        </div>
      </section>
      ${watch.lastError ? `<p class="fix-error">${esc(watch.lastError)}</p>` : ""}
      <div class="fix-section">
        <div class="fix-head"><h2>Open mail</h2><span class="badge ${open.length ? "doing" : "done"}">${open.length}</span></div>
        <div class="fix-list">${openRows}</div>
      </div>
      ${runningRows}
      ${doneRows}
    </div>
  `;
}

export async function loadFixthis(state, api, { force = false } = {}) {
  if (state.fixthisLoading) return;
  if (state.fixthis && !force) return;
  state.fixthisLoading = true;
  state.fixthisError = "";
  state.render?.();
  try {
    state.fixthis = await api("GET", "/api/fixthis");
  } catch (error) {
    if (error.message !== "auth") state.fixthisError = error.message;
  } finally {
    state.fixthisLoading = false;
    state.render?.();
  }
}

export async function saveFixthis(state, api, body, message) {
  state.fixthisLoading = true;
  state.render?.();
  try {
    state.fixthis = await api("POST", "/api/fixthis", body);
    state.fixthisError = state.fixthis.lastError || "";
  } catch (error) {
    if (error.message !== "auth") state.fixthisError = error.message;
  } finally {
    state.fixthisLoading = false;
    state.render?.();
  }
  if (message && !state.fixthisError) {
    const toastNode = document.querySelector("#toast");
    if (toastNode) {
      toastNode.textContent = message;
      toastNode.classList.add("show");
      setTimeout(() => toastNode.classList.remove("show"), 2600);
    }
  }
}
