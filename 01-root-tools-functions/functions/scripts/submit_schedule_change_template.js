#!/usr/bin/env node
/**
 * Submit the match-schedule change template. Does not delete existing templates.
 *
 *   node functions/scripts/submit_schedule_change_template.js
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
const NAME = 'sports1_schedule_change';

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
        'Hi {{1}}, your match schedule for *{{2}}* has changed.\n\n' +
        '{{3}}\n\n' +
        'Previous: {{4}}\n' +
        'Updated: {{5}}\n\n' +
        'Please follow the updated time on Sports1. The previous slot is no longer correct.\n\n' +
        'For more details visit sports1.co.in',
      example: {
        body_text: [[
          'Arjun Desai',
          'Mumbai Open 2026',
          "Men's Singles · Round 1 · Arjun Desai vs Rohan Mehta",
          'Court 1 · Mon, 5 Oct 2026, 9:00 AM',
          'Court 3 · Mon, 5 Oct 2026, 10:15 AM',
        ]],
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
  const existing = await fetch(
    `https://graph.facebook.com/${VERSION}/${WABA}/message_templates?name=${encodeURIComponent(NAME)}&fields=name,status`,
    { headers: { Authorization: `Bearer ${TOKEN}` } },
  );
  const existingJson = await existing.json().catch(() => ({}));
  const found = (existingJson.data || []).find((row) => row.name === NAME);
  if (found) {
    console.log(`${NAME} already exists with status ${found.status || 'unknown'}`);
    return;
  }

  console.log(`Creating ${NAME} for approval…`);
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
  if (!create.ok) {
    console.error('Create failed', create.status);
    console.error(JSON.stringify(createJson.error || createJson, null, 2).slice(0, 800));
    process.exit(1);
  }
  console.log(`Submitted ${NAME} id=${createJson.id || '?'} status=${createJson.status || 'PENDING'}`);
}

main().catch((e) => {
  console.error(e.message || e);
  process.exit(1);
});
