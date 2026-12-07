import { runIfDue } from "../lib/fixthis.mjs";

/// Wakes every 5 minutes. The mailbox is read only when the CRM switch is on
/// and the chosen interval has passed.
export default async () => {
  const view = await runIfDue();
  const status = view.enabled ? `on/${view.intervalMinutes}m` : "off";
  return new Response(`Fix this watch ${status}`);
};

export const config = { schedule: "*/5 * * * *" };
