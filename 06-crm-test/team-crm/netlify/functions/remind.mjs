import { allowed, gateResponse, mailReady, readDesk, readLog, sendCallMail, sendTaskMail, siteUrl, writeLog } from "../lib/desk.mjs";

export default async (req) => {
  const gate = allowed(req);
  if (gate !== "ok") return gateResponse(gate);
  if (req.method !== "POST") return Response.json({ error: "Use POST." }, { status: 405 });
  if (!mailReady()) return Response.json({ error: "Email is not configured on this site yet." }, { status: 503 });

  let body = {};
  try {
    body = await req.json();
  } catch {
    return Response.json({ error: "Send the task id as JSON." }, { status: 400 });
  }
  const desk = await readDesk();
  if (body.callId) {
    const call = (desk.calls || []).find((item) => item.id === body.callId);
    if (!call) return Response.json({ error: "That follow-up no longer exists." }, { status: 404 });
    if (!call.ownerEmail) return Response.json({ error: "Add the owner's email on this follow-up first." }, { status: 400 });
    try {
      await sendCallMail("manual", call, siteUrl());
    } catch (error) {
      console.error("Call reminder failed", error?.message);
      return Response.json({ error: "The email could not be sent. Try again in a moment." }, { status: 502 });
    }
    const log = await readLog();
    const at = Date.now();
    log[`callmanual:${call.id}:${at}`] = { at, call: call.id, kind: "manual", to: call.ownerEmail };
    await writeLog(log);
    return Response.json({ sent: true, to: call.ownerEmail, at });
  }
  const task = desk.tasks.find((item) => item.id === body.taskId);
  if (!task) return Response.json({ error: "That task no longer exists." }, { status: 404 });
  if (!task.ownerEmail) return Response.json({ error: "Add the owner's email to this task first." }, { status: 400 });

  try {
    await sendTaskMail("manual", task, siteUrl());
  } catch (error) {
    console.error("Manual reminder failed", error?.message);
    return Response.json({ error: "The email could not be sent. Try again in a moment." }, { status: 502 });
  }
  const log = await readLog();
  const at = Date.now();
  log[`manual:${task.id}:${at}`] = { at, task: task.id, kind: "manual", to: task.ownerEmail };
  await writeLog(log);
  return Response.json({ sent: true, to: task.ownerEmail, at });
};

export const config = { path: "/api/remind" };
