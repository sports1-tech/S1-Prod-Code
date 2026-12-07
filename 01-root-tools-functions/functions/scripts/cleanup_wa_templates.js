#!/usr/bin/env node
/**
 * Delete WhatsApp templates that are not in the Sports1 keep-list.
 *
 *   node functions/scripts/cleanup_wa_templates.js
 *   node functions/scripts/cleanup_wa_templates.js --dry-run
 */
'use strict';

const fs = require('fs');
const path = require('path');
const { KEEP_TEMPLATE_NAMES } = require('../whatsapp');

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
const dryRun = process.argv.includes('--dry-run');

if (!TOKEN || !WABA) {
  console.error('Missing WHATSAPP_TOKEN or WHATSAPP_BUSINESS_ACCOUNT_ID in functions/.env');
  process.exit(1);
}

async function listTemplates() {
  const all = [];
  let url = `https://graph.facebook.com/${VERSION}/${WABA}/message_templates?fields=name,status,language,id&limit=100`;
  while (url) {
    const res = await fetch(url, { headers: { Authorization: `Bearer ${TOKEN}` } });
    const json = await res.json();
    if (!res.ok) throw new Error(JSON.stringify(json.error || json));
    all.push(...(json.data || []));
    url = json.paging?.next || null;
  }
  return all;
}

async function deleteByName(name) {
  const url = `https://graph.facebook.com/${VERSION}/${WABA}/message_templates?name=${encodeURIComponent(name)}`;
  const res = await fetch(url, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${TOKEN}` },
  });
  const json = await res.json().catch(() => ({}));
  return { ok: res.ok, status: res.status, json };
}

async function main() {
  const templates = await listTemplates();
  const keep = [];
  const remove = [];
  for (const t of templates) {
    if (KEEP_TEMPLATE_NAMES.has(t.name)) keep.push(t);
    else remove.push(t);
  }

  console.log(`Keep (${keep.length}):`);
  for (const t of keep) console.log(`  ✓ ${t.name} [${t.status}]`);
  console.log(`\nRemove (${remove.length})${dryRun ? ' [dry-run]' : ''}:`);
  for (const t of remove) console.log(`  ✗ ${t.name} [${t.status}]`);

  if (dryRun) return;

  // Delete by unique name (Meta deletes all languages for that name).
  const names = [...new Set(remove.map((t) => t.name))];
  for (const name of names) {
    process.stdout.write(`Deleting ${name} ... `);
    const r = await deleteByName(name);
    if (r.ok) console.log('OK');
    else console.log(`FAIL ${r.status} ${JSON.stringify(r.json?.error || r.json).slice(0, 200)}`);
  }

  console.log('\nRemaining:');
  const after = await listTemplates();
  for (const t of after.sort((a, b) => a.name.localeCompare(b.name))) {
    console.log(`  ${t.status}\t${t.name}`);
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
