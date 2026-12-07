import { timingSafeEqual } from "node:crypto";
import { mkdir, readFile, writeFile } from "node:fs/promises";
import path from "node:path";
import { getStore } from "@netlify/blobs";
import nodemailer from "nodemailer";

export const empty = () => ({ tasks: [], expenses: [], product: [], calls: [] });

const STATUSES = new Set(["todo", "doing", "blocked", "done"]);
const STAGES = new Set(["backlog", "todo", "doing", "review", "done"]);
const TYPES = new Set(["feature", "bug", "improvement", "research"]);
const PRIORITIES = new Set(["p0", "p1", "p2", "p3"]);
const CALL_STATUSES = new Set(["open", "won", "passed"]);
const CLOCK = /^\d{2}:\d{2}$/;
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const IST_OFFSET = "+05:30";

export function isEmail(value) {
  return typeof value === "string" && EMAIL.test(value.trim());
}

export function allowed(req) {
  const secret = process.env.CRM_PASSWORD || "";
  if (!secret) return "unconfigured";
  const header = req.headers.get("authorization") || "";
  const token = header.startsWith("Bearer ") ? header.slice(7) : "";
  const a = Buffer.from(token);
  const b = Buffer.from(secret);
  if (a.length === 0 || a.length !== b.length) return "denied";
  return timingSafeEqual(a, b) ? "ok" : "denied";
}

export function gateResponse(gate) {
  if (gate === "unconfigured") {
    return Response.json({ error: "The CRM password is not set on this site yet." }, { status: 503 });
  }
  return Response.json({ error: "That password is not right." }, { status: 401 });
}

const text = (value, max = 300) => (typeof value === "string" ? value.trim().slice(0, max) : "");
const day = (value) => (/^\d{4}-\d{2}-\d{2}$/.test(value || "") ? value : "");
const stamp = (value) => (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(value || "") ? value : "");

function cleanTask(item) {
  const progress = Math.max(0, Math.min(100, Math.round(Number(item.progress) || 0)));
  const status = progress >= 100 ? "done" : STATUSES.has(item.status) ? item.status : "todo";
  return {
    id: text(item.id, 40),
    day: day(item.day),
    name: text(item.name, 200),
    owner: text(item.owner, 120),
    ownerEmail: isEmail(item.ownerEmail) ? item.ownerEmail.trim().toLowerCase() : "",
    eta: stamp(item.eta),
    progress: status === "done" ? 100 : progress,
    status,
    notes: text(item.notes, 2000),
    createdAt: Number(item.createdAt) || Date.now(),
  };
}

export const SPENDERS = ["Yash Dubal", "Suraj Patel", "Benjim Mathew"];

/// Maps older free-text names ("yash", "Suraj P") to one of [SPENDERS];
/// anything else is kept as typed so no expense loses its owner.
export function spender(value) {
  const raw = text(value, 120);
  const first = raw.toLowerCase().split(/\s+/)[0] || "";
  if (!first) return "";
  const match = SPENDERS.find((name) => {
    const own = name.toLowerCase().split(" ")[0];
    return own === first || (first.length >= 4 && own.startsWith(first.slice(0, 4)));
  });
  return match || raw;
}

function cleanExpense(item) {
  const amountPaise = Math.max(0, Math.round(Number(item.amountPaise) || 0));
  return {
    id: text(item.id, 40),
    name: text(item.name, 200),
    spentBy: spender(item.spentBy),
    amountPaise,
    day: day(item.day),
    note: text(item.note, 1000),
  };
}

const BUILD_ASKS = new Set(["", "waiting", "yes", "later"]);

function cleanProduct(item) {
  const stage = STAGES.has(item.stage) ? item.stage : "backlog";
  return {
    id: text(item.id, 40),
    name: text(item.name, 200),
    type: TYPES.has(item.type) ? item.type : "feature",
    priority: PRIORITIES.has(item.priority) ? item.priority : "p2",
    stage,
    assignee: text(item.assignee, 120),
    sprint: text(item.sprint, 60),
    due: day(item.due),
    points: Math.max(0, Math.min(100, Math.round(Number(item.points) || 0))),
    notes: text(item.notes, 4000),
    createdAt: Number(item.createdAt) || Date.now(),
    doneAt: stage === "done" ? Number(item.doneAt) || Date.now() : 0,
    buildAsk: BUILD_ASKS.has(item.buildAsk) ? item.buildAsk : "",
    buildAskedAt: Number(item.buildAskedAt) || 0,
    buildYesAt: Number(item.buildYesAt) || 0,
  };
}

