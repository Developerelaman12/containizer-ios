"""Does the installer still fit siboot, and does its page lead from the first button to the end?

check.py <siboot.zip>            compares and says "ok"; siboot is only read, not run
check.py <siboot.zip> serve      a pretend siboot at 127.0.0.1:8931/: /walk/ presses all buttons itself, and what it sends is printed
"""
import ast
import contextlib
import hashlib
import json
import os
import sys
import time
import zipfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from types import SimpleNamespace

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Installer"))
import containizer

CSP = ("default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; img-src 'self' data: https:; "
       "media-src 'self' blob: mediastream:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'")
# What containizer.py uses of siboot, with the names of what it is given.
USED = {"main.main": ["argv", "restarted", "kept"], "main.say": ["text"], "main.lines": ["text", "how"], "main.first_start": [],
        "web.page": [], "app.App.install_run": ["self", "c", "custom"], "app.App.device": ["self"], "install.installed": [],
        "handoff.write_into": ["session", "target", "bundle_id", "record"], "pairing/flow.load_record": [], "app.App.apple": ["self"],
        "handoff._container": ["session", "bundle_id"], "handoff.write_checked": ["afc", "path", "data"], "log.line": None}
# Every question of an installation, in turn: kind, more, what the page must answer.
QUESTIONS = [
    ("loopback", {}, None), ("pairing", {}, True), ("mobile", {"stage": "offer"}, True), ("mobile", {"stage": "airplane_on"}, None),
    ("mobile", {"stage": "airplane_off"}, None), ("signin", {"email": ""}, {"email": "me@example.com", "password": "secret"}),
    ("code", {"options": ["sms:1\tText +996 12"]}, "123456"), ("choice", {"title": "Which team signs?", "options": ["Free: Me (A)"]}, "Free: Me (A)"),
    ("confirm", {"message": "It uses 2 of your 7 App IDs left this week."}, True)]
KEYS = "network pair connect signin download sign install finish".split()
PRESS = """<script>setInterval(() => { document.querySelectorAll("#page input").forEach(i => i.value ||= {email: "me@example.com", password: "secret", code: "123456"}[i.name]);
const b = document.querySelector("#page button[data-go]:not(:disabled), #page button[data-say], #page form button:not([type]):not(:disabled), #page button[data-pick]"); b?.click(); }, 400)</script><img src="wait.png">"""


class Pretend:
    """Goes on by itself where siboot does, waits for an answer where siboot does."""

    def __init__(self):
        self.custom = {"name": "Containizer", "version": "old"}
        self.task = self.run_at = self.asked_at = self.done = None
        self.sent, self.question = [], -1
        self.downloads = [{"file": "Custom (app.containizer).ipa"}, {"file": "Other.ipa"}]

    def state(self):
        now = time.time()
        if self.task and self.task["running"] and now - self.task["at"] > 1:
            self.task.update(running=False)
            self.custom = {"name": "Containizer", "version": "new"}
        kind, more, answer = QUESTIONS[self.question] if self.run_at and self.question < len(QUESTIONS) else (None, None, None)
        if kind and answer is None and now - self.asked_at > 1:
            self.next()
        if self.run_at and self.question == len(QUESTIONS) and now - self.asked_at > 1:
            self.run_at, self.done = None, {"title": "Containizer is installed", "notes": [], "trust": True}
        question = None
        if self.run_at and self.question < len(QUESTIONS):
            kind, more, _ = QUESTIONS[self.question]
            question = {"id": self.question + 1, "kind": kind, "title": "", "message": "", "options": [], "steps": [], "notes": [], "waiting": None, **more}
        at = min(self.question, 6)
        steps = [{"key": k, "title": k, "state": "done" if self.done or i < at else "active" if self.run_at and i == at else "pending"} for i, k in enumerate(KEYS)]
        return {"question": question, "pairing": None, "custom": self.custom, "task": self.task, "downloads": self.downloads, "device": {"vpn": True},
                "run": {"running": bool(self.run_at), "steps": steps, "progress": 50, "error": None, "done": self.done}}

    def next(self):
        self.question, self.asked_at = self.question + 1, time.time()

    def act(self, r):
        a = r["action"]
        if a == "check":
            return {"ok": True, "on": True}
        self.sent.append(r)
        if a == "custom_link":
            self.task = {"running": True, "progress": 40, "error": "", "at": time.time()}
        elif a == "install":
            if self.custom["version"] == "old":
                return {"ok": False, "message": "the old file"}
            self.run_at = time.time()
            self.next()
        elif a == "answer":
            if self.question + 1 != r["id"] or r["value"] != QUESTIONS[self.question][2]:
                return {"ok": False, "message": "not the answer"}
            self.next()
        elif a == "delete_download":
            self.downloads = [d for d in self.downloads if d["file"] != r["file"]]
        return {"ok": True}

    def verdict(self):
        want = ["dismiss", "custom_link", "install"] + ["answer"] * sum(q[2] is not None for q in QUESTIONS) + ["delete_download"]
        got = [r["action"] for r in self.sent]
        good = got == want and self.done and [d["file"] for d in self.downloads] == ["Other.ipa"]
        return "walk ok" if good else f"WALK BROKEN: {got}"


