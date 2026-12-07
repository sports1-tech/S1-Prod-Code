import { allowed, gateResponse } from "../lib/desk.mjs";
import { buildOverview, buildRealtime } from "../lib/ga4.mjs";

export default async (req) => {
  const gate = allowed(req);
  if (gate !== "ok") return gateResponse(gate);

  if (req.method !== "GET") {
    return Response.json({ error: "Use GET." }, { status: 405 });
  }

  try {
    const url = new URL(req.url);
    const mode = (url.searchParams.get("mode") || "overview").trim();

    if (mode === "realtime") {
      const data = await buildRealtime();
      return Response.json(data);
    }

    const data = await buildOverview(url.searchParams);
    return Response.json(data);
  } catch (error) {
    console.error("analytics", error);
    const status = error.status && error.status >= 400 && error.status < 600 ? error.status : 500;
    return Response.json(
      {
        configured: status !== 500,
        error: error.message || "Analytics request failed.",
        detail: error.detail || undefined,
        refreshedAt: Date.now(),
      },
      { status },
    );
  }
};

export const config = { path: "/api/analytics" };
