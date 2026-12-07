const logger = require('firebase-functions/logger');
const {
  categoryLabel,
  teamMemberNames,
  registrationNames,
} = require('./mail');

/// Only these Sports1 URL-button templates are kept on Meta / used in prod.
const TEMPLATES = {
  registrationWelcome: 'sports1_registration_welcome',
  drawsLive: 'sports1_draws_live',
  matchdayTomorrow: 'sports1_matchday_tomorrow',
  scheduleAlert: 'sports1_schedule_alert_v2',
  scheduleChange: 'sports1_schedule_change',
  matchUrgent30min: 'sports1_match_urgent_30min',
  withdrawalRefundApproved: 'sports1_withdrawal_refund_ok',
  withdrawalRefundRejected: 'sports1_withdrawal_refund_no',
  eCertificateReady: 'sports1_ecertificate_ready',
};

const KEEP_TEMPLATE_NAMES = new Set(Object.values(TEMPLATES));

function waConfig() {
  const token = (process.env.WHATSAPP_TOKEN || '').trim();
  const phoneNumberId = (process.env.WHATSAPP_PHONE_NUMBER_ID || '').trim();
  if (!token || !phoneNumberId) return null;
  return {
    token,
    phoneNumberId,
    version: (process.env.WHATSAPP_GRAPH_VERSION || 'v22.0').trim(),
  };
}

/// Indian mobiles become 91XXXXXXXXXX. Anything else is skipped.
function toWhatsAppNumber(raw) {
  let digits = String(raw ?? '').replace(/\D/g, '');
  if (digits.startsWith('00')) digits = digits.slice(2);
  if (digits.length === 11 && digits.startsWith('0')) digits = digits.slice(1);
  if (digits.length === 10) digits = `91${digits}`;
  if (digits.length === 12 && digits.startsWith('91')) return digits;
  return null;
}

/// Template variables cannot be empty or contain line breaks.
function sanitizeParam(value) {
  const text = String(value ?? '')
    .replace(/[\r\n\t]+/g, ' ')
    .replace(/ {5,}/g, '    ')
    .trim();
  return (text || '—').slice(0, 200);
}

function templateBody(name, parameters) {
  return {
    messaging_product: 'whatsapp',
    recipient_type: 'individual',
    type: 'template',
    template: {
      name,
      language: { code: 'en' },
      components: [{
        type: 'body',
        parameters: parameters.map((text) => ({ type: 'text', text: sanitizeParam(text) })),
      }],
    },
  };
}

function recipientsFrom(registrations) {
  const people = [];
  const seen = new Set();
  for (const reg of registrations || []) {
    if (reg?.kyc?.whatsappUpdates === false) continue;
    const rows = [
      [reg?.kyc?.phone, reg?.playerName || reg?.kyc?.name || 'Player'],
      [reg?.partnerPhone, reg?.partnerName || 'Player'],
    ];
    for (const [phone, name] of rows) {
      const to = toWhatsAppNumber(phone);
      if (!to || seen.has(to)) continue;
      seen.add(to);
      people.push({ phone: to, name: String(name || 'Player').trim() || 'Player', reg });
    }
  }
  return people;
}

function opponentFor(playerName, match) {
  const names = registrationNames({ playerName });
  const sideA = teamMemberNames(match?.teamA);
  const onA = names.some((n) => sideA.includes(n));
  const other = onA ? match?.teamB : match?.teamA;
  const label = String(other ?? '').trim();
  return label || 'your opponent';
}

function formatIstTime(iso) {
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) return '';
  return new Intl.DateTimeFormat('en-IN', {
    timeZone: 'Asia/Kolkata',
    hour: 'numeric',
    minute: '2-digit',
    hour12: true,
  }).format(date);
}

function isDecidedTeam(team) {
  const t = String(team ?? '').trim();
  return t.length > 0 && !/^(tbd|bye|winner|loser)\b/i.test(t) && !/^\?+$/.test(t);
}

/// Matches whose start is about 30 minutes away. A wide window plus a
/// once-only claim survives a missed scheduler run without sending twice.
function matchesDueForReminder(matches, nowMs) {
  const from = nowMs + 20 * 60 * 1000;
  const to = nowMs + 40 * 60 * 1000;
  return (matches || []).filter((match) => {
    if (match?.status !== 'upcoming') return false;
    if (!isDecidedTeam(match.teamA) || !isDecidedTeam(match.teamB)) return false;
    const start = new Date(match.startTime).getTime();
    return start >= from && start <= to;
  });
}

