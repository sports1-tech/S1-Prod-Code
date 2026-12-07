#!/usr/bin/env node
/**
 * Submit only sports1_ecertificate_ready to Meta for approval.
 *
 *   node functions/scripts/submit_wa_ecertificate.js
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

const template = {
  name: 'sports1_ecertificate_ready',
  language: 'en',
  category: 'UTILITY',
  allow_category_change: true,
  components: [
    {
      type: 'BODY',
      text:
        'Hi {{1}},\n\n' +
        '*{{2}}* is complete — thank you for playing!\n\n' +
        'Your e-certificate of participation is ready on your Sports1 profile under My certificates.\n' +
        'Venue: {{3}}\n\n' +
        'Open Sports1 to view and download your certificate.\n\n' +
        'For more details visit sports1.co.in',
      example: {
        body_text: [['Rahul Sharma', 'Mumbai Open 2026', 'Andheri Sports Complex']],
      },
    },
    {
      type: 'BUTTONS',
      buttons: [
        {
          type: 'URL',
          text: 'View e-certificate',
          url: 'https://sports1.co.in/{{1}}',
          example: ['profile'],
        },
      ],
    },
  ],
};

async function main() {
  const url = `https://graph.facebook.com/${VERSION}/${WABA}/message_templates`;
  console.log(`Submitting ${template.name} to WABA ${WABA} (${VERSION})…`);
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${TOKEN}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(template),
  });
  const text = await res.text();
  let json;
  try {
    json = JSON.parse(text);
  } catch {
    json = { raw: text.slice(0, 500) };
  }
  if (!res.ok) {
    console.error(`FAIL HTTP ${res.status}`);
    console.error(JSON.stringify(json.error || json, null, 2));
    process.exit(1);
  }
  console.log(`OK id=${json.id || '?'} status=${json.status || 'PENDING'}`);
  console.log('\nBody placeholders: {{1}} player · {{2}} tournament · {{3}} venue');
  console.log('URL button → https://sports1.co.in/profile');
  console.log('Check WhatsApp Manager for APPROVED / REJECTED.');
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
