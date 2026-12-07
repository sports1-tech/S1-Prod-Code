const test = require('node:test');
const assert = require('node:assert/strict');

const {
  categoryLabel,
  formatDateTime,
  formatDateRange,
  rupees,
  registrationEmails,
  registrationsInMatch,
  nextMatchOnCourt,
  scheduleFingerprint,
  registrationConfirmedEmail,
  announcementEmail,
  attendanceAbsentEmail,
  hostMessageEmail,
  dueReminders,
} = require('../mail');

test('category labels read naturally', () => {
  assert.equal(categoryLabel('mensDoubles'), "Men's Doubles");
  assert.equal(categoryLabel('womensSingles'), "Women's Singles");
  assert.equal(categoryLabel('u15BoysSingles'), 'U15 Boys Singles');
  assert.equal(categoryLabel('mixedDoubles'), 'Mixed Doubles');
});

test('dates are shown in IST', () => {
  assert.equal(formatDateTime('2026-10-05T09:30:00.000'), 'Mon, 5 Oct 2026, 9:30 AM');
  assert.equal(formatDateTime('2026-10-05T04:00:00.000Z'), 'Mon, 5 Oct 2026, 9:30 AM');
  assert.equal(formatDateRange('2026-10-05T09:00:00', '2026-10-05T18:00:00'), 'Mon, 5 Oct 2026');
  assert.equal(rupees(51180), '₹511.80');
  assert.equal(rupees(50000), '₹500');
});

test('recipient emails are validated and deduped by caller', () => {
  const reg = { kyc: { email: 'A@x.com' }, partnerEmail: 'bad-email' };
  assert.deepEqual(registrationEmails(reg, 'a@x.com'), ['a@x.com', 'a@x.com']);
  assert.deepEqual(registrationEmails({ partnerEmail: 'p@y.in' }, null), ['p@y.in']);
  assert.deepEqual(registrationEmails({ partnerEmail: 'p@y.in' }, null, { includePartner: false }), []);
});

test('match players are matched to registrations by name and category', () => {
  const regs = [
    { playerName: 'Rahul Shah', partnerName: 'Amit K', category: 'mensDoubles' },
    { playerName: 'Rahul Shah', category: 'mensSingles' },
    { playerName: 'Someone Else', category: 'mensDoubles' },
  ];
  const match = { teamA: 'Rahul Shah / Amit K', teamB: 'X / Y', category: 'mensDoubles' };
  assert.deepEqual(registrationsInMatch(match, regs), [regs[0]]);
});

test('next match on the same court skips undecided fixtures', () => {
  const live = { id: 'm1', tournamentId: 't', court: 'Court 1' };
  const matches = [
    { id: 'm2', tournamentId: 't', court: 'Court 1', status: 'upcoming', teamA: 'TBD', teamB: 'B', fixtureOrder: 1 },
    { id: 'm3', tournamentId: 't', court: 'Court 1', status: 'upcoming', teamA: 'A', teamB: 'B', fixtureOrder: 3 },
    { id: 'm4', tournamentId: 't', court: 'Court 1', status: 'upcoming', teamA: 'C', teamB: 'D', fixtureOrder: 2 },
    { id: 'm5', tournamentId: 't', court: 'Court 2', status: 'upcoming', teamA: 'E', teamB: 'F', fixtureOrder: 0 },
  ];
  assert.equal(nextMatchOnCourt(live, matches).id, 'm4');
  assert.equal(nextMatchOnCourt({ ...live, court: '' }, matches), null);
});

test('schedule fingerprint changes only when timings or venue change', () => {
  const t = { start: '2026-10-05', end: '2026-10-06', location: 'Hall, Mumbai', name: 'Open' };
  assert.equal(scheduleFingerprint(t), scheduleFingerprint({ ...t, name: 'Renamed' }));
  assert.notEqual(scheduleFingerprint(t), scheduleFingerprint({ ...t, start: '2026-10-07' }));
});

