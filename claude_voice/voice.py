"""Speaks one sentence at a time, on whichever speaker is chosen in the settings."""
import queue
import signal
import subprocess
import threading
import time

from .config import setting

TAIL = 0.6  # wireless speakers finish a little after `say` does


def pick_device(listing, wanted):
    """Find a speaker in the output of `say -a ?`, where each line is an id and a name."""
    names = [line.strip().partition(" ")[2] for line in listing.splitlines()]
    return next((name for name in names if wanted and name.startswith(wanted)), None)


def start_saying(text):
    """Start speaking. Without a chosen speaker, or if it is gone, macOS uses its own output."""
    listing = subprocess.run(["say", "-a", "?"], capture_output=True, text=True).stdout
    device = pick_device(listing, setting("speaker"))
    process = subprocess.Popen(["say", *(["-a", device] if device else []), "-f", "-"],
                               stdin=subprocess.PIPE, text=True)
    process.stdin.write(text)
    process.stdin.close()
    return process


class Reading:
    """Stands in for the voice when it has to be quiet: lasts about as long as reading the text."""

    def __init__(self, text):
        self._stopped = threading.Event()
        self._seconds = 1.5 + len(text) / 18

    def wait(self):
        self._stopped.wait(self._seconds)
        self._stopped.set()

    def poll(self):
        return 0 if self._stopped.is_set() else None

    def terminate(self):
        self._stopped.set()


class Voice:
    """Calls on_change(text) when it starts a sentence, and on_change(None) when it is quiet again."""

    def __init__(self, on_change=lambda text: None, start=start_saying, tail=TAIL):
        self.on_change, self._start, self._tail = on_change, start, tail
        self.muted = False
        self._queue = queue.Queue()
        self._process = None
        self._round = 0
        self._current = self._skipped = None
        threading.Thread(target=self._run, daemon=True).start()

    def speak(self, text):
        self._queue.put((self._round, text))

    @property
    def waiting(self):
        """Whether more will be said after this."""
        return any(made_in == self._round for made_in, _ in list(self._queue.queue))

    def skip(self):
        """End only the sentence being said. What waits after it is still said."""
        self._skipped = self._current
        self._end()

    def stop(self):
        """Go quiet now, and drop everything still waiting."""
        self._round += 1
        self._end()

    def _end(self):
        if self._process and self._process.poll() is None:
            self._process.terminate()
            self.pause(False)  # a held process only ends once it goes on

    def pause(self, on):
        """Hold the sentence, or go on with it."""
        if isinstance(self._process, subprocess.Popen) and self._process.poll() is None:
            self._process.send_signal(signal.SIGSTOP if on else signal.SIGCONT)

    def finish(self):
        """Wait until everything has been said."""
        self._queue.join()

    def _run(self):
        while True:
            made_in, text = self._current = self._queue.get()
            try:
                if made_in == self._round:
                    self.on_change(text)
                    self._process = Reading(text) if self.muted else self._start(text)
                    if made_in != self._round or self._skipped is self._current:  # stopped while starting
                        self._process.terminate()
                    self._process.wait()
                if self._queue.empty():
                    time.sleep(self._tail)
                    self.on_change(None)
            except OSError:
                self.on_change(None)
            finally:
                self._queue.task_done()
