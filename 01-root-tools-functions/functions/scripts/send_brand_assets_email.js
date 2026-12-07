#!/usr/bin/env node
/**
 * Email sports1 brand logos (print-ready PNGs) via configured SMTP.
 *
 *   node functions/scripts/send_brand_assets_email.js recipient@example.com
 */
'use strict';

const fs = require('fs');
const path = require('path');
const nodemailer = require('nodemailer');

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

const to = (process.argv[2] || '').trim();
if (!to || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(to)) {
  console.error('Usage: node send_brand_assets_email.js <email>');
  process.exit(1);
}

const host = process.env.SMTP_HOST;
const user = process.env.SMTP_USER;
const pass = process.env.SMTP_PASS;
const from = process.env.MAIL_FROM || user;
const port = Number(process.env.SMTP_PORT || 587);

if (!host || !user || !pass || !from) {
  console.error('SMTP not configured in functions/.env (SMTP_HOST, SMTP_USER, SMTP_PASS, MAIL_FROM).');
  process.exit(1);
}

const repoRoot = path.join(__dirname, '..', '..');
const files = [
  { rel: 'assets/images/sports1_logo.png', name: 'sports1_logo_print.png' },
  { rel: 'assets/images/sports1_logo_on_dark.png', name: 'sports1_logo_on_dark_print.png' },
  { rel: 'web/icons/s1-favicon-512.png', name: 'sports1_icon_512.png' },
];

const attachments = [];
for (const f of files) {
  const abs = path.join(repoRoot, f.rel);
  if (!fs.existsSync(abs)) {
    console.error('Missing file:', abs);
    process.exit(1);
  }
  attachments.push({ filename: f.name, path: abs });
}

const text = [
  'Hi,',
  '',
  'Attached are sports1 logo files for t-shirt printing:',
  '',
  '• sports1_logo_print.png — main wordmark (light backgrounds)',
  '• sports1_logo_on_dark_print.png — wordmark for dark shirts',
  '• sports1_icon_512.png — square brand mark',
  '',
  'For commercial use on merchandise, please confirm with the sports1 team if needed.',
  '',
  '— sports1',
  'https://sports1.co.in',
].join('\n');

const html = `
<p>Hi,</p>
<p>Attached are <strong>sports1</strong> logo files for t-shirt printing:</p>
<ul>
  <li><strong>sports1_logo_print.png</strong> — main wordmark (light backgrounds)</li>
  <li><strong>sports1_logo_on_dark_print.png</strong> — wordmark for dark shirts</li>
  <li><strong>sports1_icon_512.png</strong> — square brand mark</li>
</ul>
<p>— sports1<br><a href="https://sports1.co.in">sports1.co.in</a></p>
`;

async function main() {
  const transport = nodemailer.createTransport({
    host,
    port,
    secure: port === 465,
    auth: { user, pass },
  });

  const info = await transport.sendMail({
    from,
    to,
    subject: 'sports1 logo files for printing',
    text,
    html,
    attachments,
  });

  console.log('Sent to', to, 'messageId:', info.messageId);
}

main().catch((err) => {
  console.error(err.message || err);
  process.exit(1);
});
