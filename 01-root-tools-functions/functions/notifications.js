const {
  onValueWritten,
  onValueCreated,
  onValueUpdated,
} = require('firebase-functions/v2/database');
// sports1-deploy-stamp: 2026-10-10T03:47:00Z
const { onSchedule } = require('firebase-functions/v2/scheduler');
const logger = require('firebase-functions/logger');
const admin = require('firebase-admin');
const nodemailer = require('nodemailer');

const {
  isEmail,
  formatDate,
  registrationEmails,
  registrationsInMatch,
  nextMatchOnCourt,
  scheduleFingerprint,
  dueReminders,
  registrationConfirmedEmail,
  scheduleEmail,
  matchScheduleChangedEmail,
  tournamentLiveEmail,
  tournamentTomorrowEmail,
  categoryStartingEmail,
  matchNextEmail,
  matchWatchLiveEmail,
  resultsEmail,
  announcementEmail,
  attendanceAbsentEmail,
  withdrawalEmail,
  withdrawalRefundApprovedEmail,
  withdrawalRefundRejectedEmail,
  hostMessageEmail,
} = require('./mail');
const {
  buildCertificatePdf,
  certificateFileName,
  certificateRecipients,
} = require('./certificate');
const wa = require('./whatsapp');
const {
  describeMatchScheduleChange,
  describeTournamentScheduleChange,
} = require('./schedule_change');

const ROOT = 'v1';

/// RTDB triggers must run in the database's region.
const triggerOptions = {
  region: 'asia-southeast1',
  instance: 'sportsone-f3648-default-rtdb',
  timeoutSeconds: 300,
  maxInstances: 5,
};

let transporter;

function mailConfig() {
  const host = process.env.SMTP_HOST;
  const user = process.env.SMTP_USER;
  const pass = process.env.SMTP_PASS;
  const from = process.env.MAIL_FROM || user;
  if (!host || !user || !pass || !from) return null;
  const port = Number(process.env.SMTP_PORT || 587);
  return { host, port, secure: port === 465, auth: { user, pass }, from };
}

function mailer(config) {
  if (!transporter) {
    transporter = nodemailer.createTransport({
      host: config.host,
      port: config.port,
      secure: config.secure,
      auth: config.auth,
      pool: true,
      maxConnections: 3,
    });
  }
  return transporter;
}

async function sendOne(to, message) {
  const config = mailConfig();
  if (!config) return false;
  try {
    await mailer(config).sendMail({
      from: config.from,
      replyTo: process.env.MAIL_REPLY_TO || undefined,
      to,
      subject: message.subject,
      text: message.text,
      html: message.html,
      attachments: message.attachments,
    });
    return true;
  } catch (err) {
    logger.error('Email send failed', { to, error: err?.message });
    return false;
  }
}

/// Sends one message per address so players never see each other's email.
async function sendToAll(recipients, message) {
  if (!mailConfig()) {
    logger.warn('Email skipped — SMTP is not configured in functions/.env');
    return 0;
  }
  const unique = [...new Set(recipients.filter(isEmail).map((e) => e.trim().toLowerCase()))];
  let sent = 0;
  for (const to of unique) {
    if (await sendOne(to, message)) sent++;
  }
  return sent;
}

/// Triggers are at-least-once; a claimed key means the email already went.
async function claim(key) {
  const ref = admin.database().ref(`${ROOT}/mailLog/${safeKey(key)}`);
  const result = await ref.transaction((existing) =>
    existing ? undefined : { at: admin.database.ServerValue.TIMESTAMP });
  return result.committed;
}

