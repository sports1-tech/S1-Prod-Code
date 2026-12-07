const crypto = require('crypto');

const SITE_URL = 'https://sports1.co.in';
const BRAND_COLOR = '#0F766E';
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const DAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const IST_OFFSET_MS = 330 * 60 * 1000;

const EMAIL_RE = /^[^\s@<>,;]+@[^\s@<>,;]+\.[^\s@<>,;]+$/;

function isEmail(value) {
  return typeof value === 'string' && value.length <= 160 && EMAIL_RE.test(value.trim());
}

function escapeHtml(value) {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

/// Dart writes local wall-clock ISO strings without an offset; organizers are
/// in India, so those are read as IST. Strings with Z/offset are converted.
function istParts(iso) {
  if (typeof iso !== 'string' || !iso) return null;
  const hasZone = /(Z|[+-]\d{2}:?\d{2})$/.test(iso);
  if (hasZone) {
    const ms = Date.parse(iso);
    if (Number.isNaN(ms)) return null;
    const d = new Date(ms + IST_OFFSET_MS);
    return {
      y: d.getUTCFullYear(), mo: d.getUTCMonth(), d: d.getUTCDate(),
      h: d.getUTCHours(), mi: d.getUTCMinutes(),
    };
  }
  const m = iso.match(/^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?/);
  if (!m) return null;
  return { y: +m[1], mo: +m[2] - 1, d: +m[3], h: +(m[4] || 0), mi: +(m[5] || 0) };
}

function formatDate(iso) {
  const p = istParts(iso);
  if (!p) return '';
  const weekday = DAYS[new Date(Date.UTC(p.y, p.mo, p.d)).getUTCDay()];
  return `${weekday}, ${p.d} ${MONTHS[p.mo]} ${p.y}`;
}

function formatDateTime(iso) {
  const p = istParts(iso);
  if (!p) return '';
  const hour12 = p.h % 12 === 0 ? 12 : p.h % 12;
  const ampm = p.h < 12 ? 'AM' : 'PM';
  return `${formatDate(iso)}, ${hour12}:${String(p.mi).padStart(2, '0')} ${ampm}`;
}

function formatDateRange(startIso, endIso) {
  const start = formatDate(startIso);
  const end = formatDate(endIso);
  if (!start) return '';
  return !end || end === start ? start : `${start} – ${end}`;
}

/// `mensDoubles` → "Men's Doubles", `u15BoysSingles` → "U15 Boys Singles".
function categoryLabel(name) {
  if (!name) return '';
  return String(name)
    .replace(/^mens/, "Men's ")
    .replace(/^womens/, "Women's ")
    .replace(/^mixed/, 'Mixed ')
    .replace(/^(u|o)(\d+)/i, (_, a, n) => `${a.toUpperCase()}${n} `)
    .replace(/([a-z])([A-Z])/g, '$1 $2')
    .replace(/\s+/g, ' ')
    .trim()
    .replace(/^./, (c) => c.toUpperCase());
}

function rupees(paise) {
  const value = Math.max(0, Number(paise) || 0) / 100;
  return `₹${value.toLocaleString('en-IN', { minimumFractionDigits: value % 1 ? 2 : 0, maximumFractionDigits: 2 })}`;
}

function normalizeName(value) {
  return String(value ?? '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();
}

/// Team labels are "Player" or "Player / Partner".
function teamMemberNames(team) {
  return String(team ?? '')
    .split(/\s*(?:\/|&|\+|\band\b)\s*/i)
    .map(normalizeName)
    .filter(Boolean);
}

function registrationNames(reg) {
  return [reg?.playerName, reg?.partnerName].map(normalizeName).filter(Boolean);
}

function registrationEmails(reg, userEmail, { includePartner = true } = {}) {
  const emails = [reg?.kyc?.email, userEmail];
  if (includePartner) emails.push(reg?.partnerEmail);
  return emails.filter(isEmail).map((e) => e.trim().toLowerCase());
}

/// Registrations whose player or partner appears on either side of [match].
function registrationsInMatch(match, registrations) {
  const sides = new Set([...teamMemberNames(match?.teamA), ...teamMemberNames(match?.teamB)]);
  if (!sides.size) return [];
  return registrations.filter((reg) => {
    if (match.category && reg.category && match.category !== reg.category) return false;
    return registrationNames(reg).some((n) => sides.has(n));
  });
}

function isDecidedTeam(team) {
  const t = String(team ?? '').trim();
  return t.length > 0 && !/^(tbd|bye|winner|loser)\b/i.test(t) && !/^\?+$/.test(t);
}

/// The next scheduled match on the same court after [liveMatch] goes live.
function nextMatchOnCourt(liveMatch, matches) {
  const court = String(liveMatch?.court ?? '').trim();
  if (!court) return null;
  const candidates = matches.filter((m) =>
    m.id !== liveMatch.id &&
    m.tournamentId === liveMatch.tournamentId &&
    m.status === 'upcoming' &&
    String(m.court ?? '').trim() === court &&
    isDecidedTeam(m.teamA) && isDecidedTeam(m.teamB));
  candidates.sort((a, b) =>
    (Number(a.fixtureOrder) || 0) - (Number(b.fixtureOrder) || 0) ||
    String(a.startTime ?? '').localeCompare(String(b.startTime ?? '')));
  return candidates[0] || null;
}

function scheduleFingerprint(t) {
  const payload = JSON.stringify({
    start: t?.start || '',
    end: t?.end || '',
    location: t?.location || '',
    schedule: (t?.categorySchedule ? Object.values(t.categorySchedule) : [])
      .map((s) => [s?.category || '', s?.startsAt || '', s?.note || '']),
  });
  return crypto.createHash('sha1').update(payload).digest('hex').slice(0, 16);
}

function scheduleRows(t) {
  const entries = t?.categorySchedule ? Object.values(t.categorySchedule) : [];
  return entries
    .filter((s) => s && s.category)
    .sort((a, b) => String(a.startsAt).localeCompare(String(b.startsAt)))
    .map((s) => [categoryLabel(s.category), [formatDateTime(s.startsAt), s.note].filter(Boolean).join(' · ')]);
}

function tournamentUrl(tid) {
  return `${SITE_URL}/tournament/${encodeURIComponent(tid)}`;
}

function rowsHtml(rows) {
  if (!rows.length) return '';
  const body = rows.map(([k, v]) =>
    `<tr><td style="padding:6px 12px 6px 0;color:#64748b;white-space:nowrap;vertical-align:top">${escapeHtml(k)}</td>` +
    `<td style="padding:6px 0;color:#0f172a;font-weight:600">${escapeHtml(v)}</td></tr>`).join('');
  return `<table role="presentation" style="border-collapse:collapse;margin:16px 0;font-size:14px">${body}</table>`;
}

/// Shared layout so every notification looks the same in inboxes.
function layout({ heading, intro, rows = [], paragraphs = [], cta, footer }) {
  const paras = paragraphs
    .filter(Boolean)
    .map((p) => `<p style="margin:0 0 12px;line-height:1.55;white-space:pre-line">${escapeHtml(p)}</p>`)
    .join('');
  const button = cta
    ? `<p style="margin:24px 0 8px"><a href="${escapeHtml(cta.url)}" style="background:${BRAND_COLOR};color:#fff;text-decoration:none;padding:12px 22px;border-radius:8px;font-weight:700;display:inline-block">${escapeHtml(cta.label)}</a></p>`
    : '';
  const html = `<!doctype html><html><body style="margin:0;background:#f1f5f9;font-family:-apple-system,Segoe UI,Roboto,Helvetica,Arial,sans-serif;color:#0f172a">
<table role="presentation" width="100%" style="background:#f1f5f9;padding:24px 0"><tr><td align="center">
<table role="presentation" width="100%" style="max-width:560px;background:#fff;border-radius:12px;overflow:hidden">
<tr><td style="background:${BRAND_COLOR};padding:18px 24px;color:#fff;font-size:20px;font-weight:800;letter-spacing:.3px">sports1</td></tr>
<tr><td style="padding:24px">
<h1 style="margin:0 0 12px;font-size:20px">${escapeHtml(heading)}</h1>
<p style="margin:0 0 12px;line-height:1.55">${escapeHtml(intro)}</p>
${rowsHtml(rows)}${paras}${button}
</td></tr>
<tr><td style="padding:16px 24px;background:#f8fafc;color:#64748b;font-size:12px;line-height:1.5">
${footer ? escapeHtml(footer) : `You are receiving this because you registered for a tournament on <a href="${SITE_URL}" style="color:#64748b">sports1.co.in</a>.`}
</td></tr></table></td></tr></table></body></html>`;

  const text = [
    heading,
    '',
    intro,
    ...rows.map(([k, v]) => `${k}: ${v}`),
    '',
    ...paragraphs.filter(Boolean),
    cta ? `${cta.label}: ${cta.url}` : '',
    '',
    '— sports1 · https://sports1.co.in',
  ].join('\n');

  return { html, text };
}

function registrationConfirmedEmail({ tournament, tid, registration, payment }) {
  const paid = registration.paymentStatus === 'paid';
  const rows = [
    ['Tournament', tournament.name || 'Tournament'],
    ['Category', categoryLabel(registration.category)],
    ['Player', [registration.playerName, registration.partnerName].filter(Boolean).join(' / ')],
    ['Dates', formatDateRange(tournament.start, tournament.end)],
    ['Venue', tournament.location || ''],
  ];
  if (paid) {
    const categoryPaise = (Number(registration.amountPaid) || 0) * 100 ||
      registration.amountPaidPaise || 0;
    const checkoutPaise = Number(payment?.amountPaise) || 0;
    const shown = categoryPaise > 0 ? categoryPaise : checkoutPaise;
    rows.push(['Amount paid', rupees(shown)]);
    if (checkoutPaise > shown) rows.push(['Checkout total', rupees(checkoutPaise)]);
    if (registration.paymentId) rows.push(['Payment ID', registration.paymentId]);
    if (payment?.orderId) rows.push(['Order ID', payment.orderId]);
  } else {
    rows.push(['Entry', 'Free']);
  }
  const { html, text } = layout({
    heading: 'Registration confirmed ✅',
    intro: `Hi ${registration.playerName || 'there'}, you're registered for ${tournament.name || 'the tournament'}.`,
    rows: rows.filter(([, v]) => v),
    paragraphs: [
      paid ? 'Keep this email as your payment receipt.' : '',
      'We will email you when the schedule is published and when the tournament goes live.',
    ],
    cta: { label: 'View tournament', url: tournamentUrl(tid) },
  });
  return { subject: `Registration confirmed · ${tournament.name || 'sports1'}`, html, text };
}

function scheduleEmail({ tournament, tid, change }) {
  const rows = [
    ['Dates', formatDateRange(tournament.start, tournament.end)],
    ['Venue', tournament.location || ''],
    ...scheduleRows(tournament),
  ];
  if (change) {
    rows.push(['Previous', change.was], ['Updated', change.now], ['What changed', change.summary]);
  }
  const { html, text } = layout({
    heading: 'Schedule updated 📅',
    intro: change
      ? `The schedule for ${tournament.name || 'your tournament'} has changed. The update is highlighted below.`
      : `The schedule for ${tournament.name || 'your tournament'} has been published or changed.`,
    rows: rows.filter(([, v]) => v),
    paragraphs: ['Please follow the updated timings. The previous slot is no longer correct.'],
    cta: { label: 'See full schedule', url: tournamentUrl(tid) },
  });
  return { subject: `Schedule updated · ${tournament.name || 'sports1'}`, html, text };
}

function matchScheduleChangedEmail({ tournament, tid, match, change }) {
  const moved = change?.kind !== 'confirmed';
  const { html, text } = layout({
    heading: moved ? 'Your match time has changed' : 'Your match time is confirmed',
    intro: moved
      ? `The timetable for ${tournament.name || 'your tournament'} was updated. Your match moved.`
      : `Your match at ${tournament.name || 'the tournament'} is now on the official timetable.`,
    rows: [
      ['Match', `${match.teamA} vs ${match.teamB}`],
      ['Category', categoryLabel(match.category)],
      ['Round', match.round || ''],
      ['Previous', change?.was || ''],
      ['Updated', change?.now || ''],
      ['What changed', change?.summary || ''],
    ].filter(([, v]) => v),
    paragraphs: [
      moved
        ? 'Please follow the updated time. The previous slot is no longer correct.'
        : 'Please report at the updated slot.',
    ],
    cta: { label: 'View schedule', url: tournamentUrl(tid) },
  });
  const subject = moved
    ? `Schedule changed · ${match.teamA} vs ${match.teamB}`
    : `Match time confirmed · ${match.teamA} vs ${match.teamB}`;
  return { subject, html, text };
}

function tournamentLiveEmail({ tournament, tid }) {
  const { html, text } = layout({
    heading: 'The tournament is live 🏸',
    intro: `${tournament.name || 'Your tournament'} has started.`,
    rows: [['Venue', tournament.location || '']].filter(([, v]) => v),
    paragraphs: ['Report to the desk on time. We will email you when your match is next on court.'],
    cta: { label: 'Follow live scores', url: `${SITE_URL}/live/${encodeURIComponent(tid)}` },
  });
  return { subject: `Live now · ${tournament.name || 'sports1'}`, html, text };
}

function matchNextEmail({ tournament, match }) {
  const { html, text } = layout({
    heading: "You're up next 🔔",
    intro: `Your match is next on ${match.court || 'court'} at ${tournament.name || 'the tournament'}. Please warm up and be ready.`,
    rows: [
      ['Match', `${match.teamA} vs ${match.teamB}`],
      ['Category', categoryLabel(match.category)],
      ['Round', match.round || ''],
      ['Court', match.court || ''],
    ].filter(([, v]) => v),
    cta: { label: 'Open match', url: `${SITE_URL}/match/${encodeURIComponent(match.id)}` },
  });
  return { subject: `You're up next on ${match.court || 'court'} · ${tournament.name || 'sports1'}`, html, text };
}

// Spectator / player who tapped the bell on an upcoming match.
function matchWatchLiveEmail({ tournament, match, tid, name }) {
  const greeting = name ? `Hi ${name},` : 'Hi,';
  const { html, text } = layout({
    heading: 'Match alert — live now 🔔',
    intro: `${greeting} the match you asked to watch is live at ${tournament.name || 'the tournament'}.`,
    rows: [
      ['Match', `${match.teamA || ''} vs ${match.teamB || ''}`],
      ['Category', categoryLabel(match.category)],
      ['Round', match.round || ''],
      ['Court', match.court || ''],
    ].filter(([, v]) => v),
    paragraphs: [
      'Open the link below to follow the live score on sports1.',
    ],
    cta: {
      label: 'Watch live',
      url: `${SITE_URL}/match/${encodeURIComponent(match.id || '')}`,
    },
  });
  return {
    subject: `Live now · ${match.teamA || 'Match'} vs ${match.teamB || ''} · ${tournament.name || 'sports1'}`,
    html,
    text,
  };
}

function resultsEmail({ tournament, tid, playerName, categories, attached }) {
  const { html, text } = layout({
    heading: 'Your e-certificate 🏆',
    intro: `Hi ${playerName || 'there'}, ${tournament.name || 'the tournament'} is complete. Thank you for playing!`,
    rows: [
      ['Tournament', tournament.name || ''],
      ['Category', categories || ''],
      ['Venue', tournament.location || ''],
    ].filter(([, v]) => v),
    paragraphs: [
      attached
        ? 'Your certificate of participation is attached to this email as a PDF.'
        : 'Your certificate of participation is ready in My certificates on your profile.',
      `Final results and draws: ${tournamentUrl(tid)}`,
    ],
    cta: { label: 'View my certificates', url: `${SITE_URL}/profile` },
  });
  return { subject: `Your e-certificate · ${tournament.name || 'sports1'}`, html, text };
}

/// Dart wall-clock strings are IST; returns epoch milliseconds.
function istEpoch(iso) {
  const p = istParts(iso);
  if (!p) return NaN;
  return Date.UTC(p.y, p.mo, p.d, p.h, p.mi) - IST_OFFSET_MS;
}

const DAY_MS = 24 * 60 * 60 * 1000;
const CATEGORY_LEAD_MS = 60 * 60 * 1000;

/// Reminders due at [nowMs]: the day before the tournament, and about an hour
/// before each scheduled category. Keys include the time so a reschedule
/// produces a fresh reminder.
function dueReminders(tournament, tid, nowMs) {
  const due = [];
  if (!tournament || tournament.isFriendly) return due;
  const start = istEpoch(tournament.start);
  if (tournament.status === 'upcoming' && start > nowMs && start - nowMs <= DAY_MS) {
    due.push({ kind: 'day', key: `dayrem_${tid}_${tournament.start}` });
  }
  if (tournament.status === 'upcoming' || tournament.status === 'live') {
    const entries = tournament.categorySchedule ? Object.values(tournament.categorySchedule) : [];
    for (const e of entries) {
      if (!e?.category || !e.startsAt) continue;
      const at = istEpoch(e.startsAt);
      if (at > nowMs && at - nowMs <= CATEGORY_LEAD_MS) {
        due.push({ kind: 'category', category: e.category, startsAt: e.startsAt, note: e.note || '', key: `catrem_${tid}_${e.category}_${e.startsAt}` });
      }
    }
  }
  return due;
}

function tournamentTomorrowEmail({ tournament, tid }) {
  const { html, text } = layout({
    heading: 'Your tournament starts soon ⏰',
    intro: `Reminder: ${tournament.name || 'your tournament'} starts ${formatDateTime(tournament.start)}.`,
    rows: [
      ['Venue', tournament.location || ''],
      ...scheduleRows(tournament),
    ].filter(([, v]) => v),
    paragraphs: [
      'Carry your ID, racket and non-marking shoes. Reach the venue at least 30 minutes early.',
      tournament.mapsUrl ? `Directions: ${tournament.mapsUrl}` : '',
    ],
    cta: { label: 'View tournament', url: tournamentUrl(tid) },
  });
  return { subject: `Reminder: ${tournament.name || 'tournament'} starts soon`, html, text };
}

function categoryStartingEmail({ tournament, tid, category, startsAt, note }) {
  const label = categoryLabel(category);
  const { html, text } = layout({
    heading: `${label} starts in about an hour 🏸`,
    intro: `Your ${label} matches at ${tournament.name || 'the tournament'} begin ${formatDateTime(startsAt)}.`,
    rows: [
      ['Category', label],
      ['Starts', formatDateTime(startsAt)],
      ['Note', note || ''],
      ['Venue', tournament.location || ''],
    ].filter(([, v]) => v),
    paragraphs: ['Please report to the desk and warm up. We will email you again when your match is next on court.'],
    cta: { label: 'See draws & courts', url: tournamentUrl(tid) },
  });
  return { subject: `${label} starts soon · ${tournament.name || 'sports1'}`, html, text };
}

function hostMessageEmail({ tournament, tid, playerName, body }) {
  const name = String(playerName || '').trim() || 'A player';
  const preview = String(body || '').trim().slice(0, 500);
  const { html, text } = layout({
    heading: 'A player is waiting on a reply',
    intro: `${name} messaged you about ${tournament.name || 'your tournament'}. Reply on sports1 when you are available.`,
    paragraphs: [preview],
    cta: {
      label: 'Open your inbox',
      url: `${SITE_URL}/organizer/manage/${encodeURIComponent(tid)}?inbox=1`,
    },
    footer: 'You are receiving this because you organise a tournament on sports1.co.in.',
  });
  return { subject: `New message from ${name} · ${tournament.name || 'sports1'}`, html, text };
}

function announcementEmail({ tournament, tid, announcement }) {
  const title = String(announcement.title || '').trim() || 'Update from the organizer';
  const { html, text } = layout({
    heading: title,
    intro: `Message from ${tournament.organizerName || 'the organizer'} of ${tournament.name || 'your tournament'}:`,
    paragraphs: [String(announcement.body || '').trim()],
    cta: { label: 'View tournament', url: tournamentUrl(tid) },
  });
  return { subject: `${title} · ${tournament.name || 'sports1'}`, html, text };
}

function withdrawalEmail({ tournament, tid, playerName, category }) {
  const name = String(playerName || '').trim() || 'A player';
  const eventName = String(tournament.name || 'your tournament').trim();
  const cat = categoryLabel(category);
  const { html, text } = layout({
    heading: 'Withdrawal request',
    intro: `${name} withdrew from ${eventName}.`,
    rows: [
      ['Player', name],
      ['Tournament', eventName],
      ...(cat ? [['Category', cat]] : []),
    ],
    paragraphs: [
      'Open the Withdrawals section to Accept (approve refund) or Reject (decline refund). The player will be messaged with your decision.',
    ],
    cta: {
      label: 'Open Withdrawals',
      url: `${SITE_URL}/organizer/manage/${encodeURIComponent(tid)}`,
    },
    footer: 'You are receiving this because you organise a tournament on sports1.co.in.',
  });
  return {
    subject: `${name} withdrew · Accept or Reject refund · ${eventName}`,
    html,
    text,
  };
}

function withdrawalRefundApprovedEmail({ tournament, tid, playerName, amountLabel }) {
  const name = String(playerName || '').trim() || 'Player';
  const eventName = String(tournament.name || 'the tournament').trim();
  const amount = String(amountLabel || '').trim();
  const { html, text } = layout({
    heading: 'Refund approved',
    intro: `Hi ${name},`,
    paragraphs: [
      `Your withdrawal from ${eventName} has been accepted.`,
      amount
        ? `Your refund of ${amount} has been approved and will reach you shortly as per the organiser's payment method.`
        : 'Your refund has been approved and will reach you shortly as per the organiser\'s payment method.',
      'If you have questions, message the organiser from the tournament page on Sports1.',
    ],
    rows: [
      ['Tournament', eventName],
      ...(amount ? [['Refund', amount]] : []),
    ],
    cta: { label: 'Open Sports1', url: tournamentUrl(tid) },
  });
  return {
    subject: `Refund approved · ${eventName}`,
    html,
    text,
  };
}

function withdrawalRefundRejectedEmail({ tournament, tid, playerName }) {
  const name = String(playerName || '').trim() || 'Player';
  const eventName = String(tournament.name || 'the tournament').trim();
  const { html, text } = layout({
    heading: 'Refund not approved',
    intro: `Hi ${name},`,
    paragraphs: [
      `Your withdrawal refund request for ${eventName} was not approved by the organiser.`,
      'Please contact the organiser from the tournament page on Sports1 if you need more details.',
    ],
    rows: [['Tournament', eventName]],
    cta: { label: 'Open Sports1', url: tournamentUrl(tid) },
  });
  return {
    subject: `Refund update · ${eventName}`,
    html,
    text,
  };
}

function attendanceAbsentEmail({ tournament, tid, playerName }) {
  const name = String(playerName || '').trim() || 'Player';
  const eventName = String(tournament.name || 'the tournament').trim();
  const venue = String(tournament.location || '').trim() || 'the venue';
  const body =
    `You are marked absent for ${eventName} organised at ${venue}.\n\n` +
    'Please report as soon as possible so the draw and court schedule can stay on time.';
  const { html, text } = layout({
    heading: 'Marked absent — please report',
    intro: `Hi ${name},`,
    paragraphs: [body],
    rows: [
      ['Tournament', eventName],
      ['Venue', venue],
    ],
    cta: { label: 'View tournament', url: tournamentUrl(tid) },
    footer: 'You are receiving this because an organiser marked you absent on sports1.co.in.',
  });
  return {
    subject: `Marked absent · ${eventName}`,
    html,
    text,
  };
}

module.exports = {
  SITE_URL,
  isEmail,
  escapeHtml,
  formatDate,
  formatDateTime,
  formatDateRange,
  categoryLabel,
  rupees,
  teamMemberNames,
  registrationNames,
  registrationEmails,
  registrationsInMatch,
  nextMatchOnCourt,
  scheduleFingerprint,
  registrationConfirmedEmail,
  scheduleEmail,
  matchScheduleChangedEmail,
  tournamentLiveEmail,
  matchNextEmail,
  matchWatchLiveEmail,
  resultsEmail,
  announcementEmail,
  attendanceAbsentEmail,
  withdrawalEmail,
  withdrawalRefundApprovedEmail,
  withdrawalRefundRejectedEmail,
  hostMessageEmail,
  istEpoch,
  dueReminders,
  tournamentTomorrowEmail,
  categoryStartingEmail,
};
