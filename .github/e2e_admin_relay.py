#!/usr/bin/env python3
"""Loopback relay for the web E2E lane's privileged fixture calls (S-17).

Why it exists: the web lane runs `integration_test/` INSIDE headless Chrome,
and the fixture (`app/integration_test/e2e_family.dart`) needs the dev
project's secret key to create and purge the throwaway family. The platform
refuses a secret key (`sb_secret_…`) coming from a browser:

    POST /auth/v1/admin/users → 401 "Forbidden use of secret API key in browser"

The legacy JWT `service_role` was accepted there, and S-17 (06–07/12/2026)
disabled it on the dev project. So the key moves OUT of the browser: this
process holds it (environment only, never argv, never a file), listens on
loopback, and forwards the fixture's admin calls to the dev project with the
key on `apikey`. The browser build is compiled WITHOUT the key
(`E2E_ADMIN_RELAY` instead of `E2E_SUPABASE_SERVICE_ROLE_KEY`), and the fixture
refuses to run if both are set.

What it will forward, and nothing else:
  * to the DEV project only — the host is written here, never read from input;
  * `/auth/v1/admin/…` (create, confirm, delete the throwaway users) and
    `/rest/v1/…` (seeding, reads, the `purge_e2e_family` RPC);
  * only `Content-Type` and `Prefer` from the request — no `Origin`, no browser
    `User-Agent`, no `Authorization` — plus the key on `apikey`.
It answers CORS for the loopback origin the suite is served from (port 8080,
the gateway's own constraint — see verify.yml), and `GET /__health` for the
step that waits on it.

Usage (CI, web-e2e leg):  E2E_KEY=… python3 .github/e2e_admin_relay.py 8787
Standard library only: nothing to install, nothing added to the supply chain.
"""

import os
import sys
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

UPSTREAM = "https://buroanotfjcgvbfmacuh.supabase.co"  # DEV — never prod
ALLOWED_PREFIXES = ("/auth/v1/admin/", "/rest/v1/")
FORWARDED_HEADERS = ("Content-Type", "Prefer")
ALLOWED_ORIGINS = {"http://localhost:8080", "http://127.0.0.1:8080"}
TIMEOUT_SECONDS = 40  # under the fixture's own 45 s, so OUR timeout names itself


def _key() -> str:
    key = os.environ.get("E2E_KEY", "").strip()
    if not key.startswith("sb_secret_"):
        sys.exit(
            "e2e_admin_relay: E2E_KEY is not a secret key (sb_secret_…). The "
            "legacy JWT keys are disabled on the dev project since S-17."
        )
    return key


KEY = _key()


class Relay(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def _cors(self) -> None:
        origin = self.headers.get("Origin", "")
        if origin in ALLOWED_ORIGINS:
            self.send_header("Access-Control-Allow-Origin", origin)
            self.send_header("Vary", "Origin")
            self.send_header(
                "Access-Control-Allow-Methods", "GET, POST, PATCH, PUT, DELETE"
            )
            self.send_header("Access-Control-Allow-Headers", "content-type, prefer")
            self.send_header("Access-Control-Max-Age", "600")

    def _answer(self, status: int, body: bytes, content_type: str) -> None:
        self.send_response(status)
        self._cors()
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self) -> None:  # noqa: N802 — http.server's naming
        self.send_response(204)
        self._cors()
        self.send_header("Content-Length", "0")
        self.end_headers()

    def _forward(self) -> None:
        if self.command == "GET" and self.path == "/__health":
            self._answer(200, b"ok", "text/plain")
            return
        if not self.path.startswith(ALLOWED_PREFIXES):
            self._answer(403, b'{"message":"e2e_admin_relay: path not allowed"}',
                         "application/json")
            return

        length = int(self.headers.get("Content-Length") or 0)
        data = self.rfile.read(length) if length else None
        headers = {"apikey": KEY}
        for name in FORWARDED_HEADERS:
            value = self.headers.get(name)
            if value:
                headers[name] = value

        request = urllib.request.Request(
            UPSTREAM + self.path, data=data, headers=headers, method=self.command
        )
        try:
            with urllib.request.urlopen(request, timeout=TIMEOUT_SECONDS) as res:
                status, body = res.status, res.read()
                content_type = res.headers.get("Content-Type", "application/json")
        except urllib.error.HTTPError as err:  # 4xx/5xx: pass the verdict through
            status, body = err.code, err.read()
            content_type = err.headers.get("Content-Type", "application/json")
        except Exception as err:  # network: name it, never hang the suite
            status = 502
            body = f'{{"message":"e2e_admin_relay: {type(err).__name__}"}}'.encode()
            content_type = "application/json"
        self._answer(status, body, content_type)

    do_GET = do_POST = do_PATCH = do_PUT = do_DELETE = _forward

    def log_message(self, fmt: str, *args) -> None:
        # Method, path and status only — the key never reaches the job log.
        sys.stderr.write("e2e_admin_relay: " + (fmt % args) + "\n")


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8787
    ThreadingHTTPServer(("127.0.0.1", port), Relay).serve_forever()
