const path = require('path');

const { isEmail, categoryLabel } = require('./mail');

const INK = '#0F172A';
const TEAL = '#0F766E';
const MUTED = '#64748B';
const FRAME = '#5EAEA8';
const LOGO = path.join(__dirname, 'assets', 'sports1_wordmark.png');

/// Must match `certificateCode` in lib/utils/e_certificate.dart so the code
/// on the emailed PDF is the same one shown in the app.
function certificateCode(userId, tournamentId) {
  let hash = 0;
  const value = `${userId}|${tournamentId}`;
  for (let i = 0; i < value.length; i++) {
    hash = (hash * 33 + value.charCodeAt(i)) & 0x7fffffff;
  }
  return `SP1-${hash.toString(36).toUpperCase().padStart(6, '0').substring(0, 6)}`;
}

function certificateFileName(playerName, tournamentName) {
  const slug = (v) => String(v || '').trim().replace(/[^A-Za-z0-9]+/g, '-').replace(/^-+|-+$/g, '') || 'certificate';
  return `sports1-${slug(playerName)}-${slug(tournamentName)}.pdf`;
}

/// Landscape certificate mirroring the in-app `ParticipationCertificate` art.
function buildCertificatePdf({ playerName, tournamentName, categories, issuedOn, place, code }) {
  // Loaded lazily: the Firebase CLI's bundled Node lacks the windows-1252
  // decoder fontkit needs at import time, which breaks deploy analysis.
  const PDFDocument = require('pdfkit');
  return new Promise((resolve, reject) => {
    const doc = new PDFDocument({
      size: [960, 540],
      margin: 0,
      info: { Title: `sports1 certificate — ${tournamentName}`, Author: 'sports1' },
    });
    const chunks = [];
    doc.on('data', (c) => chunks.push(c));
    doc.on('end', () => resolve(Buffer.concat(chunks)));
    doc.on('error', reject);

    const W = 960;
    const H = 540;
    const inner = { x: 72, w: W - 144 };

    doc.rect(0, 0, W, H).fill('#FFFFFF');
    doc.circle(60, 50, 200).fillOpacity(0.35).fill('#D7F5E4');
    doc.circle(W - 40, H - 40, 220).fillOpacity(0.35).fill('#D6EBFF');
    doc.fillOpacity(1);
    doc.lineWidth(2).roundedRect(28, 28, W - 56, H - 56, 16).stroke(FRAME);
    doc.lineWidth(0.8).roundedRect(38, 38, W - 76, H - 76, 12).stroke(FRAME);

    try {
      doc.image(LOGO, (W - 140) / 2, 52, { width: 140 });
    } catch (_) {
      doc.font('Helvetica-Bold').fontSize(26).fillColor(TEAL)
        .text('sports1', inner.x, 58, { width: inner.w, align: 'center' });
    }
    doc.font('Helvetica-Bold').fontSize(9).fillColor(INK)
      .text('Play. Compete. Connect.', inner.x, 100, {
        width: inner.w,
        align: 'center',
        characterSpacing: 1.2,
      });

    doc.font('Helvetica-Bold').fontSize(13).fillColor(TEAL)
      .text('CERTIFICATE OF PARTICIPATION', inner.x, 126, {
        width: inner.w,
        align: 'center',
        characterSpacing: 2.2,
      });

    let y = 168;
    doc.font('Helvetica').fontSize(14).fillColor(MUTED)
      .text('This certificate is presented to', inner.x, y, {
        width: inner.w,
        align: 'center',
      });
    y += 28;
    const nameSize = String(playerName).length > 22 ? 28 : 36;
    doc.font('Times-Bold').fontSize(nameSize).fillColor(INK)
      .text(playerName, inner.x, y, { width: inner.w, align: 'center', lineGap: -2 });
    y = doc.y + 12;
    doc.rect((W - 56) / 2, y, 56, 1.5).fill(TEAL);
    y += 16;
    doc.font('Helvetica').fontSize(13).fillColor(MUTED)
      .text('for participating in', inner.x, y, { width: inner.w, align: 'center' });
    y = doc.y + 8;
    doc.font('Helvetica-Bold').fontSize(22).fillColor(INK)
      .text(tournamentName, inner.x, y, { width: inner.w, align: 'center' });
    y = doc.y + 6;
    if (categories) {
      doc.font('Helvetica-Bold').fontSize(12).fillColor(MUTED)
        .text(categories, inner.x, y, { width: inner.w, align: 'center' });
      y = doc.y + 4;
    }
    const detail = [issuedOn, place].filter(Boolean).join(' · ');
    if (detail) {
      doc.font('Helvetica').fontSize(12).fillColor(MUTED)
        .text(detail, inner.x, y, { width: inner.w, align: 'center' });
    }

    doc.font('Helvetica-Bold').fontSize(14).fillColor(TEAL)
      .text('sports1.co.in', inner.x, H - 88, { width: inner.w, align: 'center' });
    doc.font('Helvetica').fontSize(11).fillColor(MUTED)
      .text('Play. Compete. Connect.', inner.x, H - 68, {
        width: inner.w,
        align: 'center',
      });
    doc.font('Helvetica-Bold').fontSize(13).fillColor(TEAL)
      .text(code, inner.x, H - 48, {
        width: inner.w,
        align: 'center',
        characterSpacing: 1.6,
      });

    doc.end();
  });
}

/// One certificate per person: the registering account (all their categories
/// merged, like the app) and each doubles partner who gave an email.
function certificateRecipients(registrations, tid, accountEmailByUid = {}) {
  const people = new Map();
  const add = (email, name, category, code) => {
    if (!isEmail(email) || !name) return;
    const key = email.trim().toLowerCase();
    const person = people.get(key) || { email: key, playerName: name.trim(), categories: [], code };
    const label = categoryLabel(category);
    if (label && !person.categories.includes(label)) person.categories.push(label);
    people.set(key, person);
  };
  for (const reg of registrations) {
    const accountEmail = isEmail(reg?.kyc?.email) ? reg.kyc.email : accountEmailByUid[reg.userId];
    add(accountEmail, reg.playerName, reg.category, certificateCode(reg.userId, tid));
    if (reg.partnerName && isEmail(reg.partnerEmail)) {
      add(reg.partnerEmail, reg.partnerName, reg.category,
        certificateCode(reg.partnerEmail.trim().toLowerCase(), tid));
    }
  }
  return [...people.values()].map((p) => ({ ...p, categories: p.categories.join(' · ') }));
}

module.exports = { certificateCode, certificateFileName, buildCertificatePdf, certificateRecipients };