function safeKey(value) {
  return String(value).replace(/[.#$/[\]]/g, '_').slice(0, 200);
}

const isConfirmed = (r) => r.paymentStatus === 'paid' || r.paymentStatus === 'free';

async function userEmail(uid) {
  if (!uid) return null;
  const snap = await admin.database().ref(`${ROOT}/users/${uid}/email`).get();
  return snap.val();
}

async function tournamentRegistrations(tid) {
  const snap = await admin.database()
    .ref(`${ROOT}/registrations`)
    .orderByChild('tournamentId')
    .equalTo(tid)
    .get();
  return Object.values(snap.val() || {});
}

async function tournamentMatches(tid) {
  const snap = await admin.database()
    .ref(`${ROOT}/matches`)
    .orderByChild('tournamentId')
    .equalTo(tid)
    .get();
  return Object.values(snap.val() || {});
}

async function emailsFor(registrations, options) {
  const lists = await Promise.all(registrations.map(async (reg) =>
    registrationEmails(reg, await userEmail(reg.userId), options)));
  return lists.flat();
}

async function emailAllRegistered(tid, key, build, filter = () => true) {
  if (!mailConfig()) {
    logger.warn('Email skipped — SMTP is not configured in functions/.env', { key });
    return;
  }
  if (!(await claim(key))) return;
  const registrations = (await tournamentRegistrations(tid)).filter(isConfirmed).filter(filter);
  const sent = await sendToAll(await emailsFor(registrations), build());
  logger.info('Tournament email sent', { key, sent, registrations: registrations.length });
}

/// Send a Sports1 URL-button WhatsApp template to every opted-in phone.
/// Correct order:
///   1) build recipients/message
///   2) ask Meta to send
///   3) only then mark mailLog claim as "sent"
/// A short "sending" lock prevents two jobs double-sending; it is cleared if
/// Meta accepts nothing so retries can run.
async function whatsappPeople(registrations, key, template, paramsFor, buttonPath) {
  if (!wa.waConfig()) {
    logger.warn('WhatsApp skipped — WHATSAPP_TOKEN / PHONE_NUMBER_ID missing', {
      key,
      template,
    });
    return 0;
  }
  const people = wa.recipientsFrom(registrations);
  if (!people.length) {
    logger.warn('WhatsApp skipped — no opted-in phones on registrations', {
      key,
      template,
      registrations: (registrations || []).length,
      sampleKeys: Object.keys(registrations?.[0] || {}),
      hasKyc: Boolean(registrations?.[0]?.kyc),
      hasKycPhone: Boolean(registrations?.[0]?.kyc?.phone),
      whatsappUpdates: registrations?.[0]?.kyc?.whatsappUpdates,
    });
    return 0;
  }

  const logRef = admin.database().ref(`${ROOT}/mailLog/${safeKey(key)}`);
  const lock = await logRef.transaction((existing) => {
    if (!existing) {
      return { status: 'sending', at: Date.now() };
    }
    // Already delivered — never send again.
    if (existing.status === 'sent' || existing.status == null) {
      return;
    }
    // Another worker is mid-send (2 minute lock).
    if (
      existing.status === 'sending' &&
      Number(existing.at || 0) > Date.now() - 2 * 60 * 1000
    ) {
      return;
    }
    // Stale sending lock or failed attempt — take over.
    return { status: 'sending', at: Date.now() };
  });
  if (!lock.committed) {
    logger.info('WhatsApp skipped — already claimed or in progress', {
      key,
      template,
    });
    return 0;
  }

  const path =
    typeof buttonPath === 'function' ? null : String(buttonPath || '').trim();
  let sent = 0;
  for (const person of people) {
    const params = paramsFor(person);
    if (!params) continue;
    const btn =
      typeof buttonPath === 'function'
        ? String(buttonPath(person) || '').trim()
        : path;
    if (!btn) {
      logger.warn('WhatsApp skipped — empty button path', { key, template });
      continue;
    }
    const ok = await wa.sendTemplateWithUrlButton(
      person.phone,
      template,
      params,
      btn,
    );
    if (ok) sent++;
    else {
      logger.error('WhatsApp template send failed', {
        key,
        template,
        phoneSuffix: String(person.phone).slice(-4),
      });
    }
  }

  if (sent > 0) {
    // Meta accepted → NOW mark permanently done.
    await logRef.set({
      status: 'sent',
      at: admin.database.ServerValue.TIMESTAMP,
      sent,
      template,
    });
    logger.info('WhatsApp sent', { key, template, sent, people: people.length });
  } else {
    // Meta accepted nothing → clear lock so retry queue / next trigger can try.
    await logRef.remove().catch(() => {});
    logger.warn('WhatsApp not marked done — zero messages accepted', {
      key,
      template,
      people: people.length,
    });
  }
  return sent;
}

async function emailUpNext(tournament, tid, match, registrations) {
  if (!(await claim(`next_${match.id}`))) return;
  const players = registrationsInMatch(match, registrations.filter(isConfirmed));
  const sent = await sendToAll(await emailsFor(players), matchNextEmail({ tournament, match }));
  logger.info('Up-next email sent', { tid, match: match.id, sent });
}

/// When play starts, the first match on each idle court has no previous
/// match to trigger its "up next" email, so send those here.
async function emailFirstMatchesOnCourts(tid, tournament) {
  const matches = await tournamentMatches(tid);
  const busy = new Set(matches.filter((m) => m.status === 'live').map((m) => String(m.court ?? '').trim()));
  const courts = [...new Set(matches.map((m) => String(m.court ?? '').trim()).filter(Boolean))];
  const registrations = await tournamentRegistrations(tid);
  for (const court of courts) {
    if (busy.has(court)) continue;
    const first = nextMatchOnCourt({ id: '', tournamentId: tid, court }, matches);
    if (first) await emailUpNext(tournament, tid, first, registrations);
  }
}

/// Each player gets their own certificate PDF, named and coded as in the app.
async function emailCertificates(tid, tournament) {
  if (!(await claim(`results_${tid}`))) return;
  const registrations = (await tournamentRegistrations(tid)).filter(isConfirmed);
  const accountEmails = {};
  await Promise.all([...new Set(registrations.map((r) => r.userId))].map(async (uid) => {
    accountEmails[uid] = await userEmail(uid);
  }));
  const people = certificateRecipients(registrations, tid, accountEmails);
  let sent = 0;
  for (const person of people) {
    let attachments;
    try {
      const pdf = await buildCertificatePdf({
        playerName: person.playerName,
        tournamentName: tournament.name || 'Tournament',
        categories: person.categories,
        issuedOn: formatDate(tournament.end).replace(/^\w+, /, ''),
        place: tournament.location || '',
        code: person.code,
      });
      attachments = [{
        filename: certificateFileName(person.playerName, tournament.name),
        content: pdf,
        contentType: 'application/pdf',
      }];
    } catch (err) {
      logger.error('Certificate PDF failed', { tid, email: person.email, error: err?.message });
    }
    const message = resultsEmail({
      tournament,
      tid,
      playerName: person.playerName,
      categories: person.categories,
      attached: Boolean(attachments),
    });
    if (await sendOne(person.email, { ...message, attachments })) sent++;
  }
  logger.info('Certificate emails sent', { tid, sent, people: people.length });
}

exports.emailRegistrationConfirmed = onValueWritten(
  { ...triggerOptions, ref: `/${ROOT}/registrations/{rid}/paymentStatus` },
  async (event) => {
    const confirmed = (s) => s === 'paid' || s === 'free';
    if (!confirmed(event.data.after.val()) || confirmed(event.data.before.val())) return;
    const after = (await event.data.after.ref.parent.get()).val();
    if (!after?.tournamentId) return;
    if (!(await claim(`reg_${event.params.rid}`))) return;

    const tid = after.tournamentId;
    const [tournamentSnap, paymentSnap] = await Promise.all([
      admin.database().ref(`${ROOT}/tournaments/${tid}`).get(),
      after.paymentId
        ? admin.database().ref(`${ROOT}/payments/${safeKey(after.paymentId)}`).get()
        : Promise.resolve(null),
    ]);
    const tournament = tournamentSnap.val() || {};
    if (tournament.isFriendly) return;
    const payment = paymentSnap?.val() || null;

    if (mailConfig()) {
      const recipients = registrationEmails(after, await userEmail(after.userId), {
        includePartner: false,
      });
      await sendToAll(
        recipients,
        registrationConfirmedEmail({ tournament, tid, registration: after, payment }),
      );
    } else {
      logger.warn('Email skipped — SMTP is not configured in functions/.env');
    }

    const waSent = await whatsappPeople(
      [after],
      `wa_reg_${event.params.rid}`,
      wa.TEMPLATES.registrationWelcome,
      (person) => wa.playerTournamentVenueParams(person, tournament),
      wa.tournamentUrlButtonPath(tid),
    );
    // If Meta did not accept the message, queue automatic retries (like a
    // stubborn postman) so registration WhatsApp is not a one-shot attempt.
    if (waSent === 0 && wa.recipientsFrom([after]).length > 0) {
      await queueWhatsAppRetry({
        rid: event.params.rid,
        tournamentId: tid,
        kind: 'registrationWelcome',
      });
    }
  },
);

const WA_RETRY_MAX_ATTEMPTS = 6;

async function queueWhatsAppRetry({ rid, tournamentId, kind }) {
  const key = safeKey(rid);
  const ref = admin.database().ref(`${ROOT}/waRetry/${key}`);
  const existing = (await ref.get()).val();
  if (existing && Number(existing.attempts || 0) >= WA_RETRY_MAX_ATTEMPTS) return;
  await ref.set({
    rid,
    tournamentId,
    kind: kind || 'registrationWelcome',
    attempts: Number(existing?.attempts || 0),
    nextAt: Date.now() + 60 * 1000,
    updatedAt: Date.now(),
    createdAt: existing?.createdAt || Date.now(),
  });
  logger.info('WhatsApp retry queued', { rid, tournamentId, kind });
}

/// Retries failed registration WhatsApp sends for up to ~1 hour with backoff.
exports.whatsappRegistrationRetries = onSchedule(
  {
    schedule: 'every 5 minutes',
    timeZone: 'Asia/Kolkata',
    region: 'asia-south1',
    timeoutSeconds: 300,
  },
  async () => {
    if (!wa.waConfig()) return;
    const snap = await admin.database().ref(`${ROOT}/waRetry`).limitToFirst(40).get();
    const rows = Object.entries(snap.val() || {});
    if (!rows.length) return;
    const now = Date.now();
    for (const [key, job] of rows) {
      if (!job?.rid || !job?.tournamentId) {
        await admin.database().ref(`${ROOT}/waRetry/${key}`).remove();
        continue;
      }
      if (Number(job.nextAt || 0) > now) continue;
      const attempts = Number(job.attempts || 0);
      if (attempts >= WA_RETRY_MAX_ATTEMPTS) {
        logger.warn('WhatsApp retry gave up', { rid: job.rid, attempts });
        await admin.database().ref(`${ROOT}/waRetry/${key}`).remove();
        continue;
      }
      // Already delivered successfully earlier.
      const claimed = (
        await admin.database()
          .ref(`${ROOT}/mailLog/${safeKey(`wa_reg_${job.rid}`)}`)
          .get()
      ).val();
      if (claimed && (claimed.status === 'sent' || claimed.status == null)) {
        await admin.database().ref(`${ROOT}/waRetry/${key}`).remove();
        continue;
      }
      const regSnap = await admin.database()
        .ref(`${ROOT}/registrations/${job.rid}`)
        .get();
      const reg = regSnap.val();
      if (!reg || !isConfirmed(reg)) {
        await admin.database().ref(`${ROOT}/waRetry/${key}`).remove();
        continue;
      }
      const tournament = (
        await admin.database().ref(`${ROOT}/tournaments/${job.tournamentId}`).get()
      ).val() || {};
      if (tournament.isFriendly) {
        await admin.database().ref(`${ROOT}/waRetry/${key}`).remove();
        continue;
      }
      const sent = await whatsappPeople(
        [reg],
        `wa_reg_${job.rid}`,
        wa.TEMPLATES.registrationWelcome,
        (person) => wa.playerTournamentVenueParams(person, tournament),
        wa.tournamentUrlButtonPath(job.tournamentId),
      );
      if (sent > 0) {
        await admin.database().ref(`${ROOT}/waRetry/${key}`).remove();
        logger.info('WhatsApp retry succeeded', { rid: job.rid, attempts: attempts + 1 });
        continue;
      }
      const nextAttempts = attempts + 1;
      // 1m, 2m, 4m, 8m, 16m, 32m style backoff (capped by schedule cadence).
      const delayMs = Math.min(32, 2 ** Math.min(nextAttempts, 5)) * 60 * 1000;
      await admin.database().ref(`${ROOT}/waRetry/${key}`).update({
        attempts: nextAttempts,
        nextAt: Date.now() + delayMs,
        updatedAt: Date.now(),
        lastError: 'meta_not_accepted',
      });
      logger.warn('WhatsApp retry scheduled again', {
        rid: job.rid,
        attempts: nextAttempts,
        delayMs,
      });
    }
  },
);

exports.emailTournamentUpdates = onValueWritten(
  { ...triggerOptions, ref: `/${ROOT}/tournaments/{tid}` },
  async (event) => {
    const before = event.data.before.val();
    const after = event.data.after.val();
    if (!before || !after || after.isFriendly) return;
    const tid = event.params.tid;
    const regs = () => tournamentRegistrations(tid).then((list) => list.filter(isConfirmed));

    if (before.status !== 'live' && after.status === 'live') {
      if (mailConfig()) {
        await emailAllRegistered(tid, `live_${tid}`,
          () => tournamentLiveEmail({ tournament: after, tid }));
        await emailFirstMatchesOnCourts(tid, after);
      }
      await whatsappPeople(
        await regs(),
        `wa_draws_${tid}`,
        wa.TEMPLATES.drawsLive,
        (person) => wa.playerTournamentVenueParams(person, after),
        wa.tournamentUrlButtonPath(tid),
      );
    }
    if (before.status !== 'completed' && after.status === 'completed') {
      if (mailConfig()) await emailCertificates(tid, after);
      await whatsappPeople(
        await regs(),
        `wa_ecert_${tid}`,
        wa.TEMPLATES.eCertificateReady,
        (person) => wa.playerTournamentVenueParams(person, after),
        wa.profileUrlButtonPath(),
      );
    }
    const active = after.status === 'upcoming' || after.status === 'live';
    const fingerprint = scheduleFingerprint(after);
    if (active && before.status !== 'draft' && scheduleFingerprint(before) !== fingerprint) {
      const change = describeTournamentScheduleChange(before, after);
      if (mailConfig()) {
        await emailAllRegistered(tid, `schedule_${tid}_${fingerprint}`,
          () => scheduleEmail({ tournament: after, tid, change }));
      }
      await notifyScheduleChange({
        registrations: await regs(),
        key: `schedule_${tid}_${fingerprint}`,
        tournament: after,
        change: change || {
          matchLabel: 'Tournament schedule',
          was: 'Previous timetable',
          now: 'Updated timetable',
          summary: 'The tournament schedule was updated.',
        },
        tid,
      });
    }
  },
);

/// Official court-timetable edits. Scoring writes return before any reads.
exports.emailMatchScheduleChange = onValueWritten(
  { ...triggerOptions, ref: `/${ROOT}/matches/{mid}` },
  async (event) => {
    const before = event.data.before.val();
    const after = event.data.after.val();
    const change = describeMatchScheduleChange(before, after);
    if (!change) return;

    const mid = event.params.mid;
    const tid = after.tournamentId;
    if (!tid) return;
    const tournament = (await admin.database().ref(`${ROOT}/tournaments/${tid}`).get()).val();
    if (!tournament || tournament.isFriendly) return;
    if (tournament.status !== 'upcoming' && tournament.status !== 'live') return;

    const match = { ...after, id: mid };
    const affected = registrationsInMatch(
      match,
      (await tournamentRegistrations(tid)).filter(isConfirmed),
    );
    if (!affected.length) {
      logger.info('Schedule change has no registered players', { mid, tid });
      return;
    }

    const key = `match_sched_${mid}_${change.key}`;
    if (mailConfig() && (await claim(`email_${key}`))) {
      const sent = await sendToAll(
        await emailsFor(affected),
        matchScheduleChangedEmail({ tournament, tid, match, change }),
      );
      logger.info('Match schedule change email sent', {
        mid,
        tid,
        sent,
        kind: change.kind,
        summary: change.summary,
      });
    }
    await notifyScheduleChange({
      registrations: affected,
      key,
      tournament,
      change,
      tid,
    });
  },
);

/// Detailed WhatsApp template first. If Meta has not approved it yet, the
/// existing schedule alert still goes out so players are not left in silence.
async function notifyScheduleChange({ registrations, key, tournament, change, tid }) {
  const detailed = await whatsappPeople(
    registrations,
    `wa_change_${key}`,
    wa.TEMPLATES.scheduleChange,
    (person) => wa.scheduleChangeParams(person, tournament, change),
    wa.tournamentUrlButtonPath(tid),
  );
  if (detailed) return detailed;
  return whatsappPeople(
    registrations,
    `wa_schedule_${key}`,
    wa.TEMPLATES.scheduleAlert,
    (person) => wa.playerTournamentVenueParams(person, tournament),
    wa.tournamentUrlButtonPath(tid),
  );
}

/// Watches only `status` so scoring a point does not invoke the function.
exports.emailMatchNext = onValueWritten(
  { ...triggerOptions, ref: `/${ROOT}/matches/{mid}/status` },
  async (event) => {
    if (event.data.after.val() !== 'live' || event.data.before.val() === 'live') return;
    if (!mailConfig()) return;

    const mid = event.params.mid;
    const after = (await event.data.after.ref.parent.get()).val();
    if (!after?.tournamentId) return;
    const tid = after.tournamentId;
    const [tournamentSnap, matches, registrations, alertsSnap] = await Promise.all([
      admin.database().ref(`${ROOT}/tournaments/${tid}`).get(),
      tournamentMatches(tid),
      tournamentRegistrations(tid),
      admin.database().ref(`${ROOT}/matchAlerts/${mid}`).get(),
    ]);
    const tournament = tournamentSnap.val();
    if (!tournament || tournament.isFriendly) return;
    const next = nextMatchOnCourt({ ...after, id: mid }, matches);
    if (next) await emailUpNext(tournament, tid, next, registrations);

    // Bell-icon watchers: free email when this match itself goes live.
    await emailMatchWatchers({
      mid,
      tid,
      tournament,
      match: { ...after, id: mid },
      alerts: alertsSnap.val() || {},
    });
  },
);

async function emailMatchWatchers({ mid, tid, tournament, match, alerts }) {
  const entries = Object.entries(alerts);
  if (!entries.length) return;
  if (!(await claim(`watch_live_${mid}`))) return;
  let sent = 0;
  for (const [uid, row] of entries) {
    const email = String(row?.email || '').trim();
    if (!isEmail(email)) continue;
    const message = matchWatchLiveEmail({
      tournament,
      match,
      tid,
      name: row?.name || '',
    });
    if (await sendOne(email, message)) sent++;
  }
  logger.info('Match watch emails sent', { mid, tid, sent, watchers: entries.length });
}

/// Every 15 minutes: day-before tournament reminder and ~1 hour before each
/// scheduled category start.
exports.emailReminders = onSchedule(
  { schedule: 'every 15 minutes', timeZone: 'Asia/Kolkata', region: 'asia-south1', timeoutSeconds: 300 },
  async () => {
    const db = admin.database();
    const snaps = await Promise.all(['upcoming', 'live'].map((status) =>
      db.ref(`${ROOT}/tournaments`).orderByChild('status').equalTo(status).get()));
    const now = Date.now();
    for (const snap of snaps) {
      for (const [tid, tournament] of Object.entries(snap.val() || {})) {
        for (const reminder of dueReminders(tournament, tid, now)) {
          if (reminder.kind === 'day') {
            if (mailConfig()) {
              await emailAllRegistered(tid, reminder.key,
                () => tournamentTomorrowEmail({ tournament, tid }));
            }
            const registrations = (await tournamentRegistrations(tid)).filter(isConfirmed);
            await whatsappPeople(
              registrations,
              `wa_${reminder.key}`,
              wa.TEMPLATES.matchdayTomorrow,
              (person) => wa.playerTournamentVenueParams(person, tournament),
              wa.tournamentUrlButtonPath(tid),
            );
          } else if (mailConfig()) {
            await emailAllRegistered(tid, reminder.key,
              () => categoryStartingEmail({ tournament, tid, ...reminder }),
              (r) => r.category === reminder.category);
          }
        }
      }
    }
  },
);

exports.emailOrganizerHostMessage = onValueCreated(
  { ...triggerOptions, ref: `/${ROOT}/hostThreads/{tid}/{playerId}/messages/{mid}` },
  async (event) => {
    const message = event.data.val();
    const tid = event.params.tid;
    const playerId = event.params.playerId;
    if (!message || message.from !== 'player' || !message.body) return;

    const tournament = (await admin.database().ref(`${ROOT}/tournaments/${tid}`).get()).val();
    if (!tournament) return;
    const registrations = await tournamentRegistrations(tid);
    const registered = registrations.some((registration) => registration && registration.userId === playerId);
    if (!registered) {
      logger.warn('Host message email skipped — sender is not registered', { tid, playerId });
      return;
    }
    const to = await userEmail(tournament.organizerId);
    if (!isEmail(to)) {
      logger.warn('Host message email skipped — organiser has no email', { tid });
      return;
    }
    if (!mailConfig()) {
      logger.warn('Email skipped — SMTP is not configured in functions/.env');
      return;
    }
    if (!(await claim(`hostmsg_${tid}_${playerId}_${event.params.mid}`))) return;
    const sent = await sendOne(to, hostMessageEmail({
      tournament,
      tid,
      playerName: message.authorName,
      body: message.body,
    }));
    logger.info('Host message email', { tid, playerId, sent });
  },
);

exports.emailWithdrawalNotice = onValueCreated(
  { ...triggerOptions, ref: `/${ROOT}/withdrawalNotices/{nid}` },
  async (event) => {
    const notice = event.data.val();
    if (!notice?.tournamentId || !notice?.playerId) return;
    const tid = notice.tournamentId;
    const tournament = (await admin.database().ref(`${ROOT}/tournaments/${tid}`).get()).val();
    if (!tournament) {
      logger.warn('Withdrawal email skipped — tournament missing', { tid });
      return;
    }
    if (!mailConfig()) {
      logger.warn('Email skipped — SMTP is not configured in functions/.env');
      return;
    }
    if (!(await claim(`withdraw_${tid}_${notice.playerId}_${event.params.nid}`))) return;

    const to = await userEmail(tournament.organizerId);
    if (!isEmail(to)) {
      logger.warn('Withdrawal email skipped — organiser has no email', { tid });
      return;
    }
    const sent = await sendOne(to, withdrawalEmail({
      tournament,
      tid,
      playerName: notice.playerName,
      category: notice.category,
    }));
    logger.info('Withdrawal email', { tid, playerId: notice.playerId, sent });
  },
);

function withdrawalAmountLabel(notice) {
  const paise = Number(notice?.amountPaidPaise) || 0;
  if (paise > 0) {
    const rupees = (paise / 100).toFixed(paise % 100 === 0 ? 0 : 2);
    return `₹${rupees}`;
  }
  if (String(notice?.paymentStatus || '') === 'free') return 'Free entry';
  return '';
}

/// Organiser Accept / Reject → notify the player (email + WhatsApp).
exports.emailWithdrawalDecision = onValueUpdated(
  { ...triggerOptions, ref: `/${ROOT}/withdrawalNotices/{nid}` },
  async (event) => {
    const before = event.data.before.val() || {};
    const after = event.data.after.val() || {};
    const status = String(after.status || '').toLowerCase();
    if (status !== 'accepted' && status !== 'rejected') return;
    if (String(before.status || 'pending').toLowerCase() === status) return;
    if (!after.tournamentId || !after.playerId) return;

    const tid = after.tournamentId;
    const nid = event.params.nid;
    if (!(await claim(`withdraw_decision_${nid}_${status}`))) return;

    const tournament =
      (await admin.database().ref(`${ROOT}/tournaments/${tid}`).get()).val() || {};
    const amountLabel = withdrawalAmountLabel(after);
    const playerName = after.playerName || 'Player';

    // Email
    if (mailConfig()) {
      let to = String(after.email || '').trim();
      if (!isEmail(to)) to = await userEmail(after.playerId);
      if (isEmail(to)) {
        const mail = status === 'accepted'
          ? withdrawalRefundApprovedEmail({
              tournament, tid, playerName, amountLabel,
            })
          : withdrawalRefundRejectedEmail({ tournament, tid, playerName });
        const sent = await sendOne(to, mail);
        logger.info('Withdrawal decision email', { tid, nid, status, sent });
      } else {
        logger.warn('Withdrawal decision email skipped — no player email', {
          tid, nid,
        });
      }
    }

    // WhatsApp (template must be APPROVED on Meta)
    if (!wa.waConfig()) {
      logger.warn('WhatsApp skipped — WHATSAPP_TOKEN is not set', {
        key: `wa_withdraw_${nid}`,
      });
      return;
    }
    const phone = wa.toWhatsAppNumber(after.phone);
    if (!phone) {
      logger.warn('WhatsApp skipped — no usable player phone', { tid, nid });
      return;
    }
    const template = status === 'accepted'
      ? wa.TEMPLATES.withdrawalRefundApproved
      : wa.TEMPLATES.withdrawalRefundRejected;
    const params = status === 'accepted'
      ? [
          playerName,
          tournament.name || 'your tournament',
          amountLabel || 'your entry fee',
        ]
      : [playerName, tournament.name || 'your tournament'];
    const ok = await wa.sendTemplateWithUrlButton(
      phone,
      template,
      params,
      wa.tournamentUrlButtonPath(tid),
    );
    logger.info('Withdrawal decision WhatsApp', {
      tid, nid, status, ok, template,
    });
  },
);

exports.emailAttendanceAbsent = onValueCreated(
  { ...triggerOptions, ref: `/${ROOT}/attendanceAbsences/{tid}/{aid}` },
  async (event) => {
    const notice = event.data.val();
    const tid = event.params.tid;
    if (!notice?.playerId) return;

    const tournament = (await admin.database().ref(`${ROOT}/tournaments/${tid}`).get()).val();
    if (!tournament || tournament.organizerId !== notice.authorId) {
      logger.warn('Absence email skipped — organiser mismatch', { tid });
      return;
    }
    if (!mailConfig()) {
      logger.warn('Email skipped — SMTP is not configured in functions/.env');
      return;
    }
    if (!(await claim(`absent_${tid}_${notice.playerId}_${event.params.aid}`))) return;

    const to = await userEmail(notice.playerId);
    if (!isEmail(to)) {
      logger.warn('Absence email skipped — player has no email', {
        tid,
        playerId: notice.playerId,
      });
      return;
    }
    const sent = await sendOne(to, attendanceAbsentEmail({
      tournament,
      tid,
      playerName: notice.playerName,
    }));
    logger.info('Absence email', { tid, playerId: notice.playerId, sent });
  },
);

exports.emailAnnouncement = onValueCreated(
  { ...triggerOptions, ref: `/${ROOT}/announcements/{tid}/{aid}` },
  async (event) => {
    const announcement = event.data.val();
    const tid = event.params.tid;
    if (!announcement?.body) return;
    const tournament = (await admin.database().ref(`${ROOT}/tournaments/${tid}`).get()).val();
    if (!tournament || tournament.organizerId !== announcement.authorId) return;

    const registrations = (await tournamentRegistrations(tid)).filter(isConfirmed);
    let sent = 0;
    if (!mailConfig()) {
      logger.warn('Email skipped — SMTP is not configured in functions/.env');
    } else if (await claim(`announce_${tid}_${event.params.aid}`)) {
      sent = await sendToAll(await emailsFor(registrations),
        announcementEmail({ tournament, tid, announcement }));
    }
    // Announcements reuse the schedule alert template (player / tournament / venue + Sports1 link).
    const waSent = await whatsappPeople(
      registrations,
      `wa_announce_${tid}_${event.params.aid}`,
      wa.TEMPLATES.scheduleAlert,
      (person) => wa.playerTournamentVenueParams(person, tournament),
      wa.tournamentUrlButtonPath(tid),
    );
    await event.data.ref.update({
      status: mailConfig() ? 'sent' : 'not_configured',
      sentCount: sent,
      whatsappSent: waSent,
    });
  },
);

/// 20 Oct 2026 only. 20:45 IST sends if the template is approved.
/// If it is not, 21:30 IST checks again. Either way the finished attempt
/// emails ashdubal4@gmail.com. Cloud Scheduler runs this with the laptop off.
const VENUE_NOTICE_TID = 'Thn2cz6oed4k9';
const VENUE_NOTICE_TEMPLATE = 'sports1_venue_date_notice';
const VENUE_NOTICE_STATUS_EMAIL = 'ashdubal4@gmail.com';

function istDateParts(date = new Date()) {
  const fmt = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Asia/Kolkata',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hourCycle: 'h23',
  });
  return Object.fromEntries(fmt.formatToParts(date).map((part) => [part.type, part.value]));
}

