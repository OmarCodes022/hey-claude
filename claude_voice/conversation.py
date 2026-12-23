"""Keeps the ears, the brain, the voice and the pop-up in step with each other."""
import queue
import threading
import time

from .app import ANSWER_TIME, App
from .approvals import plain_answer
from .config import setting
from .ears import Ears
from .media import in_words, parse, patience
from .screen import Screen
from .voice import Voice
from .words import EVERYTHING, sounds


HEARD_ENOUGH = 1.5  # seconds into a question before a yes can be meant for it


class Conversation:
    def __init__(self, app=None, voice=None, screen=None, log=lambda who, text: None):
        self.log = log
        self.voice = voice or Voice()
        self.voice.on_change = self._voice_changed
        self.app = app or App(self._speak)
        self.app.speak = self._speak
        self.app.show = self._show
        self.screen = screen or Screen(self.on_screen_event)
        self.ears = Ears(self._heard, self.submit, self._cancelled, self.stop, self._is_instant,
                         on_bare=self._bare_answer, on_pause=lambda on: self.voice.pause(on),
                         on_interrupt=self.voice.stop)
        self.lock = threading.RLock()
        self.work = queue.Queue()
        self.thinking = 0  # number of the request being worked out, or 0
        self.requests = 0
        self.words = ""
        self.saying = None
        self.cards = {}  # what to show while a sentence is said, if not the sentence itself
        self.hidden = set()
        self.sounds = None  # what the app listens for
        self.asked = None  # the request on screen
        self.read_out = None, 0  # the last request that was said out loud, and when
        self.open_after = None  # the sentence after which the conversation goes on
        self.held = []  # what to say once you have finished talking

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
        self.screen.closing = True
        self.voice.stop()
        self.app.close()

    # What comes in

    def on_screen_event(self, event):
        with self.lock:
            if "heard" in event:
                if self._is_for_us(event):
                    self.ears.hear(event["heard"], event["final"], event.get("rest"))
            elif "called" in event:
                self.ears.called()
            elif "sent" in event:
                self.ears.sent()
            elif "early" in event:
                if self._is_for_us(event):
                    self.ears.glimpse(event["early"], event["final"])
            elif "busy" in event:
                self.log("Mic", f"let go for {', '.join(event['busy'])}" if event["busy"] else "listening again")
                self._step_aside(bool(event["busy"]))
            elif "key" in event:
                self._press(event["key"])
            elif event.get("connected"):
                self.sounds = None
                self.screen.expect(sorted({s.name for s in self.app.find_sessions()} | set(setting("names") or [])))
            elif event.get("problem"):
                self.log("Problem", event["problem"])
            self._draw()

    def _is_for_us(self, event):
        """Not what the Mac itself is playing, such as a video, unless you are in the middle of a request."""
        return self.ears.engaged or not event.get("played")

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
        elif key == "skip":
            self.stop()
        elif key == "send" and self.ears.listening:
            self.ears.submit()
        elif key == "listen":
            self.voice.stop()
            self.ears.set_speaking(False)
            self.ears.open()
        elif key in ("yes", "no") and self.asked:
            self.app.settle(self.asked, key == "yes")

    def escape(self):
        """Escape throws away what you are saying. Else it ends everything, or hides a question."""
        if self.ears.listening:
            return self.ears.cancel()
        if self.saying or self.at_work:
            return self.stop(everything=True)
        self.hidden.update(a.ref for a in self.app.approvals.pending())  # the session keeps waiting for an answer

    @property
    def at_work(self):
        return bool(self.thinking or self.app.toolbox.jobs.running)

    def stop(self, everything=False):
        """While it talks, "stop" only ends that message: the work goes on, and so do later messages. With everything,
        or when it is not talking, it ends the work too."""
        self.open_after = None
        if self.saying and not everything:
            return self.voice.skip()
        working, thinking = self.at_work, self.thinking
        self.voice.stop()
        self.thinking = 0
        self.app.cancel() if thinking else self.app.stop_work()
        if working:
            self.log("You", "[stopped the work]")
            self.screen.flash("cancelled")

    def submit(self, text):
        with self.lock:
            self.log("You", text)
            everything = bool(EVERYTHING.search(text)) and len(text.split()) < 6
            if everything or parse(text) == "pause" and "stop" in text.lower() and (self.saying or self.at_work):
                self.stop(everything)  # "stop" is about the music only when nothing else is going on
                return self._draw()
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

    def _is_instant(self, text, quiet, sure=True):
        if sure and self._answers(text):
            return True
        if EVERYTHING.search(text) and len(text.split()) < 6:
            return quiet >= 0.5
        command = parse(text)
        if command and quiet < patience(command):
            self.app.media.get_ready(command)
        return command is not None and quiet >= patience(command)

    def _answers(self, text):
        return bool(self.app.approvals.pending()) and plain_answer(text) is not None

    def _bare_answer(self, text):
        """A plain "yes" or "no" counts without "Claude", but only for the question that was just read out."""
        question, when = self.read_out
        answer = plain_answer(text)
        waiting = [a for a in self.app.approvals.pending() if a.ref not in self.hidden]
        if answer is None or question not in waiting or not 0 <= time.monotonic() - when <= ANSWER_TIME:
            return False
        if self.saying == question.spoken:
            self.voice.stop()
        self.log("You", text)
        self.read_out = None, 0
        self.app.settle(question, answer)
        if others := [a for a in waiting if a is not question]:
            self._speak(others[0].spoken)
        return True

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

    def _speak(self, text, conversation=False):
        with self.lock:
            if self.ears.engaged:  # never talk over you
                return self.held.append((text, conversation))
            self.log("Claude", text)
            self.open_after = text if conversation else None
            self.voice.speak(text)

    def _speak_held(self):
        if self.held and not self.ears.engaged:
            held, self.held = self.held, []
            for said in held:
                self._speak(*said)

    def _voice_changed(self, text):
        with self.lock:
            for said, wait in ((text, HEARD_ENOUGH), (self.saying, 0)):  # being said now, or just finished
                if question := next((a for a in self.app.approvals.pending() if a.spoken == said), None):
                    self.read_out = question, time.monotonic() + wait
            goes_on = text is None and self.saying is not None and self.saying == self.open_after
            self.saying = text
            self.ears.set_speaking(text is not None, text or "", expects=text is not None and text == self.open_after)
            if goes_on and not self.voice.muted:
                self.open_after = None
                self.ears.open(follow=True)
            self._draw()

    # What runs in the background

    def _think(self):
        while True:
            item = self.work.get()
            number = item.get("request")
            try:
                if number is None:
                    self.app.job_done(item["job"])
                elif self.thinking == number:
                    self.app.hear(item["text"], still_wanted=lambda: self.thinking == number)
            except Exception as error:
                if number is None or self.thinking == number:  # else you stopped it
                    self._speak(f"Something went wrong. {error}")
            with self.lock:
                if self.thinking == number:
                    self.thinking = 0
                self._draw()

    def _tick(self):
        while True:
            time.sleep(0.15)
            wanted = sounds()
            with self.lock:
                if wanted != self.sounds:
                    self.sounds = wanted
                    self.screen.listen_for(wanted)
                self.ears.tick()
                self._speak_held()
                self._draw()

    def _draw(self):
        """Show the most important thing going on."""
        self.screen.duck(bool(self.ears.listening or self.saying and not self.voice.muted))
        waiting = [a for a in self.app.approvals.pending() if a.ref not in self.hidden]
        if self.ears.listening:
            self.screen.show("listening", self.words, more=self.ears.follow)
        elif self.saying in self.cards and not self.voice.muted:
            card = self.cards[self.saying]
            self.screen.show(card["kind"], card=card)
        elif self.saying:
            question = next((a for a in waiting if a.spoken == self.saying), None)
            self.asked = question
            answer = "note" if self.voice.muted else "speaking"
            self.screen.show("asking" if question else answer, question.question if question else self.saying,
                             more=self.at_work or self.voice.waiting)
        elif self.thinking:
            self.screen.show("thinking")
        elif waiting:
            self.asked = waiting[0]
            self.screen.show("asking", waiting[0].question)
        elif self.app.toolbox.busy:
            self.screen.show("working", self.app.toolbox.busy)
        else:
            self.screen.show("idle")
