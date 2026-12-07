const { onRequest } = require('firebase-functions/v2/https');
const logger = require('firebase-functions/logger');
const admin = require('firebase-admin');

const SITE = 'https://sports1.co.in';
const ROOT = 'v1';
const FALLBACK_IMAGE = `${SITE}/icons/s1-favicon-512.png`;

const MONTHS = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

function escapeHtml(value) {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function dateParts(iso) {
  const match = String(iso || '').match(/^(\d{4})-(\d{2})-(\d{2})/);
  if (!match) return null;
  return { year: Number(match[1]), month: Number(match[2]), day: Number(match[3]) };
}

function ordinal(day) {
  const teen = day % 100;
  if (teen >= 11 && teen <= 13) return `${day}th`;
  switch (day % 10) {
    case 1: return `${day}st`;
    case 2: return `${day}nd`;
    case 3: return `${day}rd`;
    default: return `${day}th`;
  }
}

function formatDay(parts) {
  if (!parts) return '';
  return `${ordinal(parts.day)} ${MONTHS[parts.month - 1]} ${parts.year}`;
}

function formatRange(startIso, endIso) {
  const start = dateParts(startIso);
  const end = dateParts(endIso);
  if (!start) return '';
  if (!end || (start.year === end.year && start.month === end.month && start.day === end.day)) {
    return formatDay(start);
  }
  if (start.year === end.year && start.month === end.month) {
    return `${ordinal(start.day)}–${ordinal(end.day)} ${MONTHS[start.month - 1]} ${start.year}`;
  }
  if (start.year === end.year) {
    return `${ordinal(start.day)} ${MONTHS[start.month - 1]} – ${ordinal(end.day)} ${MONTHS[end.month - 1]} ${start.year}`;
  }
  return `${formatDay(start)} – ${formatDay(end)}`;
}

function sportLabel(raw) {
  const known = {
    badminton: 'Badminton',
    padel: 'Padel',
    pickleball: 'Pickleball',
    tableTennis: 'Table Tennis',
    cricket: 'Cricket',
    football: 'Football',
  };
  return known[raw] || 'Sports';
}

function categoryLabel(raw) {
  const name = String(raw || '');
  const junior = name.match(/^u(\d+)(.*)$/);
  const veteran = name.match(/^plus(\d+)(.*)$/);
  const rest = junior ? junior[2] : veteran ? veteran[2] : name;
  const kind = rest
    .replace(/([A-Z])/g, ' $1')
    .replace(/^mens/i, "Men's")
    .replace(/^womens/i, "Women's")
    .replace(/^boys/i, 'Boys')
    .replace(/^girls/i, 'Girls')
    .replace(/^mixed/i, 'Mixed')
    .replace(/\s+/g, ' ')
    .trim();
  if (!kind) return '';
  if (junior) return `Under ${junior[1]} ${kind}`;
  if (veteran) return `${veteran[1]}+ ${kind}`;
  return `Open ${kind}`;
}

function categoryLines(tournament) {
  const cricket = tournament.cricket && tournament.cricket.categories;
  const source = Array.isArray(cricket) && cricket.length
    ? cricket
    : tournament.categories;
  if (!source) return [];
  const values = Array.isArray(source) ? source : Object.values(source);
  return values.map(categoryLabel).filter(Boolean);
}

function pathId(req) {
  const path = String(req.path || req.url || '').split('?')[0];
  const parts = path.split('/').filter(Boolean);
  const marker = parts.indexOf('t');
  if (marker >= 0 && parts[marker + 1]) {
    return {
      id: decodeURIComponent(parts[marker + 1]),
      banner: parts[marker + 2] === 'banner',
    };
  }
  return { id: '', banner: false };
}

function bannerBytes(raw) {
  const value = String(raw || '').trim();
  if (!value) return null;
  if (/^https:\/\//i.test(value)) return { redirect: value };
  const match = value.match(/^data:image\/(png|jpeg|jpg|webp);base64,([A-Za-z0-9+/=\s]+)$/i);
  if (!match) return null;
  const bytes = Buffer.from(match[2].replace(/\s/g, ''), 'base64');
  if (!bytes.length || bytes.length > 4_000_000) return null;
  const type = match[1].toLowerCase() === 'png'
    ? 'image/png'
    : match[1].toLowerCase() === 'webp'
      ? 'image/webp'
      : 'image/jpeg';
  return { bytes, type };
}

async function loadTournament(id) {
  if (!id || !/^[\w-]{1,80}$/.test(id)) return null;
  const snap = await admin.database().ref(`${ROOT}/tournaments/${id}`).once('value');
  const value = snap.val();
  if (!value || typeof value !== 'object') return null;
  const shareable = new Set(['upcoming', 'live', 'completed']);
  if (!shareable.has(value.status) || value.isFriendly === true) return null;
  return value;
}

function summary(tournament) {
  const sport = sportLabel(tournament.sport);
  const when = formatRange(tournament.start, tournament.end);
  const place = String(tournament.location || '').trim();
  const name = String(tournament.name || 'Tournament').trim();
  const title = place
    ? `${sport} tournament in ${place}${when ? ` — ${when}` : ''} | ${name}`
    : `${name}${when ? ` — ${when}` : ''}`;
  const categories = categoryLines(tournament);
  const finished = tournament.status === 'completed';
  const description = [
    finished ? `${name} has finished.` : `Register for ${name}.`,
    when ? `${finished ? 'Played' : 'Dates'}: ${when}.` : '',
    place ? `Venue: ${place}.` : 'Venue will be announced soon.',
    categories.length ? `Categories: ${categories.slice(0, 8).join(', ')}.` : '',
    'Full details are on sports1.',
  ].filter(Boolean).join(' ');
  return {
    title,
    description,
    name,
    when,
    place,
    sport,
    categories,
    hasFlyer: Boolean(bannerBytes(tournament.bannerImageUrl)),
    finished,
  };
}

function pageHtml(id, tournament) {
  const info = summary(tournament);
  const pageUrl = `${SITE}/share/t/${encodeURIComponent(id)}`;
  const image = info.hasFlyer
    ? `${SITE}/share/t/${encodeURIComponent(id)}/banner`
    : FALLBACK_IMAGE;
  const results = `${SITE}/tournament/${encodeURIComponent(id)}`;
  const rows = [
    info.when ? `<p><strong>Date</strong><br>${escapeHtml(info.when)}</p>` : '',
    info.place
      ? `<p><strong>Venue</strong><br>${escapeHtml(info.place)}</p>`
      : '<p><strong>Venue</strong><br>Venue will be announced soon</p>',
    info.categories.length
      ? `<p><strong>Categories</strong><br>${escapeHtml(info.categories.join(' · '))}</p>`
      : '',
  ].join('\n');
  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${escapeHtml(info.title)}</title>
  <meta name="description" content="${escapeHtml(info.description)}">
  <meta property="og:type" content="website">
  <meta property="og:site_name" content="sports1">
  <meta property="og:url" content="${pageUrl}">
  <meta property="og:title" content="${escapeHtml(info.title)}">
  <meta property="og:description" content="${escapeHtml(info.description)}">
  <meta property="og:image" content="${image}">
  <meta property="og:image:alt" content="${escapeHtml(info.name)} banner">
  <meta name="twitter:card" content="summary_large_image">
  <meta name="twitter:title" content="${escapeHtml(info.title)}">
  <meta name="twitter:description" content="${escapeHtml(info.description)}">
  <meta name="twitter:image" content="${image}">
  <link rel="canonical" href="${results}">
</head>
<body style="margin:0;background:#0c2340;color:#fff;font-family:Georgia,serif">
  <main style="max-width:640px;margin:0 auto;padding:28px 20px 48px">
    <img src="${image}" alt="" style="width:100%;border-radius:16px;display:block;background:#08132f">
    <p style="letter-spacing:.16em;font-size:12px;margin:22px 0 8px">${escapeHtml(info.sport.toUpperCase())}</p>
    <h1 style="font-size:32px;line-height:1.15;margin:0 0 16px">${escapeHtml(info.name)}</h1>
    ${rows}
    <p>${info.finished
      ? 'This tournament is complete. Draws, scores and the final results are on sports1.'
      : 'Registration and the full details are on sports1.'}</p>
    <p><a href="${results}" style="color:#fff">View the full results</a></p>
  </main>
</body>
</html>`;
}

exports.tournamentShare = onRequest(
  { region: 'asia-south1', maxInstances: 5, memory: '512MiB', timeoutSeconds: 30 },
  async (req, res) => {
    if (req.method !== 'GET' && req.method !== 'HEAD') {
      res.status(405).send('Method not allowed');
      return;
    }
    try {
      const { id, banner } = pathId(req);
      const tournament = await loadTournament(id);
      if (!tournament) {
        res.status(404).send('Tournament not found');
        return;
      }
      if (banner) {
        const image = bannerBytes(tournament.bannerImageUrl);
        res.set('Cache-Control', 'public, max-age=3600');
        if (!image) {
          res.redirect(302, FALLBACK_IMAGE);
          return;
        }
        if (image.redirect) {
          res.redirect(302, image.redirect);
          return;
        }
        res.set('Content-Type', image.type);
        res.status(200).send(image.bytes);
        return;
      }
      res.set('Cache-Control', 'public, max-age=300');
      res.set('Content-Type', 'text/html; charset=utf-8');
      res.status(200).send(pageHtml(id, tournament));
    } catch (error) {
      logger.error('tournament share failed', error);
      res.status(500).send('Could not load this tournament');
    }
  },
);