/// 7:00 IST is morning, 17:00 IST is evening. Hour is already in IST.
export function todoBuildSlot(now = Date.now()) {
  const { date, hour } = istParts(now);
  const slot = hour < 12 ? "morning" : "evening";
  return { date, slot, key: `productcheck:${date}:${slot}` };
}

/// Ask for a Yes on every Product Tracker item still in To do.
/// Items already approved stay approved. Backlog and in-progress items are left alone.
export function askTodoBuild(desk, now = Date.now()) {
  const slot = todoBuildSlot(now);
  const asked = [];
  for (const item of desk.product || []) {
    if (item.stage !== "todo") continue;
    if (item.buildAsk === "yes") continue;
    item.buildAsk = "waiting";
    item.buildAskedAt = now;
    asked.push({ id: item.id, name: item.name, priority: item.priority, type: item.type });
  }
  return { ...slot, at: now, waiting: asked.length, items: asked };
}

function teamMember(value) {
  const named = spender(value);
  return SPENDERS.includes(named) ? named : "";
}

function cleanCall(item) {
  const status = CALL_STATUSES.has(item.status) ? item.status : "open";
  return {
    id: text(item.id, 40),
    name: text(item.name, 200),
    phone: text(item.phone, 24),
    org: text(item.org, 160),
    talkedBy: teamMember(item.talkedBy),
    owner: text(item.owner, 120),
    ownerEmail: isEmail(item.ownerEmail) ? item.ownerEmail.trim().toLowerCase() : "",
    calledOn: day(item.calledOn),
    nextCall: day(item.nextCall),
    nextTime: CLOCK.test(item.nextTime || "") ? item.nextTime : "",
    discussed: text(item.discussed, 4000),
    notes: text(item.notes, 4000),
    status,
    createdAt: Number(item.createdAt) || Date.now(),
    updatedAt: Number(item.updatedAt) || Date.now(),
  };
}

function cleanList(value, limit, map) {
  if (!Array.isArray(value)) return [];
  return value
    .filter((item) => item && typeof item === "object" && typeof item.id === "string" && item.id)
    .slice(0, limit)
    .map(map)
    .filter((item) => item.name);
}

export function clean(body, previous) {
  return {
    tasks: cleanList(body.tasks, 1000, cleanTask),
    expenses: cleanList(body.expenses, 2000, cleanExpense),
    product: cleanList(body.product, 2000, cleanProduct),
    // Older CRM tabs omit calls. Keep the saved list instead of wiping it.
    calls: Array.isArray(body.calls)
      ? cleanList(body.calls, 2000, cleanCall)
      : previous?.calls || [],
  };
}

const localDir = path.join(process.cwd(), "data");

function onNetlify() {
  return Boolean(process.env.NETLIFY || process.env.AWS_LAMBDA_FUNCTION_NAME);
}

function store() {
  return getStore({ name: "sports1-crm", consistency: "strong" });
}

export async function readKey(key, fallback) {
  try {
    return (await store().get(key, { type: "json" })) || fallback;
  } catch (error) {
    if (onNetlify()) throw error;
    try {
      return JSON.parse(await readFile(path.join(localDir, `${key}.json`), "utf8"));
    } catch {
      return fallback;
    }
  }
}

export async function writeKey(key, data) {
  try {
    await store().setJSON(key, data);
  } catch (error) {
    if (onNetlify()) throw error;
    await mkdir(localDir, { recursive: true });
    await writeFile(path.join(localDir, `${key}.json`), JSON.stringify(data));
  }
}

export const readDesk = () => readKey("desk", empty());
export const writeDesk = (data) => writeKey("desk", data);

export function etaTime(eta) {
  if (!eta) return NaN;
  return new Date(`${eta}:00${IST_OFFSET}`).getTime();
}

function istParts(ms) {
  const shifted = new Date(ms + 330 * 60000);
  return { date: shifted.toISOString().slice(0, 10), hour: shifted.getUTCHours() };
}

function prettyEta(eta) {
  const ms = etaTime(eta);
  if (Number.isNaN(ms)) return "no ETA";
  return new Intl.DateTimeFormat("en-IN", {
    timeZone: "Asia/Kolkata",
    weekday: "short",
    day: "numeric",
    month: "short",
    year: "numeric",
    hour: "numeric",
    minute: "2-digit",
  }).format(new Date(ms));
}

function mailConfig() {
  const host = process.env.SMTP_HOST;
  const user = process.env.SMTP_USER;
  const pass = process.env.SMTP_PASS;
  const from = process.env.MAIL_FROM || user;
  if (!host || !user || !pass || !from) return null;
  const port = Number(process.env.SMTP_PORT || 587);
  return { host, port, secure: port === 465, auth: { user, pass }, from };
}

