#!/usr/bin/env python3
"""「[Opus 5.6] A node for the widget to ask in run.sh: its rows as teranos/QNTX server/usage/widget.go answers them,」
「[Opus 5.6] with amounts that are made up. What it is asked it writes to a log, a line each. Asked for /be/down it answers」
「[Opus 5.6] the widget 503 from then on, for /be/ended 401, and for /be/up its rows again. For /be/lost it does what is」
「[Opus 5.6] pressed and hangs up without a word, and for /be/gone it does so whatever the widget asks.」
「[Opus 5.6] /asked is how often the widget asked for its rows.」

    node.py <certificate> <key> <log>
"""
import json
import ssl
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

CERTIFICATE, KEY, LOG = sys.argv[1:4]
stands = {"as": "up", "asked": 0}
SESSION = "a-session-of-the-run"
most = {"Azure": 1, "AWS": 40, "Google": 20, "GitHub": 25}


def rows():
    def keys(name):
        return {"more": "+$1", "says": "max $%d a month" % most[name], "less": "−$1"}
    return {"now": "2026-12-28T12:00:00Z", "rows": [
        {"name": "Sentry Spans", "used": "5M", "of": "5M", "says": "out, back 11 Jan", "share": 1, "heading": 1},
        {"name": "Sentry Errors", "used": "1500", "of": "2000", "says": "runs out 6 Jan, back 11 Jan", "share": 0.75, "heading": 1},
        {"name": "Azure", "used": "$0.40", "of": "$%d" % most["Azure"], "says": "$2.10 today from credit, $150 left",
         "share": 0.4 / most["Azure"], "heading": 0.6 / most["Azure"], "keys": dict(keys("Azure"), says="max $%d a day" % most["Azure"])},
        {"name": "Claude", "used": "60%", "of": "100%", "says": "85% by Wed 20:00", "share": 0.6, "heading": 0.85},
        {"name": "AWS", "used": "$30", "of": "$%d" % most["AWS"], "says": "$34.50 by 1 Jan", "share": 30 / most["AWS"],
         "heading": 34.5 / most["AWS"], "keys": keys("AWS")},
        {"name": "GitHub", "used": "$9", "of": "$%d" % most["GitHub"], "says": "until 1 Jan", "share": 9 / most["GitHub"],
         "heading": 10 / most["GitHub"], "keys": keys("GitHub")},
        {"name": "Google", "used": "", "says": "", "share": 0, "heading": 0,
         "why": "Google answered 403: the billing account is not read by this node"},
    ]}


class Node(BaseHTTPRequestHandler):
    def answers(self, status, said, kind="application/json"):
        raw = said if isinstance(said, bytes) else json.dumps(said).encode()
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)
        with open(LOG, "a") as log:
            log.write("%s %s %d %s\n" % (self.command, self.path, status, self.headers.get("User-Agent", "")))

    def asked(self):
        sent = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        if self.path.startswith("/ix/sentry/"):
            failure = json.loads(sent.split(b"\n")[2])["contexts"]["sacred_error"]
            with open(LOG, "a") as log:
                log.write("FAILED %s: %s %s\n" % (failure.get("title"), failure.get("why"), failure.get("trace")))
        if self.path == "/":
            page = "<body style='background:#111'><script>localStorage.setItem('qntx.session', %s)</script><h1>logged in</h1>" % json.dumps(SESSION)
            return self.answers(200, page.encode(), "text/html")
        if self.path.startswith("/be/"):
            stands["as"] = self.path.removeprefix("/be/")
            return self.answers(200, {})
        if self.path == "/asked":
            return self.answers(200, stands["asked"])
        if self.path.startswith("/api/usage/widget"):
            stands["asked"] += 1
        if not self.path.startswith("/api/usage/widget"):
            return self.answers(200, {})
        if stands["as"] == "ended" or self.headers.get("Authorization") != "Bearer " + SESSION:
            return self.answers(401, {})
        if stands["as"] == "down":
            return self.answers(503, {"id": "run-1", "severity": "error", "context": {"surface": "usage"}, "title": "the run's node is down",
                                      "why": "it was asked to be, to see what the widget says of it", "at": "2026-12-28T12:00:00Z"})
        if self.command == "POST":
            step = json.loads(sent)
            most[step["row"]] = max(1, most[step["row"]] + step["by"])
        if stands["as"] == "gone" or (stands["as"] == "lost" and self.command == "POST"):
            with open(LOG, "a") as log:
                log.write("UNANSWERED %s %s\n" % (self.command, sent.decode()))
            self.close_connection = True
            return None
        return self.answers(200, rows())

    do_GET = do_POST = asked

    def log_message(self, *said):
        pass


context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(CERTIFICATE, KEY)


class Serves(ThreadingHTTPServer):
    """「[Opus 5.6] TLS is agreed on in each connection's own thread. Agreed on where they are taken in, one connection that」
    「[Opus 5.6] said nothing kept every other waiting (run 52346657296: a request timed out after a minute, unanswered).」
    """

    def finish_request(self, request, client_address):
        request.settimeout(30)
        try:
            agreed = context.wrap_socket(request, server_side=True)
        except OSError as failed:
            with open(LOG, "a") as log:
                log.write("NO TLS %s\n" % failed)
            return
        with agreed:
            super().finish_request(agreed, client_address)


Serves(("localhost", 8443), Node).serve_forever()