async function venueNoticeTemplateStatus() {
  const token = (process.env.WHATSAPP_TOKEN || '').trim();
  const waba = (process.env.WHATSAPP_BUSINESS_ACCOUNT_ID || '').trim();
  const version = (process.env.WHATSAPP_GRAPH_VERSION || 'v22.0').trim();
  if (!token || !waba) return 'MISSING_CONFIG';
  const url = `https://graph.facebook.com/${version}/${waba}/message_templates?name=${VENUE_NOTICE_TEMPLATE}`;
  const res = await fetch(url, { headers: { Authorization: `Bearer ${token}` } });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) return data?.error?.message || `HTTP_${res.status}`;
  const row = (data.data || []).find((item) => item.name === VENUE_NOTICE_TEMPLATE);
  return row?.status || 'MISSING';
}

function venueNoticeSchedule(schedule) {
  return {
    schedule,
    timeZone: 'Asia/Kolkata',
    region: 'asia-south1',
    timeoutSeconds: 300,
    memory: '256MiB',
  };
}

async function emailVenueNoticeStatus({ slot, templateStatus, lines, sent, failed, phones }) {
  const when = slot === '2130' ? '9:30 PM IST' : '8:45 PM IST';
  const text = [
    'Shuttle Fest 1.0 venue and date notice',
    `Checked at ${when} on 20 Oct 2026.`,
    `Template ${VENUE_NOTICE_TEMPLATE}: ${templateStatus}`,
    '',
    ...(lines.length ? lines : ['No WhatsApp messages were sent.']),
    '',
    `Sent ${sent} of ${phones}. Failed ${failed}.`,
    'Each phone number is only messaged once.',
  ].join('\n');
  const ref = admin.database().ref(`${ROOT}/mailLog/wa_venue_notice_status_email`);
  const existing = (await ref.get()).val();
  if (existing?.status === 'sent') return;
  const ok = await sendOne(VENUE_NOTICE_STATUS_EMAIL, {
    subject: `Shuttle Fest 1.0 WhatsApp notice — ${templateStatus}`,
    text,
    html: `<pre style="font-family:sans-serif">${text
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')}</pre>`,
  });
  if (ok) {
    await ref.set({ status: 'sent', at: Date.now(), slot, to: VENUE_NOTICE_STATUS_EMAIL });
  } else {
    logger.error('Venue notice status email failed', { slot });
  }
}