export const mailReady = () => Boolean(mailConfig());

let transporter;
async function send(to, subject, html, textBody) {
  const config = mailConfig();
  if (!config) throw new Error("Email is not configured on this site.");
  transporter ||= nodemailer.createTransport({
    host: config.host,
    port: config.port,
    secure: config.secure,
    auth: config.auth,
  });
  await transporter.sendMail({
    from: config.from,
    replyTo: process.env.MAIL_REPLY_TO || undefined,
    to,
    subject,
    html,
    text: textBody,
  });
}

const escapeHtml = (value) =>
  String(value ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");

const headlines = {
  assigned: (task) => [`New task for you: ${task.name}`, "A task has been assigned to you."],
  soon: (task) => [`Due within 24 hours: ${task.name}`, "This task is due within the next 24 hours."],
  due: (task) => [`Due now: ${task.name}`, "This task has reached its ETA."],
  overdue: (task) => [`Still open: ${task.name}`, "This task is past its ETA and still open."],
  manual: (task) => [`Reminder: ${task.name}`, "Here is a reminder about your task."],
};

export async function sendTaskMail(kind, task, siteUrl) {
  const [subject, lead] = headlines[kind](task);
  const link = siteUrl ? `<p style="margin:20px 0 0"><a href="${escapeHtml(siteUrl)}" style="background:#0D9488;color:#fff;text-decoration:none;padding:10px 18px;border-radius:10px;font-weight:700;display:inline-block">Open the CRM</a></p>` : "";
  const rows = [
    ["Task", task.name],
    ["Owner", task.owner || "—"],
    ["Day", task.day || "—"],
    ["ETA", prettyEta(task.eta)],
    ["Progress", `${task.progress}%`],
  ]
    .map(
      ([k, v]) =>
        `<tr><td style="padding:6px 14px 6px 0;color:#64748B;font-size:13px">${k}</td><td style="padding:6px 0;font-weight:700;color:#0F172A">${escapeHtml(v)}</td></tr>`,
    )
    .join("");
  const html = `<!doctype html><html><body style="margin:0;background:#F1F5F9;font-family:Segoe UI,Helvetica,Arial,sans-serif">
  <div style="max-width:520px;margin:0 auto;padding:24px">
    <div style="background:#0F172A;color:#fff;border-radius:16px 16px 0 0;padding:18px 22px;font-weight:800;font-size:18px">Sports1 CRM</div>
    <div style="background:#fff;border-radius:0 0 16px 16px;padding:22px">
      <p style="margin:0 0 6px;color:#0F172A;font-size:16px">Hi ${escapeHtml(task.owner || "there")},</p>
      <p style="margin:0 0 16px;color:#334155">${lead}</p>
      <table style="border-collapse:collapse">${rows}</table>
      <div style="margin-top:14px;height:8px;background:#E2E8F0;border-radius:99px;overflow:hidden"><div style="height:8px;width:${task.progress}%;background:linear-gradient(90deg,#0D9488,#84CC16)"></div></div>
      ${task.notes ? `<p style="margin:16px 0 0;color:#334155;white-space:pre-wrap">${escapeHtml(task.notes)}</p>` : ""}
      ${link}
    </div>
  </div></body></html>`;
  const textBody = `Hi ${task.owner || "there"},\n\n${lead}\n\nTask: ${task.name}\nDay: ${task.day || "-"}\nETA: ${prettyEta(task.eta)}\nProgress: ${task.progress}%\n${task.notes ? `\n${task.notes}\n` : ""}${siteUrl ? `\nOpen the CRM: ${siteUrl}\n` : ""}`;
  await send(task.ownerEmail, subject, html, textBody);
}

export async function readLog() {
  return readKey("mail-log", {});
}

export async function writeLog(log) {
  const cutoff = Date.now() - 90 * 86400000;
  for (const [key, entry] of Object.entries(log)) {
    if ((entry?.at || 0) < cutoff) delete log[key];
  }
  await writeKey("mail-log", log);
}

function prettyDay(day) {
  if (!day) return "—";
  const [y, m, d] = day.split("-").map(Number);
  return new Intl.DateTimeFormat("en-IN", {
    timeZone: "Asia/Kolkata",
    day: "numeric",
    month: "short",
    year: "numeric",
  }).format(new Date(Date.UTC(y, m - 1, d)));
}

/// Email the owner on the morning of the next call, then once a day while it is late.
export function dueCallReminder(call, now) {
  if (!call?.ownerEmail || call.status === "won" || call.status === "passed" || !call.nextCall) return null;
  const { date, hour } = istParts(now);
  if (hour < 8) return null;
  if (call.nextCall === date) return { kind: "due", key: `calldue:${call.id}:${call.nextCall}` };
  if (call.nextCall < date) return { kind: "overdue", key: `calllate:${call.id}:${date}` };
  return null;
}

export async function sendCallMail(kind, call, siteUrl) {
  const when = call.nextTime ? `${prettyDay(call.nextCall)} at ${call.nextTime} IST` : prettyDay(call.nextCall);
  const lead = kind === "overdue"
    ? `The follow-up with ${call.name} is still open.`
    : kind === "manual"
      ? `Here is the follow-up note for ${call.name}.`
      : `Today is the follow-up with ${call.name}.`;
  const subject = kind === "overdue"
    ? `Follow-up overdue: ${call.name}`
    : kind === "manual"
      ? `Call reminder: ${call.name}`
      : `Call today: ${call.name}`;
  const link = siteUrl ? `<p style="margin:20px 0 0"><a href="${escapeHtml(siteUrl)}" style="background:#0D9488;color:#fff;text-decoration:none;padding:10px 18px;border-radius:10px;font-weight:700;display:inline-block">Open Lead Generator Tracker</a></p>` : "";
  const rows = [
    ["Client", call.name],
    ["Phone", call.phone || "—"],
    ["Organisation", call.org || "—"],
    ["Called on", prettyDay(call.calledOn)],
    ["Talked with", call.talkedBy || "—"],
    ["Next call", when],
    ["Who will call", call.owner || "—"],
  ]
    .map(
      ([k, v]) =>
        `<tr><td style="padding:6px 14px 6px 0;color:#64748B;font-size:13px">${k}</td><td style="padding:6px 0;font-weight:700;color:#0F172A">${escapeHtml(v)}</td></tr>`,
    )
    .join("");
  const html = `<!doctype html><html><body style="margin:0;background:#F1F5F9;font-family:Segoe UI,Helvetica,Arial,sans-serif">
  <div style="max-width:520px;margin:0 auto;padding:24px">
    <div style="background:#0F172A;color:#fff;border-radius:16px 16px 0 0;padding:18px 22px;font-weight:800;font-size:18px">Sports1 Lead Generator Tracker</div>
    <div style="background:#fff;border-radius:0 0 16px 16px;padding:22px">
      <p style="margin:0 0 6px;color:#0F172A;font-size:16px">Hi ${escapeHtml(call.owner || "there")},</p>
      <p style="margin:0 0 16px;color:#334155">${escapeHtml(lead)}</p>
      <table style="border-collapse:collapse">${rows}</table>
      ${call.discussed ? `<p style="margin:16px 0 0;color:#0F172A;font-weight:700">Discussed</p><p style="margin:6px 0 0;color:#334155;white-space:pre-wrap">${escapeHtml(call.discussed)}</p>` : ""}
      ${call.notes ? `<p style="margin:16px 0 0;color:#0F172A;font-weight:700">Notes</p><p style="margin:6px 0 0;color:#334155;white-space:pre-wrap">${escapeHtml(call.notes)}</p>` : ""}
      ${link}
    </div>
  </div></body></html>`;
  const textBody = `Hi ${call.owner || "there"},\n\n${lead}\n\nClient: ${call.name}\nPhone: ${call.phone || "-"}\nNext call: ${when}\n${call.discussed ? `\nDiscussed:\n${call.discussed}\n` : ""}${call.notes ? `\nNotes:\n${call.notes}\n` : ""}${siteUrl ? `\nOpen the CRM: ${siteUrl}\n` : ""}`;
  await send(call.ownerEmail, subject, html, textBody);
}

export function dueReminder(task, now) {
  if (task.status === "done" || task.progress >= 100 || !task.ownerEmail) return null;
  const eta = etaTime(task.eta);
  if (Number.isNaN(eta)) return null;
  const left = eta - now;
  const base = `${task.id}:${task.eta}`;
  if (left > 0 && left <= 24 * 3600000) return { kind: "soon", key: `soon:${base}` };
  if (left <= 0 && left > -24 * 3600000) return { kind: "due", key: `due:${base}` };
  if (left <= -24 * 3600000) {
    const { date, hour } = istParts(now);
    if (hour < 9) return null;
    return { kind: "overdue", key: `overdue:${base}:${date}` };
  }
  return null;
}

export function siteUrl() {
  return process.env.URL || "";
}
