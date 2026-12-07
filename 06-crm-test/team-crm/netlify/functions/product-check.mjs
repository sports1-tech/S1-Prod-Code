import { askTodoBuild, readDesk, readLog, writeDesk, writeKey, writeLog } from "../lib/desk.mjs";

/// 01:30 and 11:30 UTC = 7:00 and 17:00 IST.
export default async () => {
  const now = Date.now();
  const desk = await readDesk();
  const result = askTodoBuild(desk, now);
  const log = await readLog();
  const already = Boolean(log[result.key]);
  if (!already) {
    await writeDesk(desk);
    log[result.key] = { at: now, kind: "product-check", slot: result.slot, waiting: result.waiting };
    await writeLog(log);
  }
  await writeKey("product-check", {
    at: already ? log[result.key].at : now,
    slot: result.slot,
    date: result.date,
    waiting: result.waiting,
    skipped: already,
  });
  return new Response(
    already
      ? `Already checked ${result.slot} ${result.date}.`
      : `Asked for a Yes on ${result.waiting} to-do item(s).`,
  );
};

export const config = { schedule: "30 1,11 * * *" };
