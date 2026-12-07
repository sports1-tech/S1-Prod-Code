const test = require('node:test');
const assert = require('node:assert/strict');

const {
  describeMatchScheduleChange,
  describeTournamentScheduleChange,
} = require('../schedule_change');
const { registrationsInMatch, matchScheduleChangedEmail, scheduleEmail } = require('../mail');
const { scheduleChangeParams, TEMPLATES } = require('../whatsapp');

function match(overrides) {
  return {
    id: 'M1',
    tournamentId: 'T1',
    status: 'upcoming',
    teamA: 'Arjun Desai',
    teamB: 'Rohan Mehta',
    category: 'mensSingles',
    round: 'Round 1',
    court: 'Court 1',
    startTime: '2026-10-05T09:00:00.000',
    scheduleSlotMinutes: 40,
    scheduleFixed: true,
    ...overrides,
  };
}

test('a score update does not look like a schedule change', () => {
  const before = match();
  const after = match({ scoreA: 11, scoreB: 7 });
  assert.equal(describeMatchScheduleChange(before, after), null);
});

test('draft timetable edits stay quiet', () => {
  const before = match({ scheduleFixed: false, court: 'Court 1' });
  const after = match({ scheduleFixed: false, court: 'Court 4', startTime: '2026-10-05T11:00:00.000' });
  assert.equal(describeMatchScheduleChange(before, after), null);
});

test('moving an official match highlights the old and new slot', () => {
  const change = describeMatchScheduleChange(
    match(),
    match({ court: 'Court 3', startTime: '2026-10-05T10:15:00.000' }),
  );
  assert.equal(change.kind, 'moved');
  assert.match(change.summary, /Court: Court 1 → Court 3/);
  assert.match(change.summary, /9:00 AM → .*10:15 AM/);
  assert.match(change.was, /Court 1/);
  assert.match(change.was, /9:00 AM/);
  assert.match(change.now, /Court 3/);
  assert.match(change.now, /10:15 AM/);
  assert.match(change.matchLabel, /Men's Singles/);
  assert.match(change.matchLabel, /Arjun Desai vs Rohan Mehta/);
});

test('seconds inside the same minute are not a new time', () => {
  const change = describeMatchScheduleChange(
    match({ startTime: '2026-10-05T09:00:05.000' }),
    match({ startTime: '2026-10-05T09:00:50.000' }),
  );
  assert.equal(change, null);
});

test('a longer match is called out even when the start stays put', () => {
  const change = describeMatchScheduleChange(
    match({ scheduleSlotMinutes: 40 }),
    match({ scheduleSlotMinutes: 45 }),
  );
  assert.match(change.summary, /Duration: 40 min → 45 min/);
  assert.match(change.was, /40 min/);
  assert.match(change.now, /45 min/);
});

test('confirming an already placed match tells the player it is official', () => {
  const change = describeMatchScheduleChange(
    match({ scheduleFixed: false }),
    match({ scheduleFixed: true }),
  );
  assert.equal(change.kind, 'confirmed');
  assert.equal(change.was, 'Not yet confirmed');
  assert.match(change.now, /Court 1/);
  assert.match(change.now, /9:00 AM/);
});

test('the first official court is shown against not scheduled', () => {
  const change = describeMatchScheduleChange(
    match({ scheduleFixed: false, court: '' }),
    match({ scheduleFixed: true, court: 'Court 2' }),
  );
  assert.equal(change.kind, 'moved');
  assert.equal(change.was, 'Not scheduled');
  assert.match(change.now, /Court 2/);
});

test('byes, unfinished names, and finished matches are skipped', () => {
  assert.equal(describeMatchScheduleChange(match(), match({ teamB: 'BYE', court: 'Court 2' })), null);
  assert.equal(describeMatchScheduleChange(match(), match({ teamA: 'Winner of M2', court: 'Court 2' })), null);
  assert.equal(describeMatchScheduleChange(match(), match({ status: 'live', court: 'Court 2' })), null);
  assert.equal(describeMatchScheduleChange(null, match()), null);
});

test('only the players in that match are the audience', () => {
  const moved = match({
    category: 'mensDoubles',
    teamA: 'Arjun Desai / Rohan Mehta',
    teamB: 'Neel Joshi / Kabir Shah',
    court: 'Court 2',
  });
  const regs = [
    { playerName: 'Arjun Desai', partnerName: 'Rohan Mehta', category: 'mensDoubles', userId: 'a' },
    { playerName: 'Arjun Desai', category: 'mensSingles', userId: 'a-singles' },
    { playerName: 'Neel Joshi', partnerName: 'Kabir Shah', category: 'mensDoubles', userId: 'n' },
    { playerName: 'Other Player', category: 'mensDoubles', userId: 'o' },
  ];
  assert.deepEqual(
    registrationsInMatch(moved, regs).map((r) => r.userId),
    ['a', 'n'],
  );
});

test('the email and WhatsApp copy both show the previous and updated slot', () => {
  const before = match();
  const after = match({ court: 'Court 3', startTime: '2026-10-05T10:15:00.000' });
  const change = describeMatchScheduleChange(before, after);
  const email = matchScheduleChangedEmail({
    tournament: { name: 'Mumbai Open' },
    tid: 'T1',
    match: after,
    change,
  });
  assert.match(email.subject, /Schedule changed/);
  assert.match(email.text, /Previous: Court 1/);
  assert.match(email.text, /Updated: Court 3/);
  assert.match(email.text, /10:15 AM/);
  assert.match(email.html, /Court 3/);

  const params = scheduleChangeParams(
    { name: 'Arjun Desai' },
    { name: 'Mumbai Open' },
    change,
  );
  assert.equal(params.length, 5);
  assert.equal(params[0], 'Arjun Desai');
  assert.equal(params[1], 'Mumbai Open');
  assert.match(params[3], /Court 1/);
  assert.match(params[4], /Court 3/);
  assert.equal(TEMPLATES.scheduleChange, 'sports1_schedule_change');
});

test('a tournament date and category start are listed as a change', () => {
  const before = {
    start: '2026-10-05T09:00:00.000',
    end: '2026-10-05T22:00:00.000',
    location: 'Hall A',
    categorySchedule: {
      ms: { category: 'mensSingles', startsAt: '2026-10-05T09:00:00.000' },
    },
  };
  const after = {
    ...before,
    end: '2026-10-06T22:00:00.000',
    categorySchedule: {
      ms: { category: 'mensSingles', startsAt: '2026-10-05T11:00:00.000' },
    },
  };
  const change = describeTournamentScheduleChange(before, after);
  assert.match(change.summary, /Dates:/);
  assert.match(change.summary, /Men's Singles: .*9:00 AM → .*11:00 AM/);
  const email = scheduleEmail({
    tournament: { ...after, name: 'Mumbai Open' },
    tid: 'T1',
    change,
  });
  assert.match(email.text, /What changed:/);
  assert.match(email.text, /11:00 AM/);
});

test('renaming a tournament is not a schedule change', () => {
  const t = { start: '2026-10-05T09:00:00.000', end: '2026-10-05T22:00:00.000', location: 'Hall', name: 'Open' };
  assert.equal(describeTournamentScheduleChange(t, { ...t, name: 'Renamed' }), null);
});
