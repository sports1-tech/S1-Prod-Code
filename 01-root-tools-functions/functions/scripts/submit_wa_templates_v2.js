#!/usr/bin/env node
/**
 * Submit Sports1 WhatsApp message templates to Meta for approval.
 *
 * Usage (from repo root or functions/):
 *   node functions/scripts/submit_wa_templates_v2.js
 *
 * Requires functions/.env: WHATSAPP_TOKEN, WHATSAPP_BUSINESS_ACCOUNT_ID
 * Never prints the token.
 */
'use strict';

const fs = require('fs');
const path = require('path');

function loadEnv(file) {
  if (!fs.existsSync(file)) return;
  for (const line of fs.readFileSync(file, 'utf8').split('\n')) {
    const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*?)\s*$/);
    if (!m) continue;
    if (process.env[m[1]] !== undefined) continue;
    let v = m[2];
    if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) {
      v = v.slice(1, -1);
    }
    process.env[m[1]] = v;
  }
}

loadEnv(path.join(__dirname, '..', '.env'));

const TOKEN = (process.env.WHATSAPP_TOKEN || '').trim();
const WABA = (process.env.WHATSAPP_BUSINESS_ACCOUNT_ID || '').trim();
const VERSION = (process.env.WHATSAPP_GRAPH_VERSION || 'v22.0').trim();

if (!TOKEN || !WABA) {
  console.error('Missing WHATSAPP_TOKEN or WHATSAPP_BUSINESS_ACCOUNT_ID in functions/.env');
  process.exit(1);
}

/** @type {Array<{name: string, category: string, body: string, examples: string[], buttonPathExample: string, buttonText: string}>} */
const TEMPLATES = [
  {
    name: 'sports1_registration_welcome',
    category: 'UTILITY',
    buttonText: 'Open Sports1',
    buttonPathExample: 'tournament/demo-open-2026',
    // {{1}} player  {{2}} tournament  {{3}} venue
    body:
      'Hi {{1}},\n\n' +
      'Welcome to the game! You are officially registered for *{{2}}*.\n' +
      'Venue: {{3}}\n\n' +
      'Get ready to play, compete and connect!\n' +
      'Stay tuned for the latest updates on Sports1.\n\n' +
      'For more details visit sports1.co.in',
    examples: ['Rahul Sharma', 'Mumbai Open 2026', 'Andheri Sports Complex'],
  },
  {
    name: 'sports1_draws_live',
    category: 'UTILITY',
    buttonText: 'View draws',
    buttonPathExample: 'tournament/demo-open-2026',
    // Meta rejects leading/trailing variables — keep text after {{3}}.
    body:
      'Hi {{1}},\n\n' +
      'The draws for *{{2}}* are now LIVE!\n\n' +
      'Check your draw and get ready to compete.\n' +
      'Venue: {{3}}.\n\n' +
      'See you on court!\n\n' +
      'For more details visit sports1.co.in',
    examples: ['Priya Patel', 'Mumbai Open 2026', 'Andheri Sports Complex'],
  },
  {
    name: 'sports1_matchday_tomorrow',
    category: 'UTILITY',
    buttonText: 'Open Sports1',
    buttonPathExample: 'tournament/demo-open-2026',
    body:
      'Hi {{1}},\n\n' +
      'ATTENTION PLAYERS!\n' +
      'Tomorrow is MATCH DAY for *{{2}}*!\n' +
      'Venue: {{3}}\n\n' +
      'Get ready to compete. Come prepared, stay focused, and bring your best game to the court.\n\n' +
      'Important update: The match schedule and fixtures will be released by this evening. Stay tuned for further updates.\n\n' +
      'All the best to everyone!\n\n' +
      'For more details visit sports1.co.in',
    examples: ['Aryan Mehta', 'Mumbai Open 2026', 'Andheri Sports Complex'],
  },
  {
    name: 'sports1_schedule_alert_v2',
    category: 'UTILITY',
    buttonText: 'View schedule',
    buttonPathExample: 'tournament/demo-open-2026',
    body:
      'Hi {{1}},\n\n' +
      'Match Schedule Alert for *{{2}}*.\n\n' +
      'Please check schedule and fixtures on Sports1.\n' +
      'Venue: {{3}}\n\n' +
      'Kindly go through your fixture and report at the venue on time as per your assigned slot.\n\n' +
      'For more details visit sports1.co.in',
    examples: ['Neha Kapoor', 'Mumbai Open 2026', 'Andheri Sports Complex'],
  },
  {
    name: 'sports1_match_urgent_30min',
    category: 'UTILITY',
    buttonText: 'Open match',
    buttonPathExample: 'live/demo-open-2026',
    body:
      'URGENT MATCH ALERT!\n\n' +
      'Hi {{1}}, your match for *{{2}}* is in 30 minutes!\n' +
      'Venue: {{3}}\n\n' +
      'Please REPORT AT THE REFEREE DESK IMMEDIATELY for match reporting and further instructions.\n\n' +
      'Do not delay. Report on time to avoid delays in the tournament schedule.\n' +
      'Stay ready. Stay focused. Good luck!\n\n' +
      'For more details visit sports1.co.in',
    examples: ['Om Desai', 'Mumbai Open 2026', 'Andheri Sports Complex'],
  },
  {
    name: 'sports1_withdrawal_refund_ok',
    category: 'UTILITY',
    buttonText: 'Open Sports1',
    buttonPathExample: 'tournament/demo-open-2026',
    body:
      'Hi {{1}},\n\n' +
      'Your withdrawal from *{{2}}* has been accepted.\n\n' +
      'Your refund of {{3}} has been approved and will reach you shortly as per the organiser\'s payment method.\n\n' +
      'For more details visit sports1.co.in',
    examples: ['Rahul Sharma', 'Mumbai Open 2026', '₹500'],
  },
  {
    name: 'sports1_withdrawal_refund_no',
    category: 'UTILITY',
    buttonText: 'Open Sports1',
    buttonPathExample: 'tournament/demo-open-2026',
    body:
      'Hi {{1}},\n\n' +
      'Your withdrawal refund request for *{{2}}* was not approved by the organiser.\n\n' +
      'Please contact the organiser from the tournament page on Sports1 if you need more details.\n\n' +
      'For more details visit sports1.co.in',
    examples: ['Priya Patel', 'Mumbai Open 2026'],
  },
  {
    name: 'sports1_ecertificate_ready',
    category: 'UTILITY',
    buttonText: 'View e-certificate',
    buttonPathExample: 'profile',
    // {{1}} player  {{2}} tournament  {{3}} venue
    body:
      'Hi {{1}},\n\n' +
      '*{{2}}* is complete — thank you for playing!\n\n' +
      'Your e-certificate of participation is ready on your Sports1 profile under My certificates.\n' +
      'Venue: {{3}}\n\n' +
      'Open Sports1 to view and download your certificate.\n\n' +
      'For more details visit sports1.co.in',
    examples: ['Rahul Sharma', 'Mumbai Open 2026', 'Andheri Sports Complex'],
  },
];

