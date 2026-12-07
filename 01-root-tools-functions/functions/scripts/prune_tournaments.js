#!/usr/bin/env node
/**
 * Keep only the Shuttle Fest tournament (and related rows) in production RTDB.
 *
 *   GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json \
 *     node functions/scripts/prune_tournaments.js --dry-run
 *
 *   GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json \
 *     node functions/scripts/prune_tournaments.js --apply
 */
'use strict';

const admin = require('firebase-admin');

const ROOT = 'v1';
const DB_URL =
  'https://sportsone-f3648-default-rtdb.asia-southeast1.firebasedatabase.app';

const KEEP_ID = (process.env.SHUTTLE_FEST_ID || 'Thn2cz6oed4k9').trim();
const KEEP_NAME_RE = /shuttle\s*fest/i;

const apply = process.argv.includes('--apply');
const dryRun = !apply || process.argv.includes('--dry-run');

function normName(name) {
  return String(name || '')
    .toLowerCase()
    .replace(/\s+/g, ' ')
    .trim();
}

async function main() {
  if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
    console.error('Set GOOGLE_APPLICATION_CREDENTIALS to a Firebase service account JSON.');
    process.exit(1);
  }

  admin.initializeApp({ databaseURL: DB_URL });
  const db = admin.database().ref(ROOT);

  const tournamentsSnap = await db.child('tournaments').get();
  const tournaments = tournamentsSnap.val() || {};
  const ids = Object.keys(tournaments);

  let keepId = KEEP_ID;
  if (!tournaments[keepId]) {
    const byName = ids.find((id) => KEEP_NAME_RE.test(tournaments[id]?.name || ''));
    if (byName) keepId = byName;
  }
  if (!tournaments[keepId]) {
    console.error('Could not find Shuttle Fest tournament. Existing:', ids);
    process.exit(1);
  }

  const deleteTournamentIds = ids.filter((id) => id !== keepId);
  console.log(`Keeping: ${keepId} — ${tournaments[keepId].name}`);
  console.log(`Removing tournaments (${deleteTournamentIds.length}):`, deleteTournamentIds);

  const matchesSnap = await db.child('matches').get();
  const matches = matchesSnap.val() || {};
  const deleteMatchIds = Object.keys(matches).filter(
    (mid) => (matches[mid]?.tournamentId || '') !== keepId,
  );

  const regsSnap = await db.child('registrations').get();
  const registrations = regsSnap.val() || {};
  const deleteRegIds = Object.keys(registrations).filter(
    (rid) => (registrations[rid]?.tournamentId || '') !== keepId,
  );

  const withdrawalSnap = await db.child('withdrawalNotices').get();
  const withdrawals = withdrawalSnap.val() || {};
  const deleteWithdrawalIds = Object.keys(withdrawals).filter(
    (wid) => (withdrawals[wid]?.tournamentId || '') !== keepId,
  );

  const updates = {};
  for (const id of deleteTournamentIds) {
    updates[`tournaments/${id}`] = null;
    updates[`announcements/${id}`] = null;
    updates[`attendanceAbsences/${id}`] = null;
    updates[`hostThreads/${id}`] = null;
  }
  for (const id of deleteMatchIds) {
    updates[`matches/${id}`] = null;
    updates[`matchAlerts/${id}`] = null;
  }
  for (const id of deleteRegIds) updates[`registrations/${id}`] = null;
  for (const id of deleteWithdrawalIds) updates[`withdrawalNotices/${id}`] = null;

  const inboxSnap = await db.child('organizerInbox').get();
  const inbox = inboxSnap.val() || {};
  for (const [organizerId, byTournament] of Object.entries(inbox)) {
    if (!byTournament || typeof byTournament !== 'object') continue;
    for (const tid of Object.keys(byTournament)) {
      if (tid !== keepId) updates[`organizerInbox/${organizerId}/${tid}`] = null;
    }
  }

  console.log('Summary:', {
    tournaments: deleteTournamentIds.length,
    matches: deleteMatchIds.length,
    registrations: deleteRegIds.length,
    withdrawals: deleteWithdrawalIds.length,
    patchKeys: Object.keys(updates).length,
  });

  if (dryRun) {
    console.log('Dry run only — pass --apply to write.');
    return;
  }

  await db.update(updates);
  console.log('Done.');
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});