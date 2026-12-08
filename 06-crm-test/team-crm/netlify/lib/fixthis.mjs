import tls from "node:tls";
import nodemailer from "nodemailer";
import { readKey, writeKey } from "./desk.mjs";

const KEY = "fixthis";
const ALERT_TO = "ashdubal4@gmail.com";
const INTERVALS = new Set([15, 30, 60]);

/// Fix this mail already fixed and shipped. A re-check never picks these up.
export const WORKED_MAIL_IDS = [
  "<CADDnGOAq83jwNPPFucn_fr=TvJNEzK0fH5xOqC+hNzKW7DpXWw@mail.gmail.com>",
  "<CADDnGOCX+M_JJiYqdsCBLvNK=D_yKP5esMNK5MjZom6QTvexvg@mail.gmail.com>",
];

export function defaultWatch() {
  return {
    enabled: true,
    intervalMinutes: 30,
    lastRunAt: 0,
    lastError: "",
    nextRunAt: 0,
    seen: [],
    catered: [],
    running: [],
    items: [],
  };
}

export function normalizeMailId(id) {
  return String(id || "").trim().toLowerCase();
}

export function cateredSet(ids) {
  return new Set(
    [...WORKED_MAIL_IDS, ...(ids || [])].map(normalizeMailId).filter(Boolean),
  );
}

export function runningId(entry) {
  if (entry && typeof entry === "object") return normalizeMailId(entry.id);
  return normalizeMailId(entry);
}

export function runningSet(ids) {
  return new Set((ids || []).map(runningId).filter(Boolean));
}

/// One record per mail id. Older saves stored a bare id and have no start time.
export function runningEntries(entries) {
  const map = new Map();
  for (const entry of entries || []) {
    const id = runningId(entry);
    if (!id) continue;
    const startedAt = Number(entry?.startedAt) || 0;
    const prev = map.get(id);
    map.set(id, { id, startedAt: startedAt || prev?.startedAt || 0 });
  }
  return [...map.values()];
}

/// Remember the first time this mail entered the automation.
export function markRunning(entries, id, now) {
  const key = normalizeMailId(id);
  const list = runningEntries(entries);
  if (!key) return list;
  const current = list.find((entry) => entry.id === key);
  if (!current) list.push({ id: key, startedAt: now });
  else if (!current.startedAt) current.startedAt = now;
  return list;
}

export function startedAtFor(entries, id) {
  const key = normalizeMailId(id);
  const found = runningEntries(entries).find((entry) => entry.id === key);
  return Number(found?.startedAt) || 0;
}

/// A mailbox re-check must not wipe the time the automation started.
export function mergeScannedItem(previous, next, runningStartedAt = 0) {
  if (!next) return next;
  const startedAt = Number(next.startedAt) || Number(previous?.startedAt) || Number(runningStartedAt) || 0;
  const merged = { ...(previous || {}), ...next };
  if (!next.body && previous?.body) merged.body = previous.body;
  if (startedAt) merged.startedAt = startedAt;
  else delete merged.startedAt;
  return merged;
}

/// Notices this watch sends. They are not new Fix this requests.
export function isOwnNotice(subject) {
  const text = String(subject || "").trim().toLowerCase();
  return text.startsWith("fix this mail arrived") || text.startsWith("sports1 mailbox notice");
}

export function mailStatus(id, state) {
  const key = normalizeMailId(id);
  if (!key) return "open";
  if (cateredSet(state?.catered).has(key)) return "done";
  if (runningSet(state?.running).has(key)) return "running";
  return "open";
}

/// Mail still open. Checked mail and mail already worked on are left out.
export function openFixThisItems(items, cateredIds, runningIds = []) {
  const done = cateredSet(cateredIds);
  const busy = runningSet(runningIds);
  return (items || []).filter(
    (item) =>
      item?.id &&
      subjectIsFixThis(item.subject) &&
      !isOwnNotice(item.subject) &&
      !done.has(normalizeMailId(item.id)) &&
      !busy.has(normalizeMailId(item.id)),
  );
}