function payload(t) {
  return {
    name: t.name,
    language: 'en',
    category: t.category,
    allow_category_change: true,
    components: [
      {
        type: 'BODY',
        text: t.body,
        example: { body_text: [t.examples] },
      },
      {
        type: 'BUTTONS',
        buttons: [
          {
            type: 'URL',
            text: t.buttonText,
            url: 'https://sports1.co.in/{{1}}',
            example: [t.buttonPathExample],
          },
        ],
      },
    ],
  };
}

async function createTemplate(t) {
  const url = `https://graph.facebook.com/${VERSION}/${WABA}/message_templates`;
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${TOKEN}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(payload(t)),
  });
  const text = await res.text();
  let json;
  try {
    json = JSON.parse(text);
  } catch {
    json = { raw: text.slice(0, 500) };
  }
  return { ok: res.ok, status: res.status, json };
}

async function main() {
  console.log(`Submitting ${TEMPLATES.length} templates to WABA ${WABA} (${VERSION})\n`);
  const results = [];
  for (const t of TEMPLATES) {
    process.stdout.write(`→ ${t.name} ... `);
    const r = await createTemplate(t);
    if (r.ok) {
      console.log(`OK id=${r.json.id || '?'} status=${r.json.status || 'PENDING'}`);
    } else {
      const err = r.json.error || r.json;
      console.log(`FAIL HTTP ${r.status}`);
      console.log(JSON.stringify(err, null, 2));
    }
    results.push({ name: t.name, ...r });
  }

  console.log('\n========== FINAL TEMPLATES SENT FOR APPROVAL ==========\n');
  for (const t of TEMPLATES) {
    console.log(`NAME: ${t.name}`);
    console.log(`CATEGORY: ${t.category} (allow_category_change=true)`);
    console.log(`LANGUAGE: en`);
    console.log('PLACEHOLDERS:');
    console.log('  {{1}} = player name');
    console.log('  {{2}} = tournament name');
    console.log('  {{3}} = venue name');
    console.log('  URL button {{1}} = Sports1 path (e.g. tournament/<id>)');
    console.log('BODY:');
    console.log(t.body);
    console.log(`BUTTON: ${t.buttonText} → https://sports1.co.in/{{1}}`);
    console.log('EXAMPLES:', t.examples.join(' | '), '|', t.buttonPathExample);
    console.log('---\n');
  }

  const failed = results.filter((r) => !r.ok);
  if (failed.length) {
    console.error(`${failed.length} template(s) failed. Fix and re-run.`);
    process.exit(1);
  }
  console.log('All templates submitted. Check WhatsApp Manager for APPROVED / REJECTED.');
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
