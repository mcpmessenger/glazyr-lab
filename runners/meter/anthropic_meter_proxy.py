#!/usr/bin/env python3
"""Transparent local HTTP->HTTPS metering proxy for Anthropic API calls.

Binds 127.0.0.1:<ephemeral_port> and forwards to https://api.anthropic.com.
Independently sums server-authoritative token usage from SSE (message_start +
message_delta) or JSON responses, records API auth mode booleans (never secrets),
captures wire-level tool names for arm-isolation proof, and detects quota/billing
errors immediately.
"""
import argparse
import http.client
import http.server
import json
import pathlib
import re
import signal
import socketserver
import ssl
import sys
import threading
import time

UPSTREAM_HOST = "api.anthropic.com"
UPSTREAM_PORT = 443
QUOTA_RE = re.compile(
    r"(429|rate[_ ]?limit|credit balance|insufficient|quota|overloaded|billing|incomplete_turn)",
    re.I,
)


class MeterState:
    def __init__(self, out_path: str):
        self.lock = threading.Lock()
        self.out_path = pathlib.Path(out_path)
        self.started_at = time.time()
        self.api_turns = 0
        self.http_requests = 0
        self.input_tokens = 0
        self.output_tokens = 0
        self.cache_creation_input_tokens = 0
        self.cache_read_input_tokens = 0
        self.has_x_api_key = False
        self.has_bearer_auth = False
        self.models_seen = []
        self.request_tools_union = []
        self.statuses = []
        self.errors = []
        self.quota_or_api_error = False
        self.per_turn = []

    def _add_unique(self, lst, val):
        if val and val not in lst:
            lst.append(val)

    def record_request_meta(self, path, has_x_api_key, has_bearer, model, tools, stream):
        with self.lock:
            self.http_requests += 1
            if has_x_api_key:
                self.has_x_api_key = True
            if has_bearer:
                self.has_bearer_auth = True
            if model:
                self._add_unique(self.models_seen, model)
            for t in tools:
                self._add_unique(self.request_tools_union, t)

    def record_message_result(self, status, turn_info, error_snippet=None):
        with self.lock:
            self.statuses.append(status)
            if status != 200:
                msg = {"status": status, "snippet": (error_snippet or "")[:500]}
                self.errors.append(msg)
                if status in (402, 429, 529) or (error_snippet and QUOTA_RE.search(error_snippet)):
                    self.quota_or_api_error = True
                return
            if turn_info is None:
                return
            self.api_turns += 1
            inp = int(turn_info.get("input_tokens", 0) or 0)
            out = int(turn_info.get("output_tokens", 0) or 0)
            cw = int(turn_info.get("cache_creation_input_tokens", 0) or 0)
            cr = int(turn_info.get("cache_read_input_tokens", 0) or 0)
            self.input_tokens += inp
            self.output_tokens += out
            self.cache_creation_input_tokens += cw
            self.cache_read_input_tokens += cr
            if turn_info.get("model"):
                self._add_unique(self.models_seen, turn_info["model"])
            self.per_turn.append(turn_info)

    def record_non_message_status(self, path, status, error_snippet=None):
        with self.lock:
            self.statuses.append(status)
            if status >= 400:
                self.errors.append({"path": path, "status": status, "snippet": (error_snippet or "")[:500]})
                if status in (402, 429, 529) or (error_snippet and QUOTA_RE.search(error_snippet)):
                    self.quota_or_api_error = True

    def summary(self):
        with self.lock:
            total = (
                self.input_tokens
                + self.output_tokens
                + self.cache_creation_input_tokens
                + self.cache_read_input_tokens
            )
            return {
                "http_requests": self.http_requests,
                "api_turns": self.api_turns,
                "input_tokens": self.input_tokens,
                "output_tokens": self.output_tokens,
                "cache_creation_input_tokens": self.cache_creation_input_tokens,
                "cache_read_input_tokens": self.cache_read_input_tokens,
                "total_tokens": total,
                "has_x_api_key": self.has_x_api_key,
                "has_bearer_auth": self.has_bearer_auth,
                "models_seen": list(self.models_seen),
                "request_tools_count": len(self.request_tools_union),
                "request_tools_union": sorted(self.request_tools_union),
                "statuses": list(self.statuses),
                "quota_or_api_error": self.quota_or_api_error,
                "errors": list(self.errors),
                "elapsed_s": round(time.time() - self.started_at, 3),
                "per_turn": list(self.per_turn),
            }

    def write(self):
        self.out_path.parent.mkdir(parents=True, exist_ok=True)
        self.out_path.write_text(json.dumps(self.summary(), indent=2), encoding="utf-8")


