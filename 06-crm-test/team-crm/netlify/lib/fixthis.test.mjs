import assert from "node:assert/strict";
import test from "node:test";
import { fixthisPage } from "../../public/fixthis.js";
import {
  clampInterval,
  isDue,
  markRunning,
  mergeScannedItem,
  openFixThisItems,
  runningSet,
  subjectIsFixThis,
  WORKED_MAIL_IDS,
} from "./fixthis.mjs";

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

test("running mail keeps the time it entered the automation", () => {
  const now = Date.parse("2026-12-07T22:10:00Z");
  const once = markRunning(["<Mail@gmail.com>"], "<mail@gmail.com>", now);
  assert.deepEqual(once, [{ id: "<mail@gmail.com>", startedAt: now }]);
  const twice = markRunning(once, "<mail@gmail.com>", now + 60_000);
  assert.equal(twice[0].startedAt, now);
  assert.equal(runningSet(twice).has("<mail@gmail.com>"), true);
});

test("a mailbox refresh keeps the automation start time and any saved body", () => {
  const previous = { id: "<id>", subject: "Fix This", startedAt: 100, body: "saved letter" };
  const next = { id: "<id>", subject: "Fix This", snippet: "new", foundAt: 999 };
  const merged = mergeScannedItem(previous, next);
  assert.equal(merged.startedAt, 100);
  assert.equal(merged.body, "saved letter");
  assert.equal(merged.snippet, "new");
  assert.equal(mergeScannedItem(null, { id: "x", snippet: "n" }, 50).startedAt, 50);
});

test("object running records still count as in progress", () => {
  const busy = { id: "<running@mail.gmail.com>", subject: "Fix this court" };
  const open = { id: "<new@mail.gmail.com>", subject: "Fix this scoring" };
  const picked = openFixThisItems([open, busy], [], [{ id: busy.id, startedAt: 5 }]);
  assert.deepEqual(picked.map((item) => item.id), [open.id]);
});

test("a running card shows when the mail entered the automation", () => {
  const startedAt = Date.parse("2026-12-07T22:10:00Z");
  const header = (title) => `<h1>${title}</h1>`;
  const running = fixthisPage(
    {
      fixthis: {
        enabled: true,
        intervalMinutes: 15,
        items: [],
        running: [
          {
            id: "<id>",
            subject: "Fix This",
            date: "Tue, 8 Dec 2026 02:45:21 +0530",
            imageCount: 0,
            snippet: "show that time",
            status: "running",
            startedAt,
          },
        ],
        done: [],
      },
    },
    { header },
  );
  assert.match(running, /Entered the automation/);
  assert.match(running, /8 Dec, 3:40 am/);
  const open = fixthisPage(
    {
      fixthis: {
        enabled: true,
        intervalMinutes: 15,
        items: [
          {
            id: "<id>",
            subject: "Fix This",
            date: "Tue, 8 Dec 2026 02:45:21 +0530",
            imageCount: 0,
            snippet: "still waiting",
            status: "open",
          },
        ],
        running: [],
        done: [],
      },
    },
    { header },
  );
  assert.equal(open.includes("Entered the automation"), false);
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
