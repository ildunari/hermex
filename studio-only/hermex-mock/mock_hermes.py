#!/usr/bin/env python3
"""Minimal stateful mock of the hermes-webui API, for simulator validation of
the session-list refresh work.

Only the endpoints the session list touches are implemented. Every request is
logged to a JSONL file so a test can count exactly how many /api/sessions
fetches a burst of triggers produced.

Control plane (not part of the real API, prefixed /__ctl):
  POST /__ctl/mode/{ok|dead}      -> serve normally / fail every API request
  POST /__ctl/session/{id}/title  -> body: raw title text, mutates a row
  POST /__ctl/session/new         -> body: raw title, appends a new row
  POST /__ctl/stream/{id}/{alive|dead|gone}
  POST /__ctl/reset_counts
  GET  /__ctl/counts              -> {"/api/sessions": N, ...}
  GET  /__ctl/log                 -> JSONL request log
"""
import json
import os
import sys
import threading
import time
from collections import Counter
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

LOG_PATH = os.environ.get("MOCK_LOG", "/tmp/hermex-mock/requests.jsonl")
os.makedirs(os.path.dirname(LOG_PATH), exist_ok=True)

LOCK = threading.Lock()
COUNTS = Counter()
MODE = {"value": "ok"}          # "ok" | "dead"
NOW = time.time()

def _fresh_sessions():
    """The canonical fixture rows, rebuilt with timestamps relative to now."""
    now = time.time()
    return {
        "sess-alpha": {
            "session_id": "sess-alpha",
            "title": "Alpha session",
            "workspace": "/tmp/alpha",
            "model": "opus",
            "message_count": 4,
            "created_at": now - 3600,
            "updated_at": now - 300,
            "last_message_at": now - 300,
            "pinned": False,
            "archived": False,
            "is_streaming": False,
            "active_stream_id": None,
        },
        "sess-bravo": {
            "session_id": "sess-bravo",
            "title": "Bravo session",
            "workspace": "/tmp/bravo",
            "model": "opus",
            "message_count": 9,
            "created_at": now - 7200,
            "updated_at": now - 1800,
            "last_message_at": now - 1800,
            "pinned": False,
            "archived": False,
            "is_streaming": False,
            "active_stream_id": None,
        },
        "sess-charlie": {
            "session_id": "sess-charlie",
            "title": "Charlie streaming",
            "workspace": "/tmp/charlie",
            "model": "opus",
            "message_count": 2,
            "created_at": now - 600,
            "updated_at": now - 60,
            "last_message_at": now - 60,
            "pinned": False,
            "archived": False,
            "is_streaming": True,
            "active_stream_id": "stream-charlie",
        },
    }


SESSIONS = _fresh_sessions()

# stream_id -> "alive" | "dead" | "gone"  (gone = 500s, simulating a restarted server)
STREAMS = {"stream-charlie": "alive"}


