const crypto = require('crypto');
const { categoryLabel, formatDateTime, formatDateRange } = require('./mail');

function courtOf(match) {
  return String(match?.court ?? '').trim();
}

function slotOf(match) {
  const n = Number(match?.scheduleSlotMinutes);
  return Number.isFinite(n) && n > 0 ? n : 15;
}

/// Same clock minute. Dart stores local wall time without a zone; strings
/// with Z are converted by the mail date helpers, and this key only dedupes.
function minuteKey(iso) {
  if (typeof iso !== 'string' || !iso) return '';
  const hasZone = /(Z|[+-]\d{2}:?\d{2})$/.test(iso);
  const ms = hasZone ? Date.parse(iso) : Date.parse(`${iso.replace(/Z$/, '')}+05:30`);
  if (Number.isNaN(ms)) return '';
  return String(Math.floor(ms / 60000));
}

function isDecidedTeam(team) {
  const t = String(team ?? '').trim();
  return t.length > 0 && !/^(tbd|bye|winner|loser)\b/i.test(t) && !/^\?+$/.test(t);
}

function clip(value, max = 180) {
  const text = String(value ?? '').replace(/\s+/g, ' ').trim();
  if (text.length <= max) return text;
  return `${text.slice(0, max - 1)}…`;
}

function slotLabel(match) {
  const court = courtOf(match);
  const when = formatDateTime(match?.startTime);
  if (!court) return 'Not scheduled';
  return [court, when].filter(Boolean).join(' · ');
}

function snapshot(match) {
  return {
    court: courtOf(match),
    minute: minuteKey(match?.startTime),
    slot: slotOf(match),
    fixed: match?.scheduleFixed === true,
  };
}

function transitionKey(before, after) {
  return crypto
    .createHash('sha1')
    .update(JSON.stringify({ b: snapshot(before), a: snapshot(after) }))
    .digest('hex')
    .slice(0, 16);
}

/// Player-facing timetable change.
/// Draft edits (neither side locked) are ignored so organisers can try a
/// layout without messaging players. Official means `scheduleFixed`.
function describeMatchScheduleChange(before, after) {
  if (!before || !after) return null;
  if (after.isFriendly) return null;
  if (after.status !== 'upcoming') return null;
  if (!isDecidedTeam(after.teamA) || !isDecidedTeam(after.teamB)) return null;

  const prev = snapshot(before);
  const next = snapshot(after);
  if (!prev.fixed && !next.fixed) return null;

  const courtChanged = prev.court !== next.court;
  const timeChanged = prev.minute !== next.minute;
  const slotChanged = prev.slot !== next.slot;
  const confirmed = !prev.fixed && next.fixed;
  if (!courtChanged && !timeChanged && !slotChanged && !confirmed) return null;

  const lines = [];
  if (courtChanged) {
    lines.push(`Court: ${prev.court || 'None'} → ${next.court || 'None'}`);
  }
  if (timeChanged) {
    const from = formatDateTime(before.startTime) || 'no time';
    const to = formatDateTime(after.startTime) || 'no time';
    lines.push(`Start: ${from} → ${to}`);
  }
  if (slotChanged) {
    lines.push(`Duration: ${prev.slot} min → ${next.slot} min`);
  }
  if (!lines.length && confirmed) {
    lines.push('Confirmed on the official timetable');
  }

  let was = slotLabel(before);
  let now = slotLabel(after);
  if (slotChanged) {
    was = `${was} · ${prev.slot} min`;
    now = `${now} · ${next.slot} min`;
  }
  if (confirmed && !courtChanged && !timeChanged && !slotChanged) {
    was = 'Not yet confirmed';
  }

  const round = String(after.round || '').trim();
  const category = categoryLabel(after.category) || 'Match';
  const matchLabel = clip(
    `${category}${round ? ` · ${round}` : ''} · ${after.teamA} vs ${after.teamB}`,
  );

  return {
    key: transitionKey(before, after),
    kind: courtChanged || timeChanged || slotChanged ? 'moved' : 'confirmed',
    matchLabel,
    was: clip(was),
    now: clip(now),
    summary: clip(lines.join('; ')),
    highlights: lines,
  };
}

function categoryScheduleMap(tournament) {
  const entries = tournament?.categorySchedule
    ? Object.values(tournament.categorySchedule)
    : [];
  const map = new Map();
  for (const entry of entries) {
    if (!entry?.category) continue;
    map.set(String(entry.category), {
      at: String(entry.startsAt || ''),
      note: String(entry.note || '').trim(),
    });
  }
  return map;
}

function categoryLine(category, row) {
  const when = formatDateTime(row.at) || 'no time';
  return [categoryLabel(category) || category, when, row.note].filter(Boolean).join(' · ');
}

/// Dates, venue, and category start times. Null when nothing players see changed.
function describeTournamentScheduleChange(before, after) {
  if (!before || !after) return null;
  const lines = [];
  const datesBefore = formatDateRange(before.start, before.end);
  const datesAfter = formatDateRange(after.start, after.end);
  if (datesBefore !== datesAfter) {
    lines.push(`Dates: ${datesBefore || 'none'} → ${datesAfter || 'none'}`);
  }
  const venueBefore = String(before.location || '').trim();
  const venueAfter = String(after.location || '').trim();
  if (venueBefore !== venueAfter) {
    lines.push(`Venue: ${venueBefore || 'none'} → ${venueAfter || 'none'}`);
  }

  const prev = categoryScheduleMap(before);
  const next = categoryScheduleMap(after);
  const categories = new Set([...prev.keys(), ...next.keys()]);
  for (const category of categories) {
    const a = prev.get(category);
    const b = next.get(category);
    if (!a && b) lines.push(`Added: ${categoryLine(category, b)}`);
    else if (a && !b) lines.push(`Removed: ${categoryLine(category, a)}`);
    else if (a && b && (a.at !== b.at || a.note !== b.note)) {
      const name = categoryLabel(category) || category;
      const from = [formatDateTime(a.at) || 'no time', a.note].filter(Boolean).join(' · ');
      const to = [formatDateTime(b.at) || 'no time', b.note].filter(Boolean).join(' · ');
      lines.push(`${name}: ${from} → ${to}`);
    }
  }
  if (!lines.length) return null;

  const was = clip(
    [
      datesBefore,
      venueBefore,
      ...[...prev.entries()].map(([category, row]) => categoryLine(category, row)),
    ].filter(Boolean).join('; ') || 'Previous schedule',
  );
  const now = clip(
    [
      datesAfter,
      venueAfter,
      ...[...next.entries()].map(([category, row]) => categoryLine(category, row)),
    ].filter(Boolean).join('; ') || 'Updated schedule',
  );
  return {
    kind: 'moved',
    matchLabel: 'Tournament schedule',
    was,
    now,
    summary: clip(lines.join('; ')),
    highlights: lines,
  };
}

module.exports = {
  describeMatchScheduleChange,
  describeTournamentScheduleChange,
  minuteKey,
  slotLabel,
};
