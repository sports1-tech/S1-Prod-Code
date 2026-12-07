#!/usr/bin/env node
/**
 * Delete sports1_schedule_alert and resubmit with updated body (no "tomorrow").
 *
 *   node functions/scripts/resubmit_schedule_alert.js
 */
'use strict';

const fs = require('fs');
const path = require('path');

function loadEnv(file) {
  if (!fs.existsSync(file)) return;
  for (const line of fs.readFileSync(file, 'utf8').split('\n')) {
    const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*?)\s*$/);
    if (!m || process.env[m[1]] !== undefined) continue;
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
const NAME = 'sports1_schedule_alert';

if (!TOKEN || !WABA) {
  console.error('Missing WHATSAPP_TOKEN or WHATSAPP_BUSINESS_ACCOUNT_ID');
  process.exit(1);
}

const template = {
  name: NAME,
  language: 'en',
  category: 'UTILITY',
  allow_category_change: true,
  components: [
    {
      type: 'BODY',
      text:
        'Hi {{1}},\n\n' +
        'Match Schedule Alert for *{{2}}*.\n\n' +
        'Please check schedule and fixtures on Sports1.\n' +
        'Venue: {{3}}\n\n' +
        'Kindly go through your fixture and report at the venue on time as per your assigned slot.\n\n' +
        'For more details visit sports1.co.in',
      example: {
        body_text: [['Neha Kapoor', 'Mumbai Open 2026', 'Andheri Sports Complex']],
      },
    },
    {
      type: 'BUTTONS',
      buttons: [
        {
          type: 'URL',
          text: 'View schedule',
          url: 'https://sports1.co.in/{{1}}',
          example: ['tournament/demo-open-2026'],
        },
      ],
    },
  ],
};

async function main() {
  console.log(`Deleting ${NAME}…`);
  const del = await fetch(
    `https://graph.facebook.com/${VERSION}/${WABA}/message_templates?name=${encodeURIComponent(NAME)}`,
    { method: 'DELETE', headers: { Authorization: `Bearer ${TOKEN}` } },
  );
  const delJson = await del.json().catch(() => ({}));
  console.log('Delete:', del.status, JSON.stringify(delJson).slice(0, 200));

  // Brief pause so Meta releases the name.
  await new Promise((r) => setTimeout(r, 2000));

  console.log(`Creating ${NAME} for approval…`);
  console.log('BODY:\n' + template.components[0].text);
  const create = await fetch(
    `https://graph.facebook.com/${VERSION}/${WABA}/message_templates`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${TOKEN}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(template),
    },
  );
  const createJson = await create.json().catch(() => ({}));
  console.log('Create:', create.status, JSON.stringify(createJson, null, 2));
  if (!create.ok) process.exit(1);
  console.log('\nSubmitted. Watch Meta Business Manager → Message templates for approval.');
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