test('reminders fire the day before and about an hour before a category', () => {
  const t = {
    status: 'upcoming',
    start: '2026-10-10T08:00:00.000',
    categorySchedule: [
      { category: 'mensSingles', startsAt: '2026-10-10T08:00:00.000' },
      { category: 'womensSingles', startsAt: '2026-10-10T11:00:00.000' },
    ],
  };
  const at = (iso) => require('../mail').istEpoch(iso);
  assert.deepEqual(dueReminders(t, 't1', at('2026-10-09T07:00:00')).map((r) => r.kind), []);
  assert.deepEqual(dueReminders(t, 't1', at('2026-10-09T09:00:00')).map((r) => r.kind), ['day']);
  const hourBefore = dueReminders(t, 't1', at('2026-10-10T07:10:00'));
  assert.deepEqual(hourBefore.map((r) => r.kind), ['day', 'category']);
  assert.equal(hourBefore[1].category, 'mensSingles');
  assert.deepEqual(dueReminders({ ...t, status: 'live' }, 't1', at('2026-10-10T10:15:00')).map((r) => r.category), ['womensSingles']);
  assert.deepEqual(dueReminders({ ...t, isFriendly: true }, 't1', at('2026-10-10T07:10:00')), []);
});

test('certificate code matches the app and each person gets one PDF', async () => {
  const { certificateCode, certificateRecipients, buildCertificatePdf } = require('../certificate');
  assert.match(certificateCode('uid1', 't1'), /^SP1-[0-9A-Z]{6}$/);
  assert.equal(certificateCode('uid1', 't1'), certificateCode('uid1', 't1'));
  const people = certificateRecipients([
    { userId: 'u1', playerName: 'Rahul', category: 'mensSingles', kyc: { email: 'r@x.com' } },
    { userId: 'u1', playerName: 'Rahul', category: 'mensDoubles', kyc: { email: 'r@x.com' }, partnerName: 'Amit', partnerEmail: 'a@x.com' },
    { userId: 'u2', playerName: 'Priya', category: 'womensSingles' },
  ], 't1', { u2: 'p@x.com' });
  assert.deepEqual(people.map((p) => [p.email, p.playerName, p.categories]), [
    ['r@x.com', 'Rahul', "Men's Singles · Men's Doubles"],
    ['a@x.com', 'Amit', "Men's Doubles"],
    ['p@x.com', 'Priya', "Women's Singles"],
  ]);
  const pdf = await buildCertificatePdf({ ...people[0], tournamentName: 'Mumbai Open', issuedOn: '5 Oct 2026', place: 'Khar Gymkhana, Mumbai' });
  assert.equal(pdf.subarray(0, 4).toString(), '%PDF');
});

test('emails escape user content', () => {
  const mail = announcementEmail({
    tournament: { name: 'Open', organizerName: 'Org' },
    tid: 't1',
    announcement: { title: 'Venue <change>', body: '<script>x</script>' },
  });
  assert.ok(!mail.html.includes('<script>'));
  assert.ok(mail.html.includes('&lt;script&gt;'));
  assert.equal(mail.subject, 'Venue <change> · Open');

  const receipt = registrationConfirmedEmail({
    tournament: { name: 'Open' },
    tid: 't1',
    registration: { playerName: 'Rahul', category: 'mensSingles', paymentStatus: 'paid', paymentId: 'pay_1' },
    payment: { amountPaise: 51180, orderId: 'order_1' },
  });
  assert.ok(receipt.text.includes('Amount paid: ₹511.80'));
  assert.ok(receipt.text.includes('Order ID: order_1'));
});

test('organiser inbox email points at the manage page', () => {
  const mail = hostMessageEmail({
    tournament: { name: 'Weekend Shuttle' },
    tid: 'T0005',
    playerName: 'Rahul <b>',
    body: 'Which court is the final on?',
  });
  assert.equal(mail.subject, 'New message from Rahul <b> · Weekend Shuttle');
  assert.ok(mail.html.includes('Rahul &lt;b&gt;'));
  assert.ok(mail.html.includes('/organizer/manage/T0005?inbox=1'));
  assert.ok(mail.html.includes('Which court is the final on?'));
  assert.ok(mail.text.includes('Open your inbox:'));
  assert.ok(mail.html.includes('you organise a tournament'));
});

test('absence email asks the player to report', () => {
  const mail = attendanceAbsentEmail({
    tournament: { name: 'Pune Open', location: 'Balewadi Stadium' },
    tid: 't1',
    playerName: 'Rahul Shah',
  });
  assert.match(mail.subject, /Marked absent/);
  assert.match(mail.text, /marked absent for Pune Open organised at Balewadi Stadium/i);
  assert.match(mail.text, /Please report as soon as possible/i);
});
