import { readKey, writeKey } from "./desk.mjs";

const CACHE_MS = 60 * 1000;
const STATUS = {
  0: { key: "paused", label: "Paused", tone: "muted" },
  1: { key: "pending", label: "Not checked yet", tone: "warn" },
  2: { key: "up", label: "Up", tone: "up" },
  8: { key: "seems_down", label: "Seems down", tone: "down" },
  9: { key: "down", label: "Down", tone: "down" },
};

export function uptimeConfig() {
  const apiKey = String(process.env.UPTIMEROBOT_API_KEY || "").trim();
  if (!apiKey) {
    return {
      ok: false,
      error:
        "UptimeRobot is not configured. Set UPTIMEROBOT_API_KEY on the Netlify site (My Settings → API on uptimerobot.com).",
    };
  }
  return { ok: true, apiKey };
}

function num(value) {
  const n = Number(value);
  return Number.isFinite(n) ? n : 0;
}

function parseRatios(raw) {
  const parts = String(raw || "")
    .split("-")
    .map((p) => Number(p))
    .filter((n) => Number.isFinite(n));
  return {
    day: parts[0] ?? null,
    week: parts[1] ?? null,
    month: parts[2] ?? null,
    year: parts[3] ?? null,
  };
}

function formatDuration(seconds) {
  const s = Math.max(0, Math.round(Number(seconds) || 0));
  if (s < 60) return `${s}s`;
  if (s < 3600) return `${Math.floor(s / 60)}m`;
  if (s < 86400) {
    const h = Math.floor(s / 3600);
    const m = Math.floor((s % 3600) / 60);
    return m ? `${h}h ${m}m` : `${h}h`;
  }
  const d = Math.floor(s / 86400);
  const h = Math.floor((s % 86400) / 3600);
  return h ? `${d}d ${h}h` : `${d}d`;
}

async function fetchMonitorsV2(apiKey) {
  const body = new URLSearchParams({
    api_key: apiKey,
    format: "json",
    logs: "1",
    log_limit: "10",
    response_times: "1",
    response_times_limit: "48",
    custom_uptime_ratios: "1-7-30-365",
  });
  const res = await fetch("https://api.uptimerobot.com/v2/getMonitors", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body,
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok || data.stat !== "ok") {
    const message =
      data?.error?.message || data?.error?.message_long || `UptimeRobot API ${res.status}`;
    const err = new Error(message);
    err.status = res.status >= 400 ? res.status : 502;
    err.detail = data?.error || data;
    throw err;
  }
  return data.monitors || [];
}

function mapMonitor(raw) {
  const statusCode = Number(raw.status);
  const status = STATUS[statusCode] || {
    key: "unknown",
    label: `Status ${statusCode}`,
    tone: "muted",
  };
  const uptime = parseRatios(raw.custom_uptime_ratio);
  const responseTimes = (raw.response_times || [])
    .map((row) => ({
      at: Number(row.datetime) * 1000,
      ms: num(row.value),
    }))
    .filter((row) => row.at > 0)
    .sort((a, b) => a.at - b.at);

  const logs = (raw.logs || []).map((log) => {
    const code = Number(log.type);
    // log types: 1 down, 2 up, 98 started, 99 paused
    let kind = "info";
    let label = "Event";
    if (code === 1) {
      kind = "down";
      label = "Went down";
    } else if (code === 2) {
      kind = "up";
      label = "Came back up";
    } else if (code === 98) {
      kind = "info";
      label = "Monitoring started";
    } else if (code === 99) {
      kind = "muted";
      label = "Paused";
    }
    return {
      kind,
      label,
      at: Number(log.datetime) * 1000,
      durationSec: num(log.duration),
      durationLabel: formatDuration(log.duration),
      reason: String(log.reason?.detail || log.reason?.code || "").trim(),
    };
  });

  return {
    id: String(raw.id),
    name: String(raw.friendly_name || "Monitor").trim() || "Monitor",
    url: String(raw.url || "").trim(),
    type: Number(raw.type) === 1 ? "HTTP" : String(raw.type),
    intervalSec: num(raw.interval) || 300,
    status,
    statusCode,
    averageResponseMs: num(raw.average_response_time),
    uptime,
    responseTimes,
    sparkline: responseTimes.map((r) => r.ms),
    logs,
    createAt: Number(raw.create_datetime) * 1000 || null,
  };
}

export async function buildUptimeOverview({ force = false } = {}) {
  const config = uptimeConfig();
  if (!config.ok) {
    return {
      configured: false,
      error: config.error,
      refreshedAt: Date.now(),
    };
  }

  const cacheKey = "uptimerobot-overview-v1";
  if (!force) {
    const cached = await readKey(cacheKey);
    if (cached?.at && Date.now() - cached.at < CACHE_MS && cached.payload) {
      return { ...cached.payload, cached: true };
    }
  }

  const rawMonitors = await fetchMonitorsV2(config.apiKey);
  const monitors = rawMonitors.map(mapMonitor);
  const upCount = monitors.filter((m) => m.status.key === "up").length;
  const downCount = monitors.filter(
    (m) => m.status.key === "down" || m.status.key === "seems_down",
  ).length;
  const pausedCount = monitors.filter((m) => m.status.key === "paused").length;

  const avgMs =
    monitors.length === 0
      ? null
      : Math.round(
          monitors.reduce((sum, m) => sum + (m.averageResponseMs || 0), 0) /
            monitors.length,
        );

  const weekUptime =
    monitors.length === 0
      ? null
      : Math.round(
          (monitors.reduce((sum, m) => sum + (m.uptime.week ?? 100), 0) /
            monitors.length) *
            1000,
        ) / 1000;

  const payload = {
    configured: true,
    refreshedAt: Date.now(),
    summary: {
      monitors: monitors.length,
      up: upCount,
      down: downCount,
      paused: pausedCount,
      allUp: monitors.length > 0 && downCount === 0 && upCount === monitors.length,
      averageResponseMs: avgMs,
      weekUptime,
      healthUrl: "https://sports1.co.in/health.json",
      siteUrl: "https://sports1.co.in",
    },
    monitors,
  };

  await writeKey(cacheKey, { at: Date.now(), payload });
  return { ...payload, cached: false };
}
