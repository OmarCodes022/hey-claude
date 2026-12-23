"""Controls other apps through the small helper app in hands-app/."""
import itertools
import json
import queue
import subprocess
import threading
import time

from .config import HANDS_APP, ROOT, SOCKET

RETURN = 36


class HandsError(RuntimeError):
    pass


def running_apps():
    """Names of the apps that are open, as shown in the Dock."""
    script = """ObjC.import('AppKit'); $.NSWorkspace.sharedWorkspace.runningApplications.js
        .filter(app => app.activationPolicy == 0).map(app => app.localizedName.js).join('\\n')"""
    try:
        return subprocess.run(["osascript", "-l", "JavaScript", "-e", script],
                              capture_output=True, text=True, timeout=3).stdout.strip().split("\n")[:40]
    except subprocess.TimeoutExpired:
        return []


class Hands:
    def __init__(self):
        self._lock = threading.Lock()
        self._numbers = itertools.count(1)
        self._answers = queue.Queue()
        self._output = None

    @staticmethod
    def launch():
        if not HANDS_APP.exists():
            subprocess.run([ROOT / "hands-app/build.sh"], check=True, stderr=subprocess.DEVNULL)
        subprocess.run(["open", "-g", "-n", HANDS_APP, "--args", str(SOCKET)], check=True)

    def serve(self, lines, output):
        """Talk to the connected helper until it closes."""
        self._output = output
        try:
            for line in lines:
                self._answers.put(json.loads(line))
        finally:
            self._output = None

    def check(self, tell, patience=15):
        """After starting: if the Accessibility switch is off, let macOS ask for it and say so once."""
        deadline = time.monotonic() + patience
        while not self._output and time.monotonic() < deadline:
            time.sleep(0.2)
        if not self.allowed(ask=True):
            tell("To control your Mac, I need one switch. Turn on Claude Voice Hands under Accessibility.")

    def allowed(self, ask=False):
        """Whether the Accessibility switch is on. With ask, macOS shows where to find it."""
        return bool(self._output) and self._do("status", ask=ask)["ok"]

    def find(self, app, role=None, text=None, limit=200):
        return self._checked("find", app=app, role=role, text=text, limit=limit)["elements"]

    def wait_for(self, app, role=None, text=None, matching=lambda element: True, timeout=6):
        """The first fitting element, as soon as it appears, or None."""
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            for element in self.find(app, role, text):
                if matching(element):
                    return element
            time.sleep(0.25)
        return None

    def press(self, element):
        self._checked("press", element=element["id"])

    def focus(self, element):
        self._checked("focus", element=element["id"])

    def type(self, app, text):
        self._checked("type", app=app, text=text)

    def key(self, app, code, flags=0):
        self._checked("key", app=app, code=code, flags=flags)

    def menu(self, app, *path):
        self._checked("menu", app=app, path=path)

    def _checked(self, move, **details):
        answer = self._do(move, **details)
        if not answer["ok"]:
            reason = {"not allowed": "I need the Accessibility switch for Claude Voice Hands first",
                      "not running": f"{details.get('app')} is not open"}
            raise HandsError(reason.get(answer.get("error"), f"That did not work: {move}"))
        return answer

    def _do(self, move, **details):
        with self._lock:
            if not self._output:
                raise HandsError("My hands are not connected")
            number = next(self._numbers)
            message = {"id": number, "do": move, **{key: value for key, value in details.items() if value is not None}}
            self._output.write(json.dumps(message).encode() + b"\n")
            while True:
                try:
                    answer = self._answers.get(timeout=10)
                except queue.Empty:
                    raise HandsError("My hands did not answer") from None
                if answer.get("id") == number:
                    return answer
