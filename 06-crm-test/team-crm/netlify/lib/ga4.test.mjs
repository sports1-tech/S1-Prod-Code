import { resolveRange, analyticsConfig } from "./ga4.mjs";

function assert(cond, msg) {
  if (!cond) throw new Error(msg);
}

const last7 = resolveRange(new URLSearchParams("range=last7"));
assert(last7.label === "Last 7 days", "default label");
assert(last7.timezone === "Asia/Kolkata", "timezone");
assert(/^\d{4}-\d{2}-\d{2}$/.test(last7.start), "start ymd");
assert(/^\d{4}-\d{2}-\d{2}$/.test(last7.end), "end ymd");
assert(last7.compareEnd < last7.start, "compare ends before range");

const custom = resolveRange(new URLSearchParams("range=custom&start=2026-01-01&end=2026-01-07"));
assert(custom.start === "2026-01-01" && custom.end === "2026-01-07", "custom range");
assert(custom.compareStart === "2025-12-25" && custom.compareEnd === "2025-12-31", "custom compare");

let threw = false;
try {
  resolveRange(new URLSearchParams("range=custom&start=2026-02-01&end=2026-01-01"));
} catch {
  threw = true;
}
assert(threw, "rejects inverted custom range");

const cfg = analyticsConfig();
assert(cfg.ok === false, "missing credentials should not fake a connection");
assert(String(cfg.error || "").includes("GA4"), "setup error mentions GA4");

// Shape helpers used by Top Cities / Demographics / Device names payload mapping.
function labelCity(row) {
  const city = String(row.city || "").trim();
  if (!city || city === "(not set)" || city === "(not provided)") return null;
  return row.country ? `${city}, ${row.country}` : city;
}
assert(labelCity({ city: "Mumbai", country: "India" }) === "Mumbai, India", "city label");
assert(labelCity({ city: "(not set)", country: "India" }) === null, "skip unset city");

console.log("ga4.test.mjs: ok");