function matchReminderParams(person, match, tournament) {
  const court = String(match.court || '').trim();
  const when = formatIstTime(match.startTime);
  const place = [court, when ? `at ${when}` : ''].filter(Boolean).join(' ').trim() || 'the scheduled court';
  return [
    person.name,
    tournament?.location || tournament?.name || 'the venue',
    place,
    opponentFor(person.name, match),
    categoryLabel(match.category) || 'your category',
  ];
}

function updateParams(person, tournament, message) {
  return [person.name, tournament?.name || 'your tournament', message];
}

function groupInviteLink(tournament) {
  const link = String(tournament?.whatsappGroupUrl || '').trim();
  return /^https:\/\/chat\.whatsapp\.com\/[A-Za-z0-9]+/.test(link) ? link : '';
}

function registrationHasClosed(tournament, nowMs) {
  const raw = tournament?.registrationCloses || tournament?.start;
  const close = new Date(raw).getTime();
  return !Number.isNaN(close) && nowMs >= close;
}

function groupInviteParams(person, tournament, link) {
  return [person.name, tournament?.name || 'your tournament', link];
}

/// Body params for URL-button templates: player, tournament, venue.
/// Sports1 link is the template URL button (`tournament/<id>` or `live/<id>`).
/// {{1}} player  {{2}} tournament  {{3}} match  {{4}} previous slot  {{5}} new slot
function scheduleChangeParams(person, tournament, change) {
  return [
    person?.name || 'Player',
    tournament?.name || 'your tournament',
    change?.matchLabel || 'Your match',
    change?.was || 'Previous time',
    change?.now || 'Updated time',
  ];
}

function playerTournamentVenueParams(person, tournament) {
  return [
    person.name,
    tournament?.name || 'your tournament',
    tournament?.location || tournament?.name || 'the venue',
  ];
}

function tournamentUrlButtonPath(tid) {
  return `tournament/${encodeURIComponent(tid)}`;
}

function liveUrlButtonPath(tid) {
  return `live/${encodeURIComponent(tid)}`;
}

function profileUrlButtonPath() {
  return 'profile';
}

/// Cloud API body-only templates. URL-button templates need a separate
/// component when sending — use sendTemplateWithUrlButton.
function templateBodyWithUrlButton(name, bodyParameters, buttonPath) {
  return {
    messaging_product: 'whatsapp',
    recipient_type: 'individual',
    type: 'template',
    template: {
      name,
      language: { code: 'en' },
      components: [
        {
          type: 'body',
          parameters: bodyParameters.map((text) => ({
            type: 'text',
            text: sanitizeParam(text),
          })),
        },
        {
          type: 'button',
          sub_type: 'url',
          index: '0',
          parameters: [{ type: 'text', text: sanitizeParam(buttonPath) }],
        },
      ],
    },
  };
}

async function sendTemplateWithUrlButton(to, templateName, bodyParameters, buttonPath) {
  const config = waConfig();
  if (!config) return false;
  const body = templateBodyWithUrlButton(templateName, bodyParameters, buttonPath);
  body.to = to;
  try {
    const res = await fetch(
      `https://graph.facebook.com/${config.version}/${config.phoneNumberId}/messages`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${config.token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify(body),
      },
    );
    if (!res.ok) {
      const detail = await res.text();
      logger.error('WhatsApp send failed', { status: res.status, detail: detail.slice(0, 300) });
      return false;
    }
    return true;
  } catch (err) {
    logger.error('WhatsApp send failed', { error: err?.message });
    return false;
  }
}

async function sendTemplate(to, templateName, parameters) {
  const config = waConfig();
  if (!config) return false;
  const body = templateBody(templateName, parameters);
  body.to = to;
  try {
    const res = await fetch(
      `https://graph.facebook.com/${config.version}/${config.phoneNumberId}/messages`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${config.token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify(body),
      },
    );
    if (!res.ok) {
      const detail = await res.text();
      logger.error('WhatsApp send failed', { status: res.status, detail: detail.slice(0, 300) });
      return false;
    }
    return true;
  } catch (err) {
    logger.error('WhatsApp send failed', { error: err?.message });
    return false;
  }
}

module.exports = {
  TEMPLATES,
  KEEP_TEMPLATE_NAMES,
  waConfig,
  toWhatsAppNumber,
  sanitizeParam,
  templateBody,
  templateBodyWithUrlButton,
  recipientsFrom,
  opponentFor,
  matchesDueForReminder,
  matchReminderParams,
  updateParams,
  scheduleChangeParams,
  playerTournamentVenueParams,
  tournamentUrlButtonPath,
  liveUrlButtonPath,
  profileUrlButtonPath,
  groupInviteLink,
  registrationHasClosed,
  groupInviteParams,
  sendTemplate,
  sendTemplateWithUrlButton,
};
