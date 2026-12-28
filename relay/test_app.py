import io
import json
import unittest
from relay.app import Relay

WRITE = "w" * 40
READ = "r" * 40
TRACK = {"state": "playing", "title": "Test", "artist": "Artist", "position": 3, "duration": 20, "rate": 1}


class RelayTests(unittest.TestCase):
    def setUp(self):
        self.now = 100
        self.app = Relay(WRITE, READ, lambda: self.now, lambda: 1234)

    def call(self, method, token=None, data=None, path="/v1/playback", raw=None, content_type="application/json"):
        body = raw if raw is not None else json.dumps(data).encode()
        env = {"REQUEST_METHOD": method, "PATH_INFO": path, "HTTP_AUTHORIZATION": "Bearer " + (token or ""), "CONTENT_TYPE": content_type, "CONTENT_LENGTH": str(len(body)), "wsgi.input": io.BytesIO(body)}
        statuses = []
        result = self.app(env, lambda status, headers: statuses.append(status))
        return int(statuses[0][:3]), json.loads(b"".join(result))

    def test_health(self):
        self.assertEqual(self.call("GET", path="/health")[1]["discord_publisher"], "disabled")

    def test_scoped_keys(self):
        for method, key in [("GET", WRITE), ("POST", READ), ("GET", None), ("POST", None)]:
            self.assertEqual(self.call(method, key, TRACK)[0], 401)

    def test_playback_and_expiry(self):
        self.assertEqual(self.call("POST", WRITE, TRACK)[0], 200)
        self.assertEqual(self.call("GET", READ)[1]["playback"]["title"], "Test")
        self.now += 74
        self.assertIsNotNone(self.call("GET", READ)[1]["playback"])
        self.now += 1
        self.assertIsNone(self.call("GET", READ)[1]["playback"])

    def test_stop(self):
        self.call("POST", WRITE, TRACK)
        self.assertEqual(self.call("POST", WRITE, {"state": "stopped"})[0], 200)
        self.assertIsNone(self.call("GET", READ)[1]["playback"])

    def test_pause_and_rate_limit(self):
        self.call("POST", WRITE, TRACK)
        self.assertEqual(self.call("POST", WRITE, TRACK)[0], 429)
        self.now += 2
        self.assertEqual(self.call("POST", WRITE, {**TRACK, "state": "paused", "rate": 0})[0], 200)
        self.assertEqual(self.call("GET", READ)[1]["playback"]["state"], "paused")

    def test_invalid(self):
        for data in [None, [], {"state": "playing"}, {**TRACK, "duration": float("nan")}, {**TRACK, "position": True}, {**TRACK, "position": 30}, {**TRACK, "extra": "no"}, {**TRACK, "title": "x"*257}]:
            self.assertEqual(self.call("POST", WRITE, data)[0], 400)
        self.assertEqual(self.call("POST", WRITE, raw=b"{" )[0], 400)
        self.assertEqual(self.call("POST", WRITE, raw=b"x"*4097)[0], 413)
        self.assertEqual(self.call("POST", WRITE, TRACK, content_type="text/plain")[0], 415)

    def test_invalid_config(self):
        for a,b in [("", READ), (WRITE, WRITE), (None, READ), ("é"*40, READ)]:
            with self.assertRaises(ValueError):
                Relay(a,b)


if __name__ == "__main__":
    unittest.main()
