import {
  allowed,
  clean,
  gateResponse,
  mailReady,
  readDesk,
  readKey,
  readLog,
  sendTaskMail,
  siteUrl,
  writeDesk,
  writeLog,
} from "../lib/desk.mjs";

async function meta() {
  const [log, run, productCheck] = await Promise.all([
    readLog(),
    readKey("cron-status", null),
    readKey("product-check", null),
  ]);
  const lastMail = {};
  for (const entry of Object.values(log)) {
    const id = entry?.task || entry?.call;
    if (!id) continue;
    if (!lastMail[id] || lastMail[id].at < entry.at) lastMail[id] = entry;
  }
  return { mailReady: mailReady(), lastRun: run, lastMail, productCheck };
}

async function notifyAssigned(before, after) {
  if (!mailReady()) return;
  const known = new Map(before.tasks.map((task) => [task.id, task]));
  const fresh = after.tasks.filter((task) => {
    if (!task.ownerEmail || task.status === "done") return false;
    const old = known.get(task.id);
    return !old || old.ownerEmail !== task.ownerEmail;
  });
  if (!fresh.length) return;
  const log = await readLog();
  const results = await Promise.allSettled(
    fresh.map(async (task) => {
      const key = `assigned:${task.id}:${task.ownerEmail}`;
      if (log[key]) return;
      await sendTaskMail("assigned", task, siteUrl());
      log[key] = { at: Date.now(), task: task.id, kind: "assigned", to: task.ownerEmail };
    }),
  );
  for (const result of results) {
    if (result.status === "rejected") console.error("Assignment email failed", result.reason?.message);
  }
  await writeLog(log);
}

export default async (req) => {
  const gate = allowed(req);
  if (gate !== "ok") return gateResponse(gate);

  try {
    if (req.method === "GET") {
      return Response.json({ ...(await readDesk()), meta: await meta() });
    }

    if (req.method === "PUT") {
      let body;
      try {
        body = await req.json();
      } catch {
        return Response.json({ error: "Send the CRM data as JSON." }, { status: 400 });
      }
      const before = await readDesk();
      const next = clean(body, before);
      await writeDesk(next);
      await notifyAssigned(before, next).catch((error) => console.error("Assignment emails", error?.message));
      return Response.json({ ...next, meta: await meta() });
    }
  } catch (error) {
    console.error(error);
    return Response.json({ error: "The CRM could not be saved. Try again in a moment." }, { status: 500 });
  }

  return Response.json({ error: "Use GET or PUT." }, { status: 405 });
};

export const config = { path: "/api/crm" };
