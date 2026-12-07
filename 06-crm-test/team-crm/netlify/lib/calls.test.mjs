import assert from "node:assert/strict";
import test from "node:test";
import { clean, dueCallReminder } from "./desk.mjs";

const call = {
  id: "c1",
  name: "Ravi Shah",
  phone: "9876543210",
  org: "Shuttle Club",
  talkedBy: "Suraj Patel",
  owner: "Yash Dubal",
  ownerEmail: "yash@sports1.co.in",
  calledOn: "2026-11-01",
  nextCall: "2026-11-02",
  nextTime: "11:00",
  discussed: "Wants a November date.",
  notes: "Send court options.",
  status: "open",
  createdAt: 1,
  updatedAt: 1,
};

test("keeps calls when an older tab saves tasks without them", () => {
  const saved = clean({ tasks: [], expenses: [], product: [] }, { calls: [call] });
  assert.equal(saved.calls.length, 1);
  assert.equal(saved.calls[0].name, "Ravi Shah");
  assert.equal(saved.calls[0].talkedBy, "Suraj Patel");
  assert.equal(saved.calls[0].ownerEmail, "yash@sports1.co.in");
});

test("keeps only Yash, Suraj, or Benjim as the person who talked", () => {
  const saved = clean({ calls: [{ ...call, id: "c2", talkedBy: "suraj" }, { ...call, id: "c3", talkedBy: "a stranger" }] });
  assert.equal(saved.calls[0].talkedBy, "Suraj Patel");
  assert.equal(saved.calls[1].talkedBy, "");
});

test("emails on the follow-up morning and once a day after that", () => {
  const morning = Date.parse("2026-11-02T09:30:00+05:30");
  const night = Date.parse("2026-11-02T06:00:00+05:30");
  const late = Date.parse("2026-11-04T10:00:00+05:30");
  assert.equal(dueCallReminder(call, night), null);
  assert.deepEqual(dueCallReminder(call, morning), {
    kind: "due",
    key: "calldue:c1:2026-11-02",
  });
  assert.equal(dueCallReminder(call, late).kind, "overdue");
  assert.equal(dueCallReminder({ ...call, status: "won" }, morning), null);
  assert.equal(dueCallReminder({ ...call, nextCall: "2026-11-05" }, morning), null);
});
