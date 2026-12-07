import { allowed, gateResponse } from "../lib/desk.mjs";
import { buildUptimeOverview } from "../lib/uptimerobot.mjs";

export default async (req) => {
  const gate = allowed(req);
  if (gate !== "ok") return gateResponse(gate);

  if (req.method !== "GET") {
    return Response.json({ error: "Use GET." }, { status: 405 });
  }

  try {
    const url = new URL(req.url);
    const force = url.searchParams.get("refresh") === "1";
    const data = await buildUptimeOverview({ force });
    return Response.json(data);
  } catch (error) {
    console.error("uptime", error);
    const status =
      error.status && error.status >= 400 && error.status < 600 ? error.status : 500;
    return Response.json(
      {
        configured: status !== 500,
        error: error.message || "Uptime request failed.",
        detail: error.detail || undefined,
        refreshedAt: Date.now(),
      },
      { status },
    );
  }
};

export const config = { path: "/api/uptime" };
