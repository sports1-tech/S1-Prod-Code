#!/usr/bin/env python3
"""List Sports1 sent mail whose subject starts with 'fix this'.

Reads IMAP credentials from functions/.env (SMTP_USER / SMTP_PASS). Never
prints those values. Saves each new message's text and image attachments
under /tmp/sports1-fixthis/<id>/ and skips ids listed in handled.json.

  python3 tools/check_fix_this_mail.py
  python3 tools/check_fix_this_mail.py --mark <message-id>
"""

import argparse
import email
import imaplib
import json
import os
import re
from email.header import decode_header
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ENV_PATH = ROOT / "functions" / ".env"
STATE = Path("/tmp/sports1-fixthis")
HANDLED = STATE / "handled.json"


def load_env():
    env = {}
    for line in ENV_PATH.read_text().splitlines():
        match = re.match(r"^\s*([A-Z0-9_]+)\s*=\s*(.*?)\s*$", line)
        if not match:
            continue
        value = match.group(2)
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        env[match.group(1)] = value
    return env


def decode_mime(value):
    if not value:
        return ""
    parts = []
    for chunk, enc in decode_header(value):
        if isinstance(chunk, bytes):
            parts.append(chunk.decode(enc or "utf-8", errors="replace"))
        else:
            parts.append(chunk)
    return "".join(parts)


def handled_ids():
    if not HANDLED.exists():
        return set()
    try:
        return set(json.loads(HANDLED.read_text()))
    except (json.JSONDecodeError, OSError):
        return set()


def mark(message_id):
    STATE.mkdir(parents=True, exist_ok=True)
    ids = handled_ids()
    ids.add(message_id)
    HANDLED.write_text(json.dumps(sorted(ids), indent=2))


def body_and_images(msg, folder):
    texts = []
    images = []
    index = 0
    for part in msg.walk():
        if part.get_content_maintype() == "multipart":
            continue
        disposition = (part.get("Content-Disposition") or "").lower()
        ctype = (part.get_content_type() or "").lower()
        payload = part.get_payload(decode=True) or b""
        filename = decode_mime(part.get_filename())
        if ctype.startswith("image/") or (
            filename and re.search(r"\.(png|jpe?g|gif|webp)$", filename, re.I)
        ):
            ext = {
                "image/png": ".png",
                "image/jpeg": ".jpg",
                "image/gif": ".gif",
                "image/webp": ".webp",
            }.get(ctype, "")
            if not ext and filename:
                ext = Path(filename).suffix or ".img"
            if not ext:
                ext = ".img"
            safe = re.sub(r"[^A-Za-z0-9._-]", "_", filename) if filename else f"image_{index}{ext}"
            if not safe.lower().endswith(ext):
                safe += ext
            path = folder / safe
            path.write_bytes(payload)
            images.append(str(path))
            index += 1
            continue
        if ctype == "text/plain" and "attachment" not in disposition:
            charset = part.get_content_charset() or "utf-8"
            texts.append(payload.decode(charset, errors="replace"))
        elif ctype == "text/html" and "attachment" not in disposition and not texts:
            charset = part.get_content_charset() or "utf-8"
            html = payload.decode(charset, errors="replace")
            texts.append(re.sub(r"<[^>]+>", " ", html))
    return "\n".join(texts).strip(), images


def mailbox_name(line):
    match = re.search(r'"([^"]+)"\s*$', line)
    return match.group(1) if match else None


def collect():
    env = load_env()
    client = imaplib.IMAP4_SSL("imap.gmail.com", 993)
    client.login(env["SMTP_USER"], env["SMTP_PASS"])
    status, boxes = client.list()
    seen = handled_ids()
    saved = []
    for raw in boxes or []:
        name = mailbox_name(raw.decode(errors="replace"))
        if not name:
            continue
        try:
            status, _ = client.select(f'"{name}"', readonly=True)
        except imaplib.IMAP4.error:
            continue
        if status != "OK":
            continue
        status, data = client.search(None, "SUBJECT", '"fix this"')
        ids = data[0].split() if data and data[0] else []
        for uid in ids:
            status, fetched = client.fetch(
                uid, "(BODY.PEEK[])"
            )
            if status != "OK" or not fetched or not isinstance(fetched[0], tuple):
                continue
            msg = email.message_from_bytes(fetched[0][1])
            subject = decode_mime(msg.get("Subject")).strip()
            if not subject.lower().startswith("fix this"):
                continue
            message_id = decode_mime(msg.get("Message-ID")).strip() or f"{name}:{uid.decode()}"
            if message_id in seen:
                continue
            folder_key = re.sub(r"[^A-Za-z0-9._-]", "_", message_id)[:80]
            folder = STATE / folder_key
            folder.mkdir(parents=True, exist_ok=True)
            text, images = body_and_images(msg, folder)
            (folder / "subject.txt").write_text(subject)
            (folder / "body.txt").write_text(text)
            (folder / "meta.json").write_text(json.dumps({
                "messageId": message_id,
                "subject": subject,
                "from": decode_mime(msg.get("From")),
                "date": msg.get("Date") or "",
                "mailbox": name,
                "images": images,
            }, indent=2))
            saved.append({
                "messageId": message_id,
                "subject": subject,
                "folder": str(folder),
                "images": len(images),
            })
            seen.add(message_id)
    client.logout()
    return saved


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--mark", help="Record a message id as already handled")
    args = parser.parse_args()
    if args.mark:
        mark(args.mark)
        print("MARKED", args.mark)
        return
    STATE.mkdir(parents=True, exist_ok=True)
    found = collect()
    if not found:
        print("NO_NEW_FIX_THIS_MAIL")
        return
    print("NEW_FIX_THIS_MAIL", len(found))
    for item in found:
        print("SUBJECT", item["subject"])
        print("FOLDER", item["folder"])
        print("IMAGES", item["images"])
        print("MESSAGE_ID", item["messageId"])


if __name__ == "__main__":
    main()