export function clampInterval(value) {
  const n = Number(value);
  return INTERVALS.has(n) ? n : 30;
}

export function isDue(state, now = Date.now()) {
  if (!state?.enabled) return false;
  const last = Number(state.lastRunAt) || 0;
  return now - last >= clampInterval(state.intervalMinutes) * 60 * 1000;
}

export function subjectIsFixThis(subject) {
  return String(subject || "").trim().toLowerCase().startsWith("fix this");
}

function quote(value) {
  return `"${String(value).replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"`;
}

function decodeMime(value) {
  return String(value || "").replace(/=\?([^?]+)\?([BbQq])\?([^?]*)\?=/g, (_, charset, enc, text) => {
    try {
      if (enc.toUpperCase() === "B") {
        return Buffer.from(text, "base64").toString(charset || "utf8");
      }
      const bytes = text
        .replace(/_/g, " ")
        .replace(/=([0-9A-Fa-f]{2})/g, (m, hex) => String.fromCharCode(parseInt(hex, 16)));
      return bytes;
    } catch {
      return text;
    }
  });
}

function headerValue(raw, name) {
  const match = String(raw).match(new RegExp(`^${name}:\\s*([\\s\\S]*?)(?=\\r?\\n\\S|$)`, "im"));
  if (!match) return "";
  return decodeMime(match[1].replace(/\r?\n[ \t]+/g, " ")).trim();
}

function snippetFrom(raw) {
  const text = String(raw || "")
    .replace(/\r/g, "")
    .replace(/--[^\n]+/g, " ")
    .replace(/<[^>]+>/g, " ")
    .replace(/\s+/g, " ")
    .trim();
  return text.slice(0, 360);
}

