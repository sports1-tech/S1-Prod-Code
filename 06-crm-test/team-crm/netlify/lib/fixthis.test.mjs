import assert from "node:assert/strict";
import test from "node:test";
import { clampInterval, isDue, openFixThisItems, subjectIsFixThis, WORKED_MAIL_IDS } from "./fixthis.mjs";

test("only subjects that start with Fix this match", () => {
  assert.equal(subjectIsFixThis("Fix this back button"), true);
  assert.equal(subjectIsFixThis("  FIX THIS layout"), true);
  assert.equal(subjectIsFixThis("Please fix this later"), false);
});

test("interval stays on the CRM choices", () => {
  assert.equal(clampInterval(30), 30);
  assert.equal(clampInterval(15), 15);
  assert.equal(clampInterval(7), 30);
});

test("a re-check leaves out mail that is already worked on", () => {
  const worked = { id: WORKED_MAIL_IDS[0], subject: "Fix this player management" };
  const open = { id: "<new-fix-this@mail.gmail.com>", subject: "Fix this scoring" };
  const checked = { id: "<checked-later@mail.gmail.com>", subject: "Fix this court" };
  const notice = { id: "<notice@mail.gmail.com>", subject: "Fix this mail arrived (2)" };
  const notice2 = { id: "<notice2@mail.gmail.com>", subject: "Sports1 mailbox notice (1)" };
  const busy = { id: "<running@mail.gmail.com>", subject: "Fix this court" };
  const picked = openFixThisItems([worked, open, checked, notice, notice2, busy], [checked.id], [busy.id]);
  assert.deepEqual(picked.map((item) => item.id), [open.id]);
  assert.deepEqual(
    openFixThisItems([worked], []).map((item) => item.id),
    [],
  );
});

test("an off switch never checks, an on switch waits out the interval", () => {
  const now = Date.parse("2026-12-07T02:00:00+05:30");
  assert.equal(isDue({ enabled: false, intervalMinutes: 30, lastRunAt: 0 }, now), false);
  assert.equal(isDue({ enabled: true, intervalMinutes: 30, lastRunAt: 0 }, now), true);
  assert.equal(
    isDue({ enabled: true, intervalMinutes: 30, lastRunAt: now - 10 * 60 * 1000 }, now),
    false,
  );
  assert.equal(
    isDue({ enabled: true, intervalMinutes: 30, lastRunAt: now - 31 * 60 * 1000 }, now),
    true,
  );
});
