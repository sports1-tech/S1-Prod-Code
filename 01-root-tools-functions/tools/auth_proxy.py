#!/usr/bin/env python3
"""HTTPS dev proxy that makes Firebase Auth **redirect** login work locally.

    Browser → https://localhost:8443
        /__/auth/*  →  https://sportsone-f3648.firebaseapp.com/__/auth/*
        everything else →  Flutter web-server on 127.0.0.1:8081

Why this exists
---------------
`signInWithRedirect` stores the pending credential in browser storage that
belongs to `authDomain`. When `authDomain` is `*.firebaseapp.com` but the app
runs on localhost, browsers treat that storage as third-party and block it,
so `getRedirectResult()` comes back empty and the user bounces to /login.

Serving `/__/auth/*` from the app's own origin removes the cross-origin
storage entirely (Firebase's documented reverse-proxy approach). HTTPS is
required because the Firebase SDK always builds `https://<authDomain>/...`.

Run:  python3 tools/auth_proxy.py
"""

from __future__ import annotations

import http.client
import http.server
import os
import ssl
import sys
import urllib.error
import urllib.request

HTTPS_PORT = 8443
FLUTTER_HOST = "127.0.0.1"
FLUTTER_PORT = 8081
FIREBASE_AUTH_HOST = "sportsone-f3648.firebaseapp.com"

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(HERE)
CERT_FILE = os.path.join(HERE, "certs", "localhost-cert.pem")
KEY_FILE = os.path.join(HERE, "certs", "localhost-key.pem")

# Preferred: serve `flutter build web --pwa-strategy=none` output directly.
# `flutter run -d web-server` always registers a service worker, which cached a
# stale main.dart.js and made code fixes look like they had no effect.
BUILD_DIR = os.path.join(PROJECT_ROOT, "build", "web")

MIME_TYPES = {
    ".html": "text/html; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".mjs": "text/javascript; charset=utf-8",
    ".json": "application/json; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".wasm": "application/wasm",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".svg": "image/svg+xml",
    ".ico": "image/x-icon",
    ".ttf": "font/ttf",
    ".otf": "font/otf",
    ".woff": "font/woff",
    ".woff2": "font/woff2",
    ".map": "application/json; charset=utf-8",
}

HOP_BY_HOP = {"transfer-encoding", "connection", "keep-alive", "content-length"}