def log_request(path, query, status):
    entry = {
        "t": time.time(),
        "path": path,
        "query": query,
        "status": status,
        "mode": MODE["value"],
    }
    with open(LOG_PATH, "a") as fh:
        fh.write(json.dumps(entry) + "\n")


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass  # silence stderr spam

    def _send(self, status, payload, raw=False):
        body = payload if raw else json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _read_body(self):
        length = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(length).decode() if length else ""

    # ---------- control plane ----------
    def _handle_ctl(self, path):
        parts = [p for p in path.split("/") if p][1:]  # drop "__ctl"
        body = self._read_body()

        if parts[:1] == ["mode"]:
            MODE["value"] = parts[1]
            return self._send(200, {"ok": True, "mode": MODE["value"]})

        if parts[:1] == ["counts"]:
            return self._send(200, dict(COUNTS))

        if parts[:1] == ["reset_counts"]:
            COUNTS.clear()
            open(LOG_PATH, "w").close()
            return self._send(200, {"ok": True})

        # Restore the original fixture rows so each test starts hermetic.
        # `/__ctl/reset_state/static` additionally drops the streaming row: a
        # row polling once a second keeps mutating the UI, which slows XCUITest
        # element queries to a crawl and makes "rapid" navigation impossible.
        if parts[:1] == ["reset_state"]:
            static = parts[1:2] == ["static"]
            with LOCK:
                SESSIONS.clear()
                SESSIONS.update(_fresh_sessions())
                STREAMS.clear()
                if static:
                    del SESSIONS["sess-charlie"]
                else:
                    STREAMS.update({"stream-charlie": "alive"})
            COUNTS.clear()
            open(LOG_PATH, "w").close()
            MODE["value"] = "ok"
            return self._send(200, {"ok": True, "sessions": list(SESSIONS), "static": static})

        if parts[:1] == ["log"]:
            data = open(LOG_PATH, "rb").read() if os.path.exists(LOG_PATH) else b""
            return self._send(200, data, raw=True)

        if parts[:1] == ["session"] and parts[2:3] == ["title"]:
            sid = parts[1]
            with LOCK:
                if sid in SESSIONS:
                    SESSIONS[sid]["title"] = body
                    SESSIONS[sid]["updated_at"] = time.time()
                    SESSIONS[sid]["last_message_at"] = time.time()
            return self._send(200, {"ok": True})

        if parts[:2] == ["session", "new"]:
            sid = "sess-%d" % int(time.time() * 1000 % 1000000)
            with LOCK:
                SESSIONS[sid] = {
                    "session_id": sid, "title": body or "New server session",
                    "workspace": "/tmp/new", "model": "opus", "message_count": 1,
                    "created_at": time.time(), "updated_at": time.time(),
                    "last_message_at": time.time(), "pinned": False,
                    "archived": False, "is_streaming": False, "active_stream_id": None,
                }
            return self._send(200, {"ok": True, "session_id": sid})

        if parts[:1] == ["stream"]:
            STREAMS[parts[1]] = parts[2]
            if parts[2] in ("dead", "gone"):
                with LOCK:
                    for s in SESSIONS.values():
                        if s.get("active_stream_id") == parts[1] and parts[2] == "dead":
                            s["is_streaming"] = False
                            s["active_stream_id"] = None
            return self._send(200, {"ok": True})

        # Re-arm a row as actively streaming against a given stream id, so the
        # dead-stream path can be exercised without a full server restart.
        if parts[:1] == ["arm"]:
            sid, stream_id, state = parts[1], parts[2], parts[3]
            STREAMS[stream_id] = state
            with LOCK:
                if sid in SESSIONS:
                    SESSIONS[sid]["is_streaming"] = True
                    SESSIONS[sid]["active_stream_id"] = stream_id
                    SESSIONS[sid]["updated_at"] = time.time()
                    SESSIONS[sid]["last_message_at"] = time.time()
            return self._send(200, {"ok": True, "armed": sid, "stream": stream_id, "state": state})

        return self._send(404, {"error": "unknown control"})

    # ---------- API ----------
    def _dispatch(self, method):
        parsed = urlparse(self.path)
        path, query = parsed.path, parsed.query

        if path.startswith("/__ctl"):
            return self._handle_ctl(path)

        COUNTS[path] += 1

        # Dead mode: every API call fails with a transient-unavailable status so
        # the app's CacheFallbackPolicy takes the cache branch.
        if MODE["value"] == "dead" and path != "/health":
            log_request(path, query, 503)
            return self._send(503, {"error": "server unavailable"})
        if MODE["value"] == "dead" and path == "/health":
            log_request(path, query, 503)
            return self._send(503, {"error": "server unavailable"})

        if path == "/health":
            log_request(path, query, 200)
            return self._send(200, {"status": "ok"})

        if path == "/api/auth/status":
            log_request(path, query, 200)
            return self._send(200, {"auth_enabled": False, "password_auth_enabled": False})

        if path == "/api/sessions":
            with LOCK:
                rows = [dict(s) for s in SESSIONS.values() if not s["archived"]]
            log_request(path, query, 200)
            return self._send(200, {
                "sessions": rows, "archived_count": 0,
                "server_time": time.time(), "server_tz": "UTC",
            })

        if path == "/api/chat/stream/status":
            sid = parse_qs(query).get("stream_id", [""])[0]
            state = STREAMS.get(sid, "gone")
            if state == "gone":
                log_request(path, query, 500)
                return self._send(500, {"error": "stream not found"})
            log_request(path, query, 200)
            return self._send(200, {"active": state == "alive", "stream_id": sid})

        if path == "/api/profiles":
            log_request(path, query, 200)
            return self._send(200, {
                "profiles": [{"name": "default", "display_name": "Default"}],
                "active": "default", "single_profile_mode": True,
            })

        if path == "/api/projects":
            log_request(path, query, 200)
            return self._send(200, {"projects": []})

        if path == "/api/models":
            log_request(path, query, 200)
            return self._send(200, {"models": []})

        log_request(path, query, 200)
        return self._send(200, {"ok": True})

    def do_GET(self):
        self._dispatch("GET")

    def do_POST(self):
        self._dispatch("POST")


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8799
    open(LOG_PATH, "w").close()
    server = ThreadingHTTPServer(("0.0.0.0", port), Handler)
    print("mock hermes listening on 0.0.0.0:%d log=%s" % (port, LOG_PATH), flush=True)
    server.serve_forever()
