import { allowed, gateResponse, readKey, writeKey } from "../lib/desk.mjs";

const CACHE_KEY = "meta-campaign";
const CACHE_MS = 5 * 60 * 1000;
const UTILITY_INR = 0.115;

function waConfig() {
  const token = (process.env.WHATSAPP_TOKEN || "").trim();
  const wabaId = (process.env.WHATSAPP_BUSINESS_ACCOUNT_ID || "").trim();
  const phoneNumberId = (process.env.WHATSAPP_PHONE_NUMBER_ID || "").trim();
  const version = (process.env.WHATSAPP_GRAPH_VERSION || "v22.0").trim();
  if (!token || !wabaId) return null;
  return { token, wabaId, phoneNumberId, version };
}

async function graph(config, path) {
  const url = `https://graph.facebook.com/${config.version}/${path}`;
  const res = await fetch(url, {
    headers: { Authorization: `Bearer ${config.token}` },
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const message = data?.error?.message || `Meta API ${res.status}`;
    const err = new Error(message);
    err.status = res.status;
    err.detail = data?.error || data;
    throw err;
  }
  return data;
}

function statusBucket(status) {
  const s = String(status || "").toUpperCase();
  if (s === "APPROVED" || s === "ACTIVE") return "approved";
  if (s === "PENDING" || s === "IN_APPEAL" || s === "PENDING_DELETION") return "pending";
  if (s === "REJECTED" || s === "DISABLED" || s === "FLAGGED") return "rejected";
  if (s === "PAUSED" || s === "LIMIT_EXCEEDED") return "failed";
  return "other";
}

function flattenPoints(payload) {
  const rows = [];
  const blocks = payload?.data || (payload?.data_points ? [payload] : []);
  for (const block of blocks) {
    for (const point of block.data_points || []) rows.push(point);
  }
  if (Array.isArray(payload?.data_points)) rows.push(...payload.data_points);
  return rows;
}

function dayLabel(unix) {
  return new Intl.DateTimeFormat("en-IN", {
    timeZone: "Asia/Kolkata",
    day: "numeric",
    month: "short",
  }).format(new Date(unix * 1000));
}

async function fetchMetaCampaign() {
  const config = waConfig();
  if (!config) {
    return {
      configured: false,
      error: "WhatsApp / Meta is not configured on this CRM site yet.",
      refreshedAt: Date.now(),
    };
  }

  const end = Math.floor(Date.now() / 1000);
  const start30 = end - 30 * 86400;
  const start7 = end - 7 * 86400;
  // Calendar month start in IST (UTC+05:30), matching CRM "this month" expenses.
  const istNow = new Date(Date.now() + 5.5 * 3600 * 1000);
  const monthStartUtcMs =
    Date.UTC(istNow.getUTCFullYear(), istNow.getUTCMonth(), 1) - 5.5 * 3600 * 1000;
  const startMonth = Math.floor(monthStartUtcMs / 1000);

  const [
    waba,
    phonesRes,
    templatesRes,
    analytics30,
    analytics7,
    analyticsMonth,
    pricing30,
    pricing7,
    pricingMonth,
  ] = await Promise.all([
    graph(
      config,
      `${config.wabaId}?fields=id,name,currency,account_review_status,business_verification_status,ownership_type,health_status`,
    ),
    graph(
      config,
      `${config.wabaId}/phone_numbers?fields=id,display_phone_number,verified_name,quality_rating,messaging_limit_tier,status,account_mode,code_verification_status,name_status`,
    ),
    graph(
      config,
      `${config.wabaId}/message_templates?fields=name,status,category,language,rejected_reason,last_updated_time,quality_score,components&limit=100`,
    ),
    graph(
      config,
      `${config.wabaId}?fields=analytics.start(${start30}).end(${end}).granularity(DAY)`,
    ).catch((e) => ({ error: e.message })),
    graph(
      config,
      `${config.wabaId}?fields=analytics.start(${start7}).end(${end}).granularity(DAY)`,
    ).catch((e) => ({ error: e.message })),
    graph(
      config,
      `${config.wabaId}?fields=analytics.start(${startMonth}).end(${end}).granularity(DAY)`,
    ).catch((e) => ({ error: e.message })),
    graph(
      config,
      `${config.wabaId}?fields=pricing_analytics.start(${start30}).end(${end}).granularity(DAILY).dimensions(["PRICING_CATEGORY","PRICING_TYPE"])`,
    ).catch((e) => ({ error: e.message })),
    graph(
      config,
      `${config.wabaId}?fields=pricing_analytics.start(${start7}).end(${end}).granularity(DAILY).dimensions(["PRICING_CATEGORY","PRICING_TYPE"])`,
    ).catch((e) => ({ error: e.message })),
    graph(
      config,
      `${config.wabaId}?fields=pricing_analytics.start(${startMonth}).end(${end}).granularity(DAILY).dimensions(["PRICING_CATEGORY","PRICING_TYPE"])`,
    ).catch((e) => ({ error: e.message })),
  ]);

  const phones = phonesRes?.data || [];
  const templates = (templatesRes?.data || []).map((t) => {
    const components = Array.isArray(t.components) ? t.components : [];
    const body = components.find((c) => String(c.type || "").toUpperCase() === "BODY");
    const header = components.find((c) => String(c.type || "").toUpperCase() === "HEADER");
    const buttons = components.find((c) => String(c.type || "").toUpperCase() === "BUTTONS");
    const bodyText = String(body?.text || "").trim();
    const headerText =
      header?.format === "TEXT" ? String(header.text || "").trim() : "";
    const buttonLabels = (buttons?.buttons || [])
      .map((b) => b.text || b.type || "")
      .filter(Boolean)
      .join(" · ");
    const preview = [headerText, bodyText].filter(Boolean).join("\n").trim();
    return {
      id: t.id || `${t.name}-${t.language}`,
      name: t.name || "",
      status: t.status || "",
      bucket: statusBucket(t.status),
      category: t.category || "",
      language: t.language || "",
      rejectedReason: t.rejected_reason || "",
      updatedAt: t.last_updated_time || "",
      quality: t.quality_score?.score || t.quality_score || "",
      body: bodyText,
      preview,
      buttons: buttonLabels,
    };
  });

  const counts = { approved: 0, pending: 0, rejected: 0, failed: 0, other: 0 };
  for (const t of templates) counts[t.bucket] = (counts[t.bucket] || 0) + 1;

  const points30 = flattenPoints(analytics30?.analytics);
  const points7 = flattenPoints(analytics7?.analytics);
  const pointsMonth = flattenPoints(analyticsMonth?.analytics);
  const sumMsgs = (points) => {
    const acc = { sent: 0, delivered: 0, failed: 0 };
    for (const p of points) {
      const delivered = Number(p.delivered) || 0;
      const rawSent = Number(p.sent) || 0;
      // Meta sometimes exposes an explicit failed count; otherwise infer.
      const failed = Math.max(
        0,
        Number(p.failed) || Number(p.undelivered) || rawSent - delivered,
      );
      // Sent KPI = delivered + failed (all attempts Meta reported).
      const sent = Math.max(rawSent, delivered + failed);
      acc.delivered += delivered;
      acc.failed += failed;
      acc.sent += sent;
    }
    return acc;
  };
  const msg30 = sumMsgs(points30);
  const msg7 = sumMsgs(points7);
  const msgMonth = sumMsgs(pointsMonth);

  const pricePoints30 = flattenPoints(pricing30?.pricing_analytics);
  const pricePoints7 = flattenPoints(pricing7?.pricing_analytics);
  const pricePointsMonth = flattenPoints(pricingMonth?.pricing_analytics);
  const sumCost = (points) => {
    const byCat = {};
    let cost = 0;
    let volume = 0;
    for (const p of points) {
      const cat = p.pricing_category || "UNKNOWN";
      const c = Number(p.cost) || 0;
      const v = Number(p.volume) || 0;
      cost += c;
      volume += v;
      byCat[cat] = byCat[cat] || { volume: 0, cost: 0 };
      byCat[cat].volume += v;
      byCat[cat].cost += c;
    }
    return { cost: Number(cost.toFixed(4)), volume, byCategory: byCat };
  };
  const spend30 = sumCost(pricePoints30);
  const spend7 = sumCost(pricePoints7);
  const spendMonth = sumCost(pricePointsMonth);

  // Fallback estimate if pricing analytics empty but messages exist
  if (!spend30.cost && msg30.delivered) {
    spend30.cost = Number((msg30.delivered * UTILITY_INR).toFixed(4));
    spend30.estimated = true;
  }
  if (!spend7.cost && msg7.delivered) {
    spend7.cost = Number((msg7.delivered * UTILITY_INR).toFixed(4));
    spend7.estimated = true;
  }
  if (!spendMonth.cost && msgMonth.delivered) {
    spendMonth.cost = Number((msgMonth.delivered * UTILITY_INR).toFixed(4));
    spendMonth.estimated = true;
  }

  const daily = points30
    .map((p) => {
      const delivered = Number(p.delivered) || 0;
      const rawSent = Number(p.sent) || 0;
      const failed = Math.max(
        0,
        Number(p.failed) || Number(p.undelivered) || rawSent - delivered,
      );
      return {
        day: dayLabel(p.start),
        start: p.start,
        delivered,
        failed,
        sent: Math.max(rawSent, delivered + failed),
      };
    })
    .sort((a, b) => a.start - b.start);

  const smtpReady = Boolean(
    process.env.SMTP_HOST && process.env.SMTP_USER && process.env.SMTP_PASS,
  );

  return {
    configured: true,
    refreshedAt: Date.now(),
    currency: waba.currency || "INR",
    account: {
      id: waba.id,
      name: waba.name || "Sports1",
      review: waba.account_review_status || "",
      verification: waba.business_verification_status || "",
      ownership: waba.ownership_type || "",
      canSend: waba.health_status?.can_send_message || "",
      healthNotes: (waba.health_status?.entities || [])
        .flatMap((e) => e.additional_info || [])
        .filter(Boolean),
    },
    phones: phones.map((p) => ({
      id: p.id,
      display: p.display_phone_number || "",
      name: p.verified_name || "",
      status: p.status || "",
      quality: p.quality_rating || "",
      tier: p.messaging_limit_tier || "",
      mode: p.account_mode || "",
      verified: p.code_verification_status || "",
    })),
    templates: {
      counts,
      items: templates.sort((a, b) => a.name.localeCompare(b.name)),
    },
    messages: {
      last7: msg7,
      last30: msg30,
      thisMonth: msgMonth,
      daily,
    },
    spend: {
      last7: spend7,
      last30: spend30,
      thisMonth: spendMonth,
      utilityRateInr: UTILITY_INR,
      note: "WhatsApp costs from Meta pricing_analytics (delivered template messages). Email via Gmail SMTP is ₹0.",
    },
    email: {
      channel: "Gmail SMTP (Firebase + CRM reminders)",
      spendInr: 0,
      spend7Inr: 0,
      spend30Inr: 0,
      smtpReady,
      note: "Tournament + CRM emails use Gmail. No per-message Meta/Gmail fee at current volume.",
    },
  };
}

export default async (req) => {
  const gate = allowed(req);
  if (gate !== "ok") return gateResponse(gate);

  try {
    if (req.method !== "GET") {
      return Response.json({ error: "Use GET." }, { status: 405 });
    }
    const url = new URL(req.url);
    const force = url.searchParams.get("refresh") === "1";
    if (!force) {
      const cached = await readKey(CACHE_KEY, null);
      if (cached?.refreshedAt && Date.now() - cached.refreshedAt < CACHE_MS) {
        return Response.json({ ...cached, cached: true });
      }
    }
    const fresh = await fetchMetaCampaign();
    await writeKey(CACHE_KEY, fresh).catch(() => {});
    return Response.json({ ...fresh, cached: false });
  } catch (error) {
    console.error(error);
    return Response.json(
      {
        configured: Boolean(waConfig()),
        error: error.message || "Could not load Meta campaign data.",
        refreshedAt: Date.now(),
      },
      { status: error.status && error.status < 500 ? 200 : 500 },
    );
  }
};

export const config = { path: "/api/meta" };