async function runVenueDateNotice(slot) {
  const ist = istDateParts();
  const logRef = admin.database().ref(`${ROOT}/mailLog/wa_venue_notice_run`);
  if (ist.year !== '2026' || ist.month !== '10' || ist.day !== '20') {
    logger.info('Venue notice skipped — outside 20 Oct 2026', ist);
    return;
  }
  const previous = (await logRef.get()).val() || {};
  if (slot === '2130' && previous.completed === true) {
    logger.info('Venue notice 9:30 PM skipped — 8:45 PM already finished');
    return;
  }
  const templateStatus = String(await venueNoticeTemplateStatus()).slice(0, 180);
  await logRef.update({
    lastSlot: slot,
    checkedAt: Date.now(),
    templateStatus,
  });
  if (templateStatus !== 'APPROVED') {
    await logRef.child(`attempts/${slot}`).set({
      templateStatus,
      sent: 0,
      failed: 0,
      at: Date.now(),
    });
    logger.warn('Venue notice not sent — template not approved', { slot, templateStatus });
    if (slot === '2130') {
      await emailVenueNoticeStatus({
        slot,
        templateStatus,
        lines: ['Template was still not approved at 9:30 PM IST. WhatsApp was not sent.'],
        sent: 0,
        failed: 0,
        phones: 0,
      });
    }
    return;
  }
  if (!wa.waConfig()) {
    await logRef.update({ templateStatus: 'MISSING_SEND_CONFIG', completed: true });
    await emailVenueNoticeStatus({
      slot,
      templateStatus: 'MISSING_SEND_CONFIG',
      lines: ['WhatsApp is not configured on the server, so nothing was sent.'],
      sent: 0,
      failed: 0,
      phones: 0,
    });
    return;
  }
  const registrations = (await tournamentRegistrations(VENUE_NOTICE_TID)).filter(isConfirmed);
  const people = wa.recipientsFrom(registrations);
  const lines = [];
  let sent = 0;
  let failed = 0;
  for (const person of people) {
    const suffix = String(person.phone).slice(-4);
    const ref = admin.database().ref(`${ROOT}/mailLog/${safeKey(`wa_venue_notice_${person.phone}`)}`);
    const lock = await ref.transaction((existing) => {
      if (existing?.status === 'sent') return;
      if (
        existing?.status === 'sending' &&
        Number(existing.at || 0) > Date.now() - 2 * 60 * 1000
      ) {
        return;
      }
      return { status: 'sending', at: Date.now(), name: person.name };
    });
    if (!lock.committed) {
      lines.push(`${person.name} ••••${suffix} already sent`);
      continue;
    }
    const ok = await wa.sendTemplate(person.phone, VENUE_NOTICE_TEMPLATE, [person.name]);
    if (ok) {
      sent++;
      lines.push(`${person.name} ••••${suffix} sent`);
      await ref.update({ status: 'sent', at: Date.now() });
    } else {
      failed++;
      lines.push(`${person.name} ••••${suffix} failed`);
      await ref.set({ status: 'failed', at: Date.now(), name: person.name });
    }
  }
  await logRef.update({
    sent,
    failed,
    phones: people.length,
    finishedAt: Date.now(),
    completed: true,
  });
  await logRef.child(`attempts/${slot}`).set({
    templateStatus,
    sent,
    failed,
    phones: people.length,
    at: Date.now(),
  });
  await emailVenueNoticeStatus({
    slot,
    templateStatus,
    lines,
    sent,
    failed,
    phones: people.length,
  });
  logger.info('Venue notice WhatsApp finished', { slot, sent, failed, phones: people.length });
}

