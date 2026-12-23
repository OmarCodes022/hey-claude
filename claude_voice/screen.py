"""The Mac app: it draws the pop-up, and sends back what it hears."""
import json
import subprocess
import threading

from .config import APP, ROOT, SOCKET


class Screen:
    def __init__(self, on_event):
        self.on_event = on_event
        self._lock = threading.Lock()
        self._output = None
        self._shown = {"state": "idle", "text": ""}
        self._ducking = False

    @staticmethod
    def launch():
        if not APP.exists():
            subprocess.run([ROOT / "app/build.sh"], check=True, stderr=subprocess.DEVNULL)
        subprocess.run(["open", "-g", "-n", APP, "--args", str(SOCKET)], check=True)

    def serve(self, lines, output):
        """Talk to one connected app until it closes."""
        with self._lock:
            self._output = output
        self._send(self._shown)
        self.on_event({"connected": True})
        for line in lines:
            self.on_event(json.loads(line))

    def show(self, state, text="", card=None):
        wanted = {"state": state, "text": text, **(card or {})}
        if wanted != self._shown:
            self._shown = wanted
            self._send(wanted)

    def duck(self, on):
        """Turn down what other apps are playing."""
        if on != self._ducking:
            self._ducking = on
            self._send({"duck": on})

    def flash(self, state, card=None):
        """Show something for a moment: "cancelled", or a card from media.py."""
        self._send({"flash": state, **(card or {})})

    def expect(self, names):
        """Names it should recognise when you say them."""
        self._send({"names": names})

    def _send(self, message):
        with self._lock:
            try:
                if self._output:
                    self._output.write(json.dumps(message).encode() + b"\n")
            except OSError:
                self._output = None
