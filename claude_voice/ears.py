"""Turns a live transcript into requests: "Claude ... Claude, send".

Two recognizers feed this. The accurate one rewrites each segment while you speak, and makes it final at
a pause. The quick one is rough, so it only opens the pop-up. Waiting for "final" can take seconds, so
"send" and "cancel" also count once nothing has changed for a moment.
"""
import time

from .words import ALONE, LAST_WORD, ROUGH_WAKE, SOUNDS_LIKE, STOP, find_end, find_wake, split_next

SETTLED = 0.5  # seconds without change before "Claude, send" counts
SETTLED_LAST_WORD = 1.2  # the same for a plain "send" at the end of a sentence
EARLY_TIMEOUT = 3  # the quick recognizer was wrong
EMPTY_TIMEOUT = 8  # woke up, but nothing was said
IDLE_TIMEOUT = 180  # a request was started and left


class Ears:
    """Calls on_change(text) while listening, then on_submit(text) or on_cancel(quiet)."""

    def __init__(self, on_change, on_submit, on_cancel, on_stop, is_instant, clock=time.monotonic):
        self.on_change, self.on_submit, self.on_cancel = on_change, on_submit, on_cancel
        self.on_stop, self.is_instant, self.clock = on_stop, is_instant, clock
        self.speaking = False
        self.segment = ""  # the part that is still changing
        self.used = 0  # how many of its words are dealt with already
        self.early_open = False
        self._reset()

    def _reset(self):
        self.listening = False
        self.early = False  # only the quick recognizer heard "Claude" so far
        self.early_used = self.early_open  # its segment still holds the old request
        self.parts = []
        self.tail = ""
        self.last_heard = self.last_change = self.clock()

    def set_speaking(self, speaking):
        """While Claude talks, ignore everything but a stop."""
        if self.speaking and not speaking:
            self._use_up()
        self.speaking = speaking

    # What is heard

    def hear(self, text, final):
        text = text.strip()
        changed = text != self.segment
        self.segment = "" if final else text
        text = " ".join(text.split()[self.used:])
        first, text = split_next(text)
        if first:
            self._take(first, True, True)
            self.used += len(first.split())
        self._take(text, final, changed)
        if final:
            self.used = 0

    def _take(self, text, final, changed):
        if self.speaking:
            if STOP.search(text):
                self.on_stop()
        elif text:
            self.last_heard = self.clock()
            if changed:
                self.last_change = self.clock()
            if self.parts:
                self._continue(text, final)
            else:
                self._wake(text, final)

    def glimpse(self, text, final):
        """A quick, rough transcript. It can open the pop-up early, but never sends or cancels anything."""
        used, self.early_open = self.early_used, not final
        self.early_used = used and not final
        match = ROUGH_WAKE.match(text)
        if used or final or self.speaking or self.parts or not match:
            return
        if not self.listening:
            self.listening = self.early = True
            self.last_heard = self.clock()
        if self.early:
            self.on_change(text[match.end():])

    def _wake(self, text, final):
        """The first segment, which has to contain "Claude"."""
        start = find_wake(text)
        if start is None and self.early and (match := SOUNDS_LIKE.match(text)):
            start = match.end()
        if start is None:
            if final or not self.early:  # the quick recognizer is ahead, so give it until the pause
                self.cancel(quiet=True, final=final)
            return
        self.listening, self.early = True, False
        if final:
            self.tail = ""
            self.parts = [text[start:]]
            self._check_final(text[start:])
        else:
            self.tail = text[start:]
            self.on_change(self.tail)

    def _continue(self, text, final):
        if final:
            self.tail = ""
            self.parts.append(text)
            self._check_final(text)
        else:
            self.tail = text
            self.on_change(self._join())

    # How it ends

    def _check_final(self, segment):
        alone = ALONE.match(segment)
        if self.is_instant(self._join()):
            self.submit(final=True)
        elif alone:
            self.parts.pop()
            self._finish("cancel" if alone["cancel"] else "send", self._join())
        elif end := find_end(self._join()):
            self._finish(*end)
        else:
            self.on_change(self._join())

    def tick(self):
        """Called a few times a second: notices a settled "send", or that nobody is talking anymore."""
        if not self.listening:
            return
        quiet = self.clock() - self.last_change
        if self.tail and quiet >= SETTLED:
            alone = self.parts and ALONE.match(self.tail)
            end = find_end(self._join())
            if self.is_instant(self._join()):
                return self.submit()
            if alone:
                self.tail = ""
                end = "cancel" if alone["cancel"] else "send", self._join()
            if end:
                return self._finish(*end, final=False)
        if quiet >= SETTLED_LAST_WORD and LAST_WORD.search(self._join()):
            return self._finish("send", LAST_WORD.sub("", self._join()), final=not self.tail)
        limit = EARLY_TIMEOUT if self.early else IDLE_TIMEOUT if self._join() else EMPTY_TIMEOUT
        if self.clock() - self.last_heard > limit:
            self.cancel(quiet=True)

    def _finish(self, word, request, final=True):
        self.parts, self.tail = [request], ""
        if word == "send":
            self.submit(final)
        else:
            self.cancel(final=final)

    def _join(self):
        return " ".join(part.strip() for part in [*self.parts, self.tail] if part.strip())

    # What you can also do by hand

    def open(self):
        """Start listening without hearing "Claude"."""
        if not self.listening:
            self.listening, self.parts = True, [""]
            self._use_up()
            self.last_heard = self.last_change = self.clock()
            self.on_change("")

    def submit(self, final=False):
        request = self._join().strip(" ,")
        if not final:
            self._use_up()
        self._reset()
        if request.strip(".!?"):
            self.on_submit(request)
        else:
            self.on_cancel(True)

    def cancel(self, quiet=False, final=False):
        """Throw away the current request, if there is one."""
        if self.listening:
            if not final:
                self._use_up()
            self._reset()
            self.on_cancel(quiet)

    def _use_up(self):
        """What was said so far is dealt with. Words after it still count, even without a pause."""
        self.used = len(self.segment.split())