def parse_sse_line_into_usage(line_str, usage_acc, state_box):
    if line_str.startswith("event:"):
        state_box["event"] = line_str[6:].strip()
        return
    if not line_str.startswith("data:"):
        return
    data_str = line_str[5:].strip()
    if not data_str or data_str == "[DONE]":
        return
    try:
        obj = json.loads(data_str)
    except json.JSONDecodeError:
        return
    etype = obj.get("type") or state_box.get("event")
    if etype == "message_start":
        msg = obj.get("message") or {}
        if msg.get("model"):
            usage_acc["model"] = msg["model"]
        u = msg.get("usage") or {}
        for k in ("input_tokens", "output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"):
            if k in u and u[k] is not None:
                usage_acc[k] = int(u[k])
    elif etype == "message_delta":
        # In Anthropic SSE, message_delta.usage.output_tokens is cumulative; replace, never add.
        u = obj.get("usage") or {}
        for k in ("input_tokens", "output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"):
            if k in u and u[k] is not None:
                usage_acc[k] = int(u[k])
        if obj.get("delta", {}).get("stop_reason"):
            usage_acc["stop_reason"] = obj["delta"]["stop_reason"]
    elif etype == "error":
        state_box["sse_error"] = json.dumps(obj)[:500]


class ThreadingHTTPServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True