class AuthProxy(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt: str, *args) -> None:
        sys.stderr.write("proxy: %s\n" % (fmt % args))

    def _body(self) -> bytes:
        size = int(self.headers.get("Content-Length", "0") or "0")
        return self.rfile.read(size) if size > 0 else b""

    def _send(self, status: int, headers, payload: bytes) -> None:
        self.send_response(status)
        for key, value in headers:
            if key.lower() in HOP_BY_HOP:
                continue
            self.send_header(key, value)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(payload)

    def _error(self, status: int, message: str) -> None:
        payload = message.encode()
        self._send(status, [("Content-Type", "text/plain; charset=utf-8")], payload)

    # Flutter app ---------------------------------------------------------
    def _serve_app(self) -> None:
        if os.path.isdir(BUILD_DIR):
            self._serve_static()
        else:
            self._serve_from_flutter_run()

    def _serve_static(self) -> None:
        path = self.path.split("?", 1)[0].split("#", 1)[0]
        relative = path.lstrip("/") or "index.html"
        candidate = os.path.normpath(os.path.join(BUILD_DIR, relative))

        # Don't let a crafted path escape the build directory.
        if not candidate.startswith(BUILD_DIR):
            self._error(403, "Forbidden")
            return

        # Unknown paths are app routes (/live, /organizer …) — hand back the
        # shell and let the router resolve them.
        if not os.path.isfile(candidate):
            candidate = os.path.join(BUILD_DIR, "index.html")

        if not os.path.isfile(candidate):
            self._error(
                503,
                "No web build found. Build it with:\n"
                "  flutter build web --release --pwa-strategy=none",
            )
            return

        try:
            with open(candidate, "rb") as handle:
                payload = handle.read()
        except OSError as exc:
            self._error(500, f"Could not read {candidate}: {exc}")
            return

        content_type = MIME_TYPES.get(
            os.path.splitext(candidate)[1].lower(), "application/octet-stream"
        )
        self._send(
            200,
            [
                ("Content-Type", content_type),
                ("Cache-Control", "no-store, must-revalidate"),
            ],
            payload,
        )

    def _serve_from_flutter_run(self) -> None:
        conn = http.client.HTTPConnection(FLUTTER_HOST, FLUTTER_PORT, timeout=60)
        headers = {k: v for k, v in self.headers.items() if k.lower() != "host"}
        headers["Host"] = f"{FLUTTER_HOST}:{FLUTTER_PORT}"
        try:
            conn.request(self.command, self.path, body=self._body() or None, headers=headers)
            resp = conn.getresponse()
            # Never cache the app during development: a stale main.dart.js makes
            # code changes look like they had no effect.
            app_headers = [
                (k, v) for k, v in resp.getheaders() if k.lower() != "cache-control"
            ]
            app_headers.append(("Cache-Control", "no-store, must-revalidate"))
            self._send(resp.status, app_headers, resp.read())
        except Exception as exc:  # noqa: BLE001
            self._error(
                502,
                "Flutter web-server unreachable on "
                f"http://{FLUTTER_HOST}:{FLUTTER_PORT}\n"
                "Start it with:\n"
                "  flutter run -d web-server --web-port=8081 "
                "--web-hostname=127.0.0.1 --release\n\n"
                f"{exc}",
            )
        finally:
            conn.close()

    # Firebase auth handler ----------------------------------------------
    def _serve_firebase_auth(self) -> None:
        url = f"https://{FIREBASE_AUTH_HOST}{self.path}"
        skip = {"host", "origin", "referer", "content-length", "accept-encoding"}
        headers = {k: v for k, v in self.headers.items() if k.lower() not in skip}
        headers["Host"] = FIREBASE_AUTH_HOST
        headers["Accept-Encoding"] = "identity"

        request = urllib.request.Request(
            url, data=self._body() or None, headers=headers, method=self.command
        )
        opener = urllib.request.build_opener(NoRedirect)
        try:
            with opener.open(request, timeout=60) as resp:
                self._send(resp.status, resp.headers.items(), resp.read())
        except urllib.error.HTTPError as exc:
            self._send(exc.code, exc.headers.items(), exc.read())
        except Exception as exc:  # noqa: BLE001
            self._error(502, f"Firebase auth proxy error: {exc}")

    def _route(self) -> None:
        if self.path.startswith("/__/auth") or self.path.startswith("/__/firebase"):
            self._serve_firebase_auth()
        else:
            self._serve_app()

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = do_HEAD = do_OPTIONS = _route


class NoRedirect(urllib.request.HTTPRedirectHandler):
    """Pass 3xx straight through so the browser follows them on our origin."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):  # noqa: D102
        return None


def main() -> None:
    if not (os.path.exists(CERT_FILE) and os.path.exists(KEY_FILE)):
        sys.exit(
            "Missing dev certificate. Generate it with:\n"
            "  openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 825 \\\n"
            "    -keyout tools/certs/localhost-key.pem "
            "-out tools/certs/localhost-cert.pem \\\n"
            '    -subj "/CN=localhost" '
            '-addext "subjectAltName=DNS:localhost,IP:127.0.0.1"'
        )

    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(CERT_FILE, KEY_FILE)

    server = http.server.ThreadingHTTPServer(("0.0.0.0", HTTPS_PORT), AuthProxy)
    server.socket = context.wrap_socket(server.socket, server_side=True)

    print("sports1 auth proxy (HTTPS) ready")
    print(f"  open    → https://localhost:{HTTPS_PORT}")
    if os.path.isdir(BUILD_DIR):
        print(f"  app     → static {BUILD_DIR} (no service worker)")
    else:
        print(f"  app     → http://{FLUTTER_HOST}:{FLUTTER_PORT} (flutter run)")
    print(f"  auth    → https://{FIREBASE_AUTH_HOST}/__/auth/*")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nproxy stopped")


if __name__ == "__main__":
    main()
