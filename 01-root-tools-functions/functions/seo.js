const { onRequest } = require('firebase-functions/v2/https');
const logger = require('firebase-functions/logger');
const admin = require('firebase-admin');

const SITE = 'https://sports1.co.in';
const ROOT = 'v1';

const STATIC_PAGES = [
  { path: '/', priority: '1.0', changefreq: 'daily' },
  { path: '/tournaments', priority: '0.9', changefreq: 'daily' },
  { path: '/live', priority: '0.8', changefreq: 'hourly' },
  { path: '/leaderboard', priority: '0.7', changefreq: 'daily' },
];

function xmlEscape(value) {
  return String(value)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;');
}

function urlEntry({ path, lastmod, changefreq, priority }) {
  return [
    '  <url>',
    `    <loc>${xmlEscape(SITE + path)}</loc>`,
    lastmod ? `    <lastmod>${lastmod}</lastmod>` : null,
    changefreq ? `    <changefreq>${changefreq}</changefreq>` : null,
    priority ? `    <priority>${priority}</priority>` : null,
    '  </url>',
  ].filter(Boolean).join('\n');
}

/// GET /sitemap.xml — public tournaments plus the main pages.
exports.sitemap = onRequest({ region: 'asia-south1', maxInstances: 3 }, async (req, res) => {
  const entries = [...STATIC_PAGES];
  try {
    const snap = await admin.database().ref(`${ROOT}/tournaments`).once('value');
    snap.forEach((child) => {
      const t = child.val() || {};
      if (t.isFriendly || t.status === 'draft') return;
      const day = typeof t.start === 'string' ? t.start.slice(0, 10) : null;
      const live = t.status === 'live';
      const today = new Date().toISOString().slice(0, 10);
      const valid = /^\d{4}-\d{2}-\d{2}$/.test(day || '');
      entries.push({
        path: `/tournament/${encodeURIComponent(child.key)}`,
        // Google ignores sitemaps whose lastmod dates are in the future.
        lastmod: valid ? (day > today ? today : day) : null,
        changefreq: live ? 'hourly' : 'daily',
        priority: t.status === 'completed' ? '0.5' : '0.8',
      });
      if (live) {
        entries.push({
          path: `/live/${encodeURIComponent(child.key)}`,
          changefreq: 'hourly',
          priority: '0.7',
        });
      }
    });
  } catch (err) {
    logger.error('Sitemap tournaments read failed', err);
  }
  const body = [
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">',
    ...entries.map(urlEntry),
    '</urlset>',
    '',
  ].join('\n');
  res.set('Content-Type', 'application/xml; charset=utf-8');
  res.set('Cache-Control', 'public, max-age=600, s-maxage=3600');
  res.status(200).send(body);
});
