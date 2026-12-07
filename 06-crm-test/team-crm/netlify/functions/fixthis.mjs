import { allowed, gateResponse } from "../lib/desk.mjs";
import { readWatch, runCheck, saveControls } from "../lib/fixthis.mjs";

export default async (req) => {
  const gate = allowed(req);
  if (gate !== "ok") return gateResponse(gate);
  try {
    if (req.method === "GET") return Response.json(await readWatch());
    if (req.method === "POST") {
      const body = await req.json().catch(() => ({}));
      if (body.runNow) return Response.json(await runCheck());
      return Response.json(await saveControls(body));
    }
  } catch (error) {
    console.error(error);
    return Response.json({ error: "The Fix this check could not run." }, { status: 500 });
  }
  return Response.json({ error: "Use GET or POST." }, { status: 405 });
};

export const config = { path: "/api/fixthis" };