def make_handler(meter: MeterState, stop_event: threading.Event):
    ssl_ctx = ssl.create_default_context()

    class ProxyHandler(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, format, *args):
            return

        def _handle_control(self):
            if self.path == "/__meter__/shutdown":
                summary = meter.summary()
                meter.write()
                body = json.dumps(summary).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                self.wfile.flush()
                stop_event.set()
                return True
            if self.path == "/__meter__/status":
                body = json.dumps(meter.summary()).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                self.wfile.flush()
                return True
            return False

        def _forward(self):
            if self._handle_control():
                return
            content_len = int(self.headers.get("Content-Length", "0") or 0)
            req_body = self.rfile.read(content_len) if content_len > 0 else b""

            has_x_api_key = bool(self.headers.get("x-api-key") or self.headers.get("X-Api-Key"))
            auth_hdr = self.headers.get("Authorization") or self.headers.get("authorization") or ""
            has_bearer = auth_hdr.lower().startswith("bearer ")

            clean_path = self.path.split("?", 1)[0]
            is_messages = self.command == "POST" and clean_path.rstrip("/").endswith("/v1/messages")

            req_model = None
            req_tools = []
            req_stream = False
            if is_messages and req_body:
                try:
                    req_json = json.loads(req_body.decode("utf-8"))
                    req_model = req_json.get("model")
                    req_stream = bool(req_json.get("stream", False))
                    for t in req_json.get("tools") or []:
                        if isinstance(t, dict) and t.get("name"):
                            req_tools.append(t["name"])
                except Exception:
                    pass
            meter.record_request_meta(self.path, has_x_api_key, has_bearer, req_model, req_tools, req_stream)

            # Build upstream headers, forcing uncompressed responses for exact SSE/JSON parsing.
            fwd_headers = {}
            for k, v in self.headers.items():
                lk = k.lower()
                if lk in ("host", "accept-encoding", "connection", "proxy-connection", "content-length"):
                    continue
                fwd_headers[k] = v
            fwd_headers["Host"] = UPSTREAM_HOST
            fwd_headers["Accept-Encoding"] = "identity"
            fwd_headers["Connection"] = "close"
            if req_body:
                fwd_headers["Content-Length"] = str(len(req_body))

            conn = None
            try:
                conn = http.client.HTTPSConnection(UPSTREAM_HOST, UPSTREAM_PORT, timeout=240, context=ssl_ctx)
                conn.request(self.command, self.path, body=req_body if req_body else None, headers=fwd_headers)
                resp = conn.getresponse()

                resp_ct = (resp.getheader("Content-Type") or "").lower()
                is_sse = "text/event-stream" in resp_ct

                if is_sse and resp.status == 200 and is_messages:
                    self.send_response(resp.status, resp.reason)
                    for k, v in resp.getheaders():
                        lk = k.lower()
                        if lk in ("transfer-encoding", "content-length", "connection", "content-encoding"):
                            continue
                        self.send_header(k, v)
                    self.send_header("Connection", "close")
                    self.end_headers()
                    self.close_connection = True

                    usage_acc = {
                        "model": req_model,
                        "stream": True,
                        "input_tokens": 0,
                        "output_tokens": 0,
                        "cache_creation_input_tokens": 0,
                        "cache_read_input_tokens": 0,
                    }
                    state_box = {"event": None, "sse_error": None}
                    buf = b""
                    while True:
                        chunk = resp.read1(16384) if hasattr(resp, "read1") else resp.read(4096)
                        if not chunk:
                            break
                        self.wfile.write(chunk)
                        self.wfile.flush()
                        buf += chunk
                        while b"\n" in buf:
                            raw_line, buf = buf.split(b"\n", 1)
                            line_str = raw_line.decode("utf-8", errors="replace").rstrip("\r")
                            parse_sse_line_into_usage(line_str, usage_acc, state_box)
                    if buf:
                        line_str = buf.decode("utf-8", errors="replace").rstrip("\r")
                        parse_sse_line_into_usage(line_str, usage_acc, state_box)

                    if state_box.get("sse_error"):
                        meter.record_message_result(500, None, state_box["sse_error"])
                    else:
                        meter.record_message_result(200, usage_acc, None)
                else:
                    raw_body = resp.read()
                    self.send_response(resp.status, resp.reason)
                    for k, v in resp.getheaders():
                        lk = k.lower()
                        if lk in ("transfer-encoding", "content-length", "connection", "content-encoding"):
                            continue
                        self.send_header(k, v)
                    self.send_header("Content-Length", str(len(raw_body)))
                    self.send_header("Connection", "close")
                    self.end_headers()
                    self.close_connection = True
                    if raw_body:
                        self.wfile.write(raw_body)
                        self.wfile.flush()

                    text_snippet = raw_body.decode("utf-8", errors="replace") if raw_body else ""
                    if is_messages:
                        if resp.status == 200:
                            try:
                                rj = json.loads(text_snippet)
                                u = rj.get("usage") or {}
                                turn_info = {
                                    "model": rj.get("model") or req_model,
                                    "stream": False,
                                    "input_tokens": int(u.get("input_tokens", 0) or 0),
                                    "output_tokens": int(u.get("output_tokens", 0) or 0),
                                    "cache_creation_input_tokens": int(u.get("cache_creation_input_tokens", 0) or 0),
                                    "cache_read_input_tokens": int(u.get("cache_read_input_tokens", 0) or 0),
                                    "stop_reason": rj.get("stop_reason"),
                                }
                                meter.record_message_result(200, turn_info, None)
                            except Exception:
                                meter.record_message_result(200, None, None)
                        else:
                            meter.record_message_result(resp.status, None, text_snippet)
                    else:
                        meter.record_non_message_status(self.path, resp.status, text_snippet)
            except Exception as e:
                err_txt = json.dumps({"error": {"type": "proxy_error", "message": str(e)}}).encode("utf-8")
                meter.record_non_message_status(self.path, 502, str(e))
                try:
                    self.send_response(502)
                    self.send_header("Content-Type", "application/json")
                    self.send_header("Content-Length", str(len(err_txt)))
                    self.send_header("Connection", "close")
                    self.end_headers()
                    self.wfile.write(err_txt)
                    self.wfile.flush()
                except Exception:
                    pass
            finally:
                if conn is not None:
                    try:
                        conn.close()
                    except Exception:
                        pass

        def do_POST(self):
            self._forward()

        def do_GET(self):
            self._forward()

        def do_DELETE(self):
            self._forward()

        def do_PUT(self):
            self._forward()

    return ProxyHandler


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--ready-file", required=True)
    args = ap.parse_args()

    meter = MeterState(args.out)
    stop_event = threading.Event()
    server = ThreadingHTTPServer(("127.0.0.1", 0), make_handler(meter, stop_event))
    port = server.server_address[1]

    ready_path = pathlib.Path(args.ready_file)
    ready_path.parent.mkdir(parents=True, exist_ok=True)
    ready_path.write_text(str(port), encoding="utf-8")

    def on_sig(signum, frame):
        stop_event.set()

    signal.signal(signal.SIGTERM, on_sig)
    signal.signal(signal.SIGINT, on_sig)

    t = threading.Thread(target=server.serve_forever, daemon=True)
    t.start()
    try:
        while not stop_event.is_set():
            stop_event.wait(0.2)
    finally:
        meter.write()
        server.shutdown()
        server.server_close()


if __name__ == "__main__":
    main()