function imageCount(raw) {
  return (String(raw).match(/content-type:\s*image\//gi) || []).length;
}

/// Minimal Gmail IMAP session. Resolves when the tagged reply arrives.
function imapCommand(sock, tag, command, timeoutMs = 25000) {
  return new Promise((resolve, reject) => {
    let buf = Buffer.alloc(0);
    const lines = [];
    const timer = setTimeout(() => {
      cleanup();
      reject(new Error(`IMAP timed out on ${tag}`));
    }, timeoutMs);
    const onData = (chunk) => {
      buf = Buffer.concat([buf, chunk]);
      while (buf.length) {
        const marker = buf.indexOf("\r\n");
        if (marker === -1) return;
        const line = buf.subarray(0, marker).toString("utf8");
        buf = buf.subarray(marker + 2);
        const literal = line.match(/\{(\d+)\}\s*$/);
        if (literal) {
          const size = Number(literal[1]);
          if (buf.length < size) {
            buf = Buffer.concat([Buffer.from(`${line}\r\n`), buf]);
            return;
          }
          const body = buf.subarray(0, size);
          buf = buf.subarray(size);
          lines.push(`${line}\r\n${body.toString("utf8")}`);
          continue;
        }
        lines.push(line);
        if (line.startsWith(`${tag} `)) {
          cleanup();
          const ok = line.startsWith(`${tag} OK`);
          if (!ok) reject(new Error(line.slice(0, 180)));
          else resolve(lines);
          return;
        }
      }
    };
    const onError = (error) => {
      cleanup();
      reject(error);
    };
    function cleanup() {
      clearTimeout(timer);
      sock.off("data", onData);
      sock.off("error", onError);
    }
    sock.on("data", onData);
    sock.on("error", onError);
    sock.write(`${tag} ${command}\r\n`);
  });
}

function connectImap() {
  return new Promise((resolve, reject) => {
    const sock = tls.connect({ host: "imap.gmail.com", port: 993, servername: "imap.gmail.com" });
    let buf = "";
    const timer = setTimeout(() => {
      sock.destroy();
      reject(new Error("IMAP greeting timed out"));
    }, 15000);
    sock.on("data", (chunk) => {
      buf += chunk.toString("utf8");
      if (buf.includes("\r\n")) {
        clearTimeout(timer);
        sock.removeAllListeners("data");
        resolve(sock);
      }
    });
    sock.on("error", (error) => {
      clearTimeout(timer);
      reject(error);
    });
  });
}

export async function scanFixThisMail() {
  const user = process.env.SMTP_USER;
  const pass = process.env.SMTP_PASS;
  if (!user || !pass) throw new Error("Mailbox is not configured on this site.");
  const sock = await connectImap();
  try {
    await imapCommand(sock, "A1", `LOGIN ${quote(user)} ${quote(pass)}`);
    await imapCommand(sock, "A2", `SELECT ${quote("[Gmail]/All Mail")}`);
    const found = await imapCommand(sock, "A3", `UID SEARCH SUBJECT ${quote("fix this")}`);
    const search = found.find((line) => line.startsWith("* SEARCH")) || "* SEARCH";
    const uids = search.split(/\s+/).slice(2).filter((part) => /^\d+$/.test(part));
    const recent = uids.slice(-12);
    const items = [];
    for (const uid of recent) {
      const rows = await imapCommand(
        sock,
        `F${uid}`,
        `UID FETCH ${uid} (BODY.PEEK[HEADER.FIELDS (SUBJECT DATE FROM MESSAGE-ID)] BODY.PEEK[TEXT]<0.20000>)`,
      );
      const blob = rows.join("\n");
      const subject = headerValue(blob, "Subject");
      if (!subjectIsFixThis(subject)) continue;
      const messageId = headerValue(blob, "Message-ID") || `uid:${uid}`;
      items.push({
        id: messageId.slice(0, 180),
        subject: subject.replace(/\s+/g, " ").slice(0, 180),
        from: headerValue(blob, "From").slice(0, 120),
        date: headerValue(blob, "Date").slice(0, 80),
        snippet: snippetFrom(blob),
        body: blob.slice(0, 20000),
        imageCount: imageCount(blob),
        foundAt: Date.now(),
      });
    }
    await imapCommand(sock, "A9", "LOGOUT").catch(() => {});
    sock.end();
    return items;
  } catch (error) {
    sock.destroy();
    throw error;
  }
}

async function load() {
  const saved = await readKey(KEY, null);
  const state = { ...defaultWatch(), ...(saved || {}) };
  state.catered = [...cateredSet(state.catered)];
  state.running = runningEntries(state.running).filter((entry) => !cateredSet(state.catered).has(entry.id));
  return state;
}

function withStatus(item, state) {
  const status = mailStatus(item.id, state);
  const startedAt = Number(item.startedAt) || startedAtFor(state.running, item.id) || 0;
  const row = { ...item, status };
  if (startedAt) row.startedAt = startedAt;
  return row;
}

function publicView(state) {
  const interval = clampInterval(state.intervalMinutes);
  const last = Number(state.lastRunAt) || 0;
  const open = [];
  const running = [];
  const finished = [];
  for (const item of state.items || []) {
    if (!item?.id || isOwnNotice(item.subject)) continue;
    const row = withStatus(item, state);
    if (row.status === "done") finished.push(row);
    else if (row.status === "running") running.push(row);
    else open.push(row);
  }
  return {
    enabled: Boolean(state.enabled),
    intervalMinutes: interval,
    lastRunAt: last,
    lastError: state.lastError || "",
    nextRunAt: state.enabled && last ? last + interval * 60 * 1000 : 0,
    items: open.slice(0, 30),
    running: running.slice(0, 30),
    done: finished.slice(0, 30),
  };
}

export async function readWatch() {
  return publicView(await load());
}

export async function saveControls({ enabled, intervalMinutes, cateredId, catered, mailId, status }) {
  const state = await load();
  if (typeof enabled === "boolean") state.enabled = enabled;
  if (intervalMinutes != null) state.intervalMinutes = clampInterval(intervalMinutes);

  const id = normalizeMailId(String(mailId || cateredId || "").slice(0, 180));
  const nextStatus = status || (cateredId ? (catered === false ? "open" : "done") : "");
  if (id && nextStatus) {
    const done = cateredSet(state.catered);
    let records = runningEntries(state.running);
    if (nextStatus === "done") {
      done.add(id);
      records = records.filter((entry) => entry.id !== id);
    } else if (nextStatus === "running") {
      if (!done.has(id)) {
        records = markRunning(records, id, Date.now());
        const startedAt = startedAtFor(records, id);
        state.items = (state.items || []).map((item) =>
          normalizeMailId(item.id) === id ? mergeScannedItem(item, item, startedAt) : item,
        );
      }
    } else if (nextStatus === "open") {
      if (!WORKED_MAIL_IDS.some((known) => normalizeMailId(known) === id)) done.delete(id);
      records = records.filter((entry) => entry.id !== id);
      state.items = (state.items || []).map((item) => {
        if (normalizeMailId(item.id) !== id) return item;
        const copy = { ...item };
        delete copy.startedAt;
        return copy;
      });
    }
    state.catered = [...done].slice(-200);
    state.running = records.slice(-40);
  } else if (cateredId) {
    const legacy = normalizeMailId(String(cateredId).slice(0, 180));
    const set = cateredSet(state.catered);
    let records = runningEntries(state.running);
    if (catered === false && !WORKED_MAIL_IDS.some((known) => normalizeMailId(known) === legacy)) {
      set.delete(legacy);
    } else if (legacy) {
      set.add(legacy);
      records = records.filter((entry) => entry.id !== legacy);
    }
    state.catered = [...set].slice(-200);
    state.running = records.slice(-40);
  }
  await writeKey(KEY, state);
  return publicView(state);
}

async function alertNew(items) {
  const configHost = process.env.SMTP_HOST;
  const user = process.env.SMTP_USER;
  const pass = process.env.SMTP_PASS;
  const from = process.env.MAIL_FROM || user;
  if (!configHost || !user || !pass || !from || !items.length) return;
  const transport = nodemailer.createTransport({
    host: configHost,
    port: Number(process.env.SMTP_PORT || 587),
    secure: Number(process.env.SMTP_PORT || 587) === 465,
    auth: { user, pass },
  });
  const lines = items.map((item) => `• ${item.subject}\n  ${item.snippet || "(no body text)"}`);
  await transport.sendMail({
    from,
    to: ALERT_TO,
    subject: `Sports1 mailbox notice (${items.length})`,
    text: [
      "Sports1 received mail whose subject starts with Fix this.",
      "It is listed in the CRM Fix this tab. This check does not change the app by itself.",
      "",
      ...lines,
    ].join("\n"),
  });
}

export async function runCheck() {
  const state = await load();
  try {
    const found = await scanFixThisMail();
    const seen = new Set((state.seen || []).map(normalizeMailId));
    const done = cateredSet(state.catered);
    const busy = runningSet(state.running);
    const fresh = openFixThisItems(found, done, busy).filter(
      (item) => item.id && !seen.has(normalizeMailId(item.id)),
    );
    for (const item of found) {
      if (item.id) seen.add(normalizeMailId(item.id));
    }
    state.lastRunAt = Date.now();
    state.lastError = "";
    state.seen = [...seen].slice(-200);
    state.catered = [...done].slice(-200);
    const byId = new Map((state.items || []).map((item) => [normalizeMailId(item.id), item]));
    for (const item of found) {
      if (!item.id) continue;
      const key = normalizeMailId(item.id);
      byId.set(key, mergeScannedItem(byId.get(key), item, startedAtFor(state.running, key)));
    }
    state.items = [...byId.values()]
      .filter((item) => !isOwnNotice(item.subject))
      .slice(-40)
      .reverse();
    await writeKey(KEY, state);
    if (fresh.length) await alertNew(fresh).catch(() => {});
    return publicView(state);
  } catch (error) {
    state.lastRunAt = Date.now();
    state.lastError = String(error?.message || "Check failed").slice(0, 180);
    await writeKey(KEY, state);
    return publicView(state);
  }
}

export async function runIfDue(now = Date.now()) {
  const state = await load();
  if (!isDue(state, now)) return publicView(state);
  return runCheck();
}