def serve():
    pretend = Pretend()

    class Page(BaseHTTPRequestHandler):
        def log_message(self, *_): pass

        def out(self, body, kind):
            self.send_response(200)
            for name, value in (("Content-Type", kind), ("Content-Security-Policy", CSP), ("Content-Length", str(len(body)))):
                self.send_header(name, value)
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            if self.path.endswith("wait.png"):
                # A browser that takes a picture waits for this one.
                until = time.time() + 45
                while time.time() < until and not (pretend.done and len(pretend.downloads) == 1): time.sleep(0.2)
                time.sleep(1.5)
                print(pretend.verdict(), flush=True)
                return self.out(b"", "image/png")
            if self.path.endswith("api/state"):
                return self.out(json.dumps(pretend.state()).encode(), "application/json")
            self.out(containizer.page("https://example.com/Containizer.ipa").replace(b"</html>", PRESS.encode() + b"</html>"), "text/html; charset=utf-8")

        def do_POST(self):
            sent = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or b"null")
            self.out(json.dumps(pretend.act(sent) if sent else {}).encode(), "application/json")

    ThreadingHTTPServer(("127.0.0.1", 8931), Page).serve_forever()


def fits(path):
    with open(path, "rb") as file:
        assert hashlib.sha256(file.read()).hexdigest() == containizer.SIBOOT, "another siboot.zip"
    with zipfile.ZipFile(path) as z:
        for name, given in USED.items():
            module, *rest = name.split(".")
            found = ast.parse(z.read(f"siboot/{module}.py"))
            for part in rest:
                found = next((n for n in found.body if isinstance(n, (ast.FunctionDef, ast.ClassDef)) and n.name == part), None)
                assert found, f"siboot has no {name}"
            assert given is None or [a.arg for a in found.args.args] == given, f"{name} takes something else"
        assert b"\nOPENABLE = (" in z.read("siboot/web.py")
    assert containizer.russian("\x1b[1msiboot runs in this window.\x1b[0m").startswith("Установщик открыт")
    assert containizer.russian("http://127.0.0.1:1/x/") == "http://127.0.0.1:1/x/" and containizer.russian("Type quit to close it") is None
    assert b"{/*links*/}" not in containizer.page("x") and b"</script><b>" not in containizer.page("</script><b>")
    # The app reads the same file in its own checks.
    computer = SimpleNamespace(keychain_id=bytes(range(16)), adi_pb=b"made up", server="https://ani.example.com")
    account = SimpleNamespace(email="me@example.com", adsid="000123-05-abc", xcode_token="token", xcode_expiry_ms=1800000000000)
    made = containizer.sign_in(SimpleNamespace(anisette=computer, anisette_lock=contextlib.nullcontext()), account, "TEAM123456")
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "sign-in.json"), "rb") as file:
        assert json.loads(made) == json.load(file), made.decode()
    print("ok")


serve() if sys.argv[2:] == ["serve"] else fits(sys.argv[1])