exports.whatsappVenueDateNotice = onSchedule(
  venueNoticeSchedule('45 20 20 10 *'),
  () => runVenueDateNotice('2045'),
);

exports.whatsappVenueDateNotice2130 = onSchedule(
  venueNoticeSchedule('30 21 20 10 *'),
  () => runVenueDateNotice('2130'),
);

/// About 30 minutes before a match, message only the players in it.
exports.whatsappMatchReminders = onSchedule(
  { schedule: 'every 5 minutes', timeZone: 'Asia/Kolkata', region: 'asia-south1', timeoutSeconds: 300 },
  async () => {
    if (!wa.waConfig()) return;
    const db = admin.database();
    const snaps = await Promise.all(['upcoming', 'live'].map((status) =>
      db.ref(`${ROOT}/tournaments`).orderByChild('status').equalTo(status).get()));
    const now = Date.now();
    for (const snap of snaps) {
      for (const [tid, tournament] of Object.entries(snap.val() || {})) {
        if (tournament.isFriendly) continue;
        const matches = wa.matchesDueForReminder(await tournamentMatches(tid), now);
        if (!matches.length) continue;
        const registrations = (await tournamentRegistrations(tid)).filter(isConfirmed);
        for (const match of matches) {
          const players = registrationsInMatch(match, registrations);
          await whatsappPeople(
            players,
            `wa_match30_${match.id}`,
            wa.TEMPLATES.matchUrgent30min,
            (person) => wa.playerTournamentVenueParams(person, tournament),
            wa.liveUrlButtonPath(tid),
          );
        }
      }
    }
  },
);
