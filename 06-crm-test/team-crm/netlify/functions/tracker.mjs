import { allowed, gateResponse } from "../lib/desk.mjs";
import { buildTracker } from "../lib/tracker.mjs";

export default async (req) => {
  const gate = allowed(req);
  if (gate !== "ok") return gateResponse(gate);

  if (req.method !== "GET") {
    return Response.json({ error: "Use GET." }, { status: 405 });
  }

  try {
    const url = new URL(req.url);
    const data = await buildTracker({
      tid: (url.searchParams.get("tid") || "").trim().slice(0, 128),
      force: url.searchParams.get("refresh") === "1",
    });
    return Response.json(data);
  } catch (error) {
    console.error("tracker", error);
    const status = error.status && error.status >= 400 && error.status < 600 ? error.status : 500;
    return Response.json(
      {
        configured: status !== 503,
        error: error.message || "Tournament tracker request failed.",
        refreshedAt: Date.now(),
      },
      { status },
    );
  }
};

export const config = { path: "/api/tracker" };
