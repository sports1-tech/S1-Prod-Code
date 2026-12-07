import { dueCallReminder, dueReminder, mailReady, readDesk, readLog, sendCallMail, sendTaskMail, siteUrl, writeKey, writeLog } from "../lib/desk.mjs";

export default async () => {
  const now = Date.now();
  if (!mailReady()) {
    await writeKey("cron-status", { at: now, sent: 0, failed: 0, note: "Email is not configured." });
    return new Response("Email is not configured.");
  }
  const [desk, log] = await Promise.all([readDesk(), readLog()]);
  let sent = 0;
  let failed = 0;
  for (const task of desk.tasks) {
    const due = dueReminder(task, now);
    if (!due || log[due.key]) continue;
    try {
      await sendTaskMail(due.kind, task, siteUrl());
      log[due.key] = { at: Date.now(), task: task.id, kind: due.kind, to: task.ownerEmail };
      sent++;
    } catch (error) {
      failed++;
      console.error("Reminder failed", task.id, error?.message);
    }
  }
  for (const call of desk.calls || []) {
    const due = dueCallReminder(call, now);
    if (!due || log[due.key]) continue;
    try {
      await sendCallMail(due.kind, call, siteUrl());
      log[due.key] = { at: Date.now(), call: call.id, kind: due.kind, to: call.ownerEmail };
      sent++;
    } catch (error) {
      failed++;
      console.error("Call reminder failed", call.id, error?.message);
    }
  }
  await writeLog(log);
  await writeKey("cron-status", { at: now, sent, failed });
  return new Response(`Sent ${sent}, failed ${failed}.`);
};

export const config = { schedule: "*/15 * * * *" };
