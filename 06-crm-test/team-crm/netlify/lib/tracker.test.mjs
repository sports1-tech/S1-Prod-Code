import assert from "node:assert/strict";
import { buildRows, splitName, toWhatsAppNumber } from "./tracker.mjs";

assert.deepEqual(splitName("  Arnav  Nitin Kumar "), { first: "Arnav", last: "Nitin Kumar" });
assert.deepEqual(splitName("Sandhya"), { first: "Sandhya", last: "" });
assert.equal(toWhatsAppNumber("+91 90762 76937"), "919076276937");
assert.equal(toWhatsAppNumber("12345"), null);

const now = Date.parse("2026-10-11T12:00:00Z");
const base = {
  tournament: { name: "Cup", isFriendly: false },
  tid: "T1",
  matches: [],
  waRetry: {},
  accountEmails: {},
  now,
};
const reg = (extra) => ({
  tournamentId: "T1",
  userId: "u1",
  playerName: "Asha Rao",
  category: "mensSingles",
  paymentStatus: "paid",
  registeredAt: "2026-10-11T10:00:00.000",
  kyc: { name: "Asha Rao", email: "asha@x.in", phone: "9000000001", whatsappUpdates: true },
  ...extra,
});

// Everything delivered → 100%.
{
  const at = now - 60 * 60 * 1000;
  const out = buildRows({
    ...base,
    registrations: { r1: reg() },
    mailLog: { reg_r1: { at }, wa_reg_r1: { at, status: "sent", sent: 1 }, wa_draws_T1: { at: now - 1000, status: "sent", sent: 1 } },
    logs: [],
  });
  assert.equal(out.rows[0].email_.status, "sent");
  assert.equal(out.rows[0].wa.welcome.status, "sent");
  assert.equal(out.rows[0].wa.draws.status, "sent");
  assert.equal(out.waFailed, 0);
  assert.equal(out.waSent, 2);
}

// Meta rejected the welcome for this phone, email bounced → failures counted.
{
  const at = now - 60 * 60 * 1000;
  const out = buildRows({
    ...base,
    registrations: { r1: reg() },
    mailLog: { reg_r1: { at } },
    logs: [
      { message: "WhatsApp template send failed", key: "wa_reg_r1", phoneSuffix: "0001", at },
      { message: "Email send failed", to: "asha@x.in", at: at + 2000 },
    ],
  });
  assert.equal(out.rows[0].email_.status, "failed");
  assert.equal(out.rows[0].wa.welcome.status, "failed");
  assert.equal(out.waFailed, 1);
}

// Confirmed long ago but nothing was ever logged → failed, not silently fine.
{
  const out = buildRows({ ...base, registrations: { r1: reg() }, mailLog: {}, logs: [] });
  assert.equal(out.rows[0].email_.status, "failed");
  assert.equal(out.rows[0].wa.welcome.status, "failed");
}

// Opted out, pending payment, and a partner sharing the player's number.
{
  const out = buildRows({
    ...base,
    registrations: {
      r1: reg({ kyc: { name: "Asha Rao", email: "asha@x.in", phone: "9000000001", whatsappUpdates: false } }),
      r2: reg({ paymentStatus: "pending" }),
      r3: reg({ partnerName: "Bo Lee", partnerPhone: "9000000001" }),
    },
    mailLog: { reg_r3: { at: now - 1000 }, wa_reg_r3: { at: now - 1000, status: "sent", sent: 1 } },
    logs: [],
  });
  const byId = Object.fromEntries(out.rows.map((r) => [r.id, r]));
  assert.equal(byId["r1:Player"].wa.welcome.status, "skipped");
  assert.equal(byId["r2:Player"].email_.status, "na");
  assert.equal(byId["r3:Player"].wa.welcome.status, "sent");
  assert.equal(byId["r3:Partner"].wa.welcome.status, "na");
}

console.log("tracker tests passed");
