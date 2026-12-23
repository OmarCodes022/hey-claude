"""A Claude Code process that stays running, so each turn skips the startup time."""
import json
import queue
import subprocess
import threading
import time

from .config import CLAUDE, MODEL, STATE


class ClaudeError(RuntimeError):
    pass


class ClaudeProcess:
    def __init__(self, system_prompt, *args, model=None):
        self.command = [
            CLAUDE, "-p", "--name", "Voice assistant", "--model", model or MODEL, "--system-prompt", system_prompt,
            "--setting-sources", "", "--strict-mcp-config", "--verbose",
            "--input-format", "stream-json", "--output-format", "stream-json", *args,
        ]
        self.process = None
        self.session_id = None
        self.cancelled = False

    def ask(self, text, timeout=60):
        """Send one turn and return every event up to its result. timeout can be a function, if it depends on what happens."""
        self.cancelled = False
        if not self.process or self.process.poll() is not None:
            self._start()
        message = {"type": "user", "message": {"role": "user", "content": text}}
        try:
            self.process.stdin.write(json.dumps(message) + "\n")
            self.process.stdin.flush()
        except OSError as error:
            self.stop()
            raise ClaudeError("Claude stopped unexpectedly") from error
        return self._read_turn(time.monotonic(), timeout if callable(timeout) else lambda: timeout)

    def stop(self):
        process, self.process = self.process, None  # it can be stopped from two sides at once
        if process:
            process.kill()
            process.wait()

    def cancel(self):
        """End the turn that is going on. The next one still remembers what came before."""
        self.cancelled = True
        self.stop()

    def renew(self):
        """Forget everything, and be ready for the next turn."""
        self.stop()
        self.session_id = None
        self._start()

    def _start(self):
        STATE.mkdir(exist_ok=True)
        resume = ["--resume", self.session_id] if self.session_id else []
        self.process = subprocess.Popen(
            self.command + resume, cwd=STATE, text=True,
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        )
        self.lines = queue.Queue()
        threading.Thread(target=self._pump, args=(self.process, self.lines), daemon=True).start()

    @staticmethod
    def _pump(process, lines):
        for line in process.stdout:
            lines.put(line)
        lines.put(None)

    def _read_turn(self, started, limit):
        events = []
        while True:
            try:
                line = self.lines.get(timeout=0.5)
            except queue.Empty:
                if time.monotonic() - started < limit():
                    continue
                line = None
            if line is None:
                self.stop()
                raise ClaudeError("Claude did not answer")
            event = json.loads(line)
            events.append(event)
            self.session_id = event.get("session_id") or self.session_id
            if event.get("type") == "result":
                if event.get("is_error"):
                    raise ClaudeError(str(event.get("result") or "Claude returned an error"))
                return events
