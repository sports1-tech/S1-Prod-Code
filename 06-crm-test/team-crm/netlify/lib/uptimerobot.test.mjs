import test from "node:test";
import assert from "node:assert/strict";
import { uptimeConfig } from "./uptimerobot.mjs";

test("uptimeConfig fails closed without API key", () => {
  const prev = process.env.UPTIMEROBOT_API_KEY;
  delete process.env.UPTIMEROBOT_API_KEY;
  const cfg = uptimeConfig();
  assert.equal(cfg.ok, false);
  assert.match(cfg.error, /UPTIMEROBOT_API_KEY/);
  if (prev != null) process.env.UPTIMEROBOT_API_KEY = prev;
});

test("uptimeConfig accepts key", () => {
  const prev = process.env.UPTIMEROBOT_API_KEY;
  process.env.UPTIMEROBOT_API_KEY = "u-test-key";
  const cfg = uptimeConfig();
  assert.equal(cfg.ok, true);
  assert.equal(cfg.apiKey, "u-test-key");
  if (prev == null) delete process.env.UPTIMEROBOT_API_KEY;
  else process.env.UPTIMEROBOT_API_KEY = prev;
});
