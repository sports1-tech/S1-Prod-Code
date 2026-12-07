const test = require('node:test');
const assert = require('node:assert/strict');

const {
  TEMPLATES,
  KEEP_TEMPLATE_NAMES,
  toWhatsAppNumber,
  sanitizeParam,
  templateBodyWithUrlButton,
  recipientsFrom,
  opponentFor,
  matchesDueForReminder,
  playerTournamentVenueParams,
  tournamentUrlButtonPath,
  liveUrlButtonPath,
  profileUrlButtonPath,
  groupInviteLink,
  registrationHasClosed,
} = require('../whatsapp');

test('Indian numbers become WhatsApp recipients', () => {
  assert.equal(toWhatsAppNumber('9876543210'), '919876543210');
  assert.equal(toWhatsAppNumber('+91 98765 43210'), '919876543210');
  assert.equal(toWhatsAppNumber('09876543210'), '919876543210');
  assert.equal(toWhatsAppNumber('12345'), null);
  assert.equal(toWhatsAppNumber(''), null);
});

test('template text is a single safe line', () => {
  assert.equal(sanitizeParam('  Court 1\nis closed  '), 'Court 1 is closed');
  assert.equal(sanitizeParam('   '), '—');
});

test('opted-out players and duplicate numbers are skipped', () => {
  const people = recipientsFrom([
    { playerName: 'Rahul', kyc: { phone: '9876543210', whatsappUpdates: true } },
    { playerName: 'Rahul', kyc: { phone: '9876543210', whatsappUpdates: true }, partnerPhone: '9123456780', partnerName: 'Amit' },
    { playerName: 'Neha', kyc: { phone: '9000000000', whatsappUpdates: false } },
  ]);
  assert.deepEqual(people.map((p) => p.phone), ['919876543210', '919123456780']);
  assert.equal(people[1].name, 'Amit');
});

test('each player is told their own opponent', () => {
  const match = { teamA: 'Rahul', teamB: 'Amit Shah', category: 'mensSingles', court: 'Court 2', startTime: '2026-10-05T11:00:00.000Z' };
  assert.equal(opponentFor('Rahul', match), 'Amit Shah');
  assert.equal(opponentFor('Amit Shah', match), 'Rahul');
});

test('only matches about 30 minutes away are due', () => {
  const now = Date.parse('2026-10-05T10:00:00.000Z');
  const due = matchesDueForReminder([
    { id: 'soon', status: 'upcoming', teamA: 'A', teamB: 'B', startTime: '2026-10-05T10:30:00.000Z' },
    { id: 'later', status: 'upcoming', teamA: 'A', teamB: 'B', startTime: '2026-10-05T12:00:00.000Z' },
    { id: 'tbd', status: 'upcoming', teamA: 'TBD', teamB: 'B', startTime: '2026-10-05T10:30:00.000Z' },
    { id: 'live', status: 'live', teamA: 'A', teamB: 'B', startTime: '2026-10-05T10:30:00.000Z' },
  ], now);
  assert.deepEqual(due.map((m) => m.id), ['soon']);
});

test('group invite accepts only a WhatsApp group link', () => {
  const link = 'https://chat.whatsapp.com/AbC123xyz';
  assert.equal(groupInviteLink({ whatsappGroupUrl: link }), link);
  assert.equal(groupInviteLink({ whatsappGroupUrl: 'https://example.com' }), '');
  assert.equal(registrationHasClosed({ registrationCloses: '2026-10-05T10:00:00.000Z' }, Date.parse('2026-10-05T10:05:00.000Z')), true);
});

test('kept templates are the Sports1 URL-button set', () => {
  assert.deepEqual([...KEEP_TEMPLATE_NAMES].sort(), [
    'sports1_draws_live',
    'sports1_ecertificate_ready',
    'sports1_match_urgent_30min',
    'sports1_matchday_tomorrow',
    'sports1_registration_welcome',
    'sports1_schedule_alert_v2',
    'sports1_schedule_change',
    'sports1_withdrawal_refund_no',
    'sports1_withdrawal_refund_ok',
  ]);
  assert.equal(TEMPLATES.registrationWelcome, 'sports1_registration_welcome');
  assert.equal(TEMPLATES.eCertificateReady, 'sports1_ecertificate_ready');
  assert.equal(tournamentUrlButtonPath('T0005'), 'tournament/T0005');
  assert.equal(liveUrlButtonPath('T0005'), 'live/T0005');
  assert.equal(profileUrlButtonPath(), 'profile');
  const params = playerTournamentVenueParams(
    { name: 'Priya' },
    { name: 'Bash', location: 'Smash Club' },
  );
  assert.deepEqual(params, ['Priya', 'Bash', 'Smash Club']);
  const body = templateBodyWithUrlButton(
    TEMPLATES.drawsLive,
    params,
    tournamentUrlButtonPath('T0005'),
  );
  assert.equal(body.template.components.length, 2);
  assert.equal(body.template.components[1].sub_type, 'url');
  assert.equal(body.template.components[1].parameters[0].text, 'tournament/T0005');
});
