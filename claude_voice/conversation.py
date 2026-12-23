"""Keeps the ears, the brain, the voice and the pop-up in step with each other."""
import queue
import threading
import time

from .app import App
from .approvals import plain_answer
from .ears import Ears
from .media import in_words, parse
from .screen import Screen
from .voice import Voice


class Conversation:
    def __init__(self, app=None, voice=None, screen=None, log=lambda who, text: None):
        self.log = log
        self.voice = voice or Voice()
        self.voice.on_change = self._voice_changed
        self.app = app or App(self._speak)
        self.app.speak = self._speak
        self.app.show = self._show
        self.screen = screen or Screen(self.on_screen_event)
        self.ears = Ears(self._heard, self.submit, self._cancelled, self.voice.stop, self._is_instant)
        self.lock = threading.RLock()
        self.work = queue.Queue()
        self.thinking = 0  # number of the request being worked out, or 0
        self.requests = 0
        self.words = ""
        self.saying = None
        self.cards = {}  # what to show while a sentence is said, if not the sentence itself
        self.hidden = set()
        self.asked = None  # the request on screen

    def start(self):
        self.app.start(screen=self.screen)
        self.app.finished = self.work
        for loop in (self._think, self._tick):
            threading.Thread(target=loop, daemon=True).start()

    def finish(self):
        """Wait until every request so far has been handled and spoken."""
        while self.thinking or not self.work.empty():
            time.sleep(0.1)
        self.voice.finish()

    def close(self):
        self.voice.stop()
        self.app.close()

    # What comes in

    def on_screen_event(self, event):
        with self.lock:
            if "heard" in event:
                self.ears.hear(event["heard"], event["final"])
            elif "early" in event:
                self.ears.glimpse(event["early"], event["final"])
            elif "busy" in event:
                self._step_aside(bool(event["busy"]))
            elif "key" in event:
                self._press(event["key"])
            elif event.get("connected"):
                self.screen.expect(sorted({s.name for s in self.app.find_sessions()}))
            elif event.get("problem"):
                self.log("Problem", event["problem"])
            self._draw()

    def _step_aside(self, busy):
        """Another app is using the microphone: stop listening, and show answers without saying them."""
        if busy:
            self.ears.cancel(quiet=True)
            if self.saying:
                self.voice.stop()
        self.voice.muted = busy

    def _press(self, key):
        """Everything you can say also has a key or a button."""
        if key == "escape":
            self.escape()
        elif key == "send" and self.ears.listening:
            self.ears.submit()
        elif key == "listen":
            self.voice.stop()
            self.ears.set_speaking(False)
            self.ears.open()
        elif key in ("yes", "no") and self.asked:
            self.app.settle(self.asked, key == "yes")

    def escape(self):
        """Escape undoes the most recent thing: your words, its voice, its thinking, then a question."""
        if self.ears.listening:
            self.ears.cancel()
        elif self.saying:
            self.voice.stop()
        elif self.thinking:
            self.thinking = 0
            self.screen.flash("cancelled")
        else:  # hides the question only, the session keeps waiting for an answer
            self.hidden.update(a.ref for a in self.app.approvals.pending())

    def submit(self, text):
        with self.lock:
            self.log("You", text)
            if parse(text) and not self._answers(text):
                return threading.Thread(target=self._instant, args=(text,)).start()
            self.requests += 1
            self.thinking = self.requests
            self.work.put({"request": self.requests, "text": text})
            self._draw()

    # What the parts report

    def _heard(self, words):
        self.words = words

    def _cancelled(self, quiet):
        if not quiet:
            self.screen.flash("cancelled")

    def _is_instant(self, text):
        return self._answers(text) or parse(text) is not None

    def _answers(self, text):
        return bool(self.app.approvals.pending()) and plain_answer(text) is not None

    def _instant(self, text):
        """Runs beside the brain, so "pause" never waits for a longer request."""
        try:
            self.app.instant(text)
        except Exception as error:
            self._speak(f"That didn't work. {error}")

    def _show(self, card, aloud=False):
        words = in_words(card)
        if aloud:
            self.cards = {words: card}
            return self._speak(words)
        self.log("Done", words)
        self.screen.flash(card["kind"], card)

    def _speak(self, text):
        self.log("Claude", text)
        self.voice.speak(text)

    def _voice_changed(self, text):
        with self.lock:
            self.saying = text
            self.ears.set_speaking(text is not None)
            self._draw()

    # What runs in the background

    def _think(self):
        while True:
            item = self.work.get()
            number = item.get("request")
            try:
                if number is None:
                    self.app.report_finished(item)
                elif self.thinking == number:
                    self.app.hear(item["text"], still_wanted=lambda: self.thinking == number)
            except Exception as error:
                self._speak(f"Something went wrong. {error}")
            with self.lock:
                if self.thinking == number:
                    self.thinking = 0
                self._draw()

    def _tick(self):
        while True:
            time.sleep(0.15)
            with self.lock:
                self.ears.tick()
                self._draw()

    def _draw(self):
        """Show the most important thing going on."""
        self.screen.duck(bool(self.ears.listening or self.saying and not self.voice.muted))
        waiting = [a for a in self.app.approvals.pending() if a.ref not in self.hidden]
        if self.ears.listening:
            self.screen.show("listening", self.words)
        elif self.saying in self.cards and not self.voice.muted:
            card = self.cards[self.saying]
            self.screen.show(card["kind"], card=card)
        elif self.saying:
            question = next((a for a in waiting if a.question == self.saying), None)
            self.asked = question
            answer = "note" if self.voice.muted else "speaking"
            self.screen.show("asking" if question else answer, self.saying)
        elif self.thinking:
            self.screen.show("thinking")
        elif waiting:
            self.asked = waiting[0]
            self.screen.show("asking", waiting[0].question)
        else:
            self.screen.show("idle")
