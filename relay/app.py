"""Single-account, in-memory playback relay. No Discord credentials or publishing."""
import hmac
import json
import os
import threading
import time

MAX_BODY = 4096
TTL = 75
MIN_INTERVAL = 2


def validate(data):
    if not isinstance(data, dict):
        raise ValueError("Expected an object")
    if data == {"state": "stopped"}:
        return data
    allowed = {"state", "title", "artist", "album", "position", "duration", "rate"}
    if set(data) - allowed or data.get("state") not in ("playing", "paused"):
        raise ValueError("Invalid playback state or fields")
    result = {"state": data["state"]}
    for key in ("title", "artist", "album"):
        val = data.get(key, "")
        if not isinstance(val, str) or len(val) > 256:
            raise ValueError("Invalid text field")
        result[key] = val.strip()
    if not result["title"]:
        raise ValueError("Title required")
    for key in ("position", "duration", "rate"):
        val = data.get(key)
        if val is None:
            continue
        if isinstance(val, bool) or not isinstance(val, (int, float)) or not 0 <= val <= (4 if key == "rate" else 86400):
            raise ValueError("Invalid playback timing")
        result[key] = float(val)
    if result.get("duration", 0) and result.get("position", 0) > result["duration"]:
        raise ValueError("Position exceeds duration")
    return result


class Relay:
    def __init__(self, write_key, read_key, clock=time.monotonic, wall=time.time):
        if not all(isinstance(k, str) and k.isascii() and len(k) >= 32 and not any(c.isspace() for c in k) for k in (write_key, read_key)) or write_key == read_key:
            raise ValueError("Configure two distinct randomly generated API keys (32+ ASCII characters)")
        self.write_key, self.read_key = write_key, read_key
        self.clock, self.wall = clock, wall
        self.lock = threading.Lock()
        self.state = None
        self.updated = None
        self.last_write = None

    @staticmethod
    def response(start, status, body):
        raw = json.dumps(body, allow_nan=False).encode("utf-8")
        start(status, [("Content-Type", "application/json"), ("Content-Length", str(len(raw)),), ("Cache-Control", "no-store"), ("X-Content-Type-Options", "nosniff")])
        return [raw]

    def __call__(self, env, start):
        def reply(status, body):
            return self.response(start, status, body)
        method, path = env["REQUEST_METHOD"], env["PATH_INFO"]
        if (method, path) == ("GET", "/health"):
            return reply("200 OK", {"ok": True, "discord_publisher": "disabled"})
        if path != "/v1/playback":
            return reply("404 Not Found", {"error": "not_found"})
        if method not in ("GET", "POST"):
            return reply("405 Method Not Allowed", {"error": "method_not_allowed"})
        token = env.get("HTTP_AUTHORIZATION", "")
        key = self.read_key if method == "GET" else self.write_key
        if not hmac.compare_digest(token.encode("utf-8"), ("Bearer " + key).encode("ascii")):
            return reply("401 Unauthorized", {"error": "unauthorized"})
        if method == "GET":
            with self.lock:
                if self.updated is not None and self.clock() - self.updated >= TTL:
                    self.state, self.updated = None, None
                result = {"playback": self.state, "discord_publisher": "disabled"}
            return reply("200 OK", result)
        if env.get("CONTENT_TYPE", "").split(";", 1)[0] != "application/json":
            return reply("415 Unsupported Media Type", {"error": "expected_json"})
        try:
            length = int(env.get("CONTENT_LENGTH", ""))
        except ValueError:
            return reply("411 Length Required", {"error": "length_required"})
        if not 0 < length <= MAX_BODY:
            return reply("413 Payload Too Large", {"error": "invalid_length"})
        try:
            raw = env["wsgi.input"].read(length)
            if len(raw) != length:
                raise ValueError("incomplete request")
            data = validate(json.loads(raw))
        except (ValueError, UnicodeError, RecursionError, OverflowError):
            return reply("400 Bad Request", {"error": "invalid_playback"})
        with self.lock:
            now = self.clock()
            if data["state"] == "stopped":
                self.state, self.updated = None, None
            else:
                if self.last_write is not None and now - self.last_write < MIN_INTERVAL:
                    return reply("429 Too Many Requests", {"error": "slow_down"})
                self.state = {**data, "received_at": int(self.wall())}
                self.updated = self.last_write = now
        return reply("200 OK", {"accepted": True, "discord_publisher": "disabled"})


def create_app():
    return Relay(os.environ.get("RELAY_WRITE_KEY"), os.environ.get("RELAY_READ_KEY"))
