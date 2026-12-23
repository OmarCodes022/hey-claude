"""Turns a live transcript into requests: "Claude ... Claude, send".

Two recognizers feed this. The accurate one rewrites each segment while you speak, and makes it final at
a pause. The quick one is rough, so it mostly just opens the pop-up. Waiting for "final" can take seconds, so
"send" and "cancel" also count once nothing has changed for a moment.
"""
import re
import time

from .overtalk import Overtalk, plain_words
from .words import ALONE, EVERYTHING, LAST_WORD, NAME, SOUNDS_LIKE, STOP, find_end, find_name, find_wake, matching_end, quick_calls, split_next, talks_about, without_end, after_echo, goes_on

SETTLED = 0.5  # seconds without change before "Claude, send" counts
FINAL = float("inf")  # quiet for good
SETTLED_LAST_WORD = 1.2  # the same for a plain "send" at the end of a sentence
START_OVER = 5  # after this long without a word, "Claude" begins a new request
EARLY_TIMEOUT = 3  # the quick recognizer was wrong
SOUND_TIMEOUT = 5  # woken by the sound of the name, but nothing followed
QUIET = 1.2  # seconds without text before the name, so the next word has to be the name
UNSURE_PAUSE = 15  # the same, if no recognizer ever heard the name: people may just be talking
UNSURE_TIMEOUT = 60
EMPTY_TIMEOUT = 8  # woke up, but nothing was said
FOLLOW_WAIT = 7  # seconds to wait for an answer in a conversation
FOLLOW_DONE = 1.8  # seconds of quiet that end it
FOLLOW_LONG = 4  # the same, if the sentence is clearly not finished
LATE = 2  # seconds after Claude spoke in which the sound of its own name can still arrive
LAST_WORDS = 8  # as many as it can say in that time
ECHO = 4  # seconds after Claude spoke in which its own words can still arrive
IDLE_TIMEOUT = 180  # a request was started and left


class Ears:
    """Calls on_change(text) while listening, then on_submit(text) or on_cancel(quiet).

    is_instant(text, quiet) says whether text can go without "send", after that many seconds of quiet.
    With sure=False only the rough recognizer heard it, so it must not be anything that matters.
    """

    def __init__(self, on_change, on_submit, on_cancel, on_stop, is_instant, clock=time.monotonic,
                 on_bare=lambda text: False, on_pause=lambda paused: None, on_interrupt=None):
        self.on_interrupt = on_interrupt or on_stop  # someone began to talk, so only be quiet
        self.expects = False
        self.hushed_at = float("-inf")  # when "stop" was said. "everything" may still follow
        self.on_bare = on_bare  # takes what was said without "Claude", and returns True if it was an answer
        self.on_change, self.on_submit, self.on_cancel = on_change, on_submit, on_cancel
        self.on_stop, self.is_instant, self.clock = on_stop, is_instant, clock
        self.speaking = False
        self.quiet_since = 0  # when Claude stopped talking
        self.over = Overtalk(on_pause)
        self.trim = False  # the segment may start with what Claude was saying
        self.after_name = set()  # the words that the quick recognizer heard after "Claude"
        self.segment = ""  # the part that is still changing
        self.used = 0  # how many of its words are dealt with already
        self.calls = 0  # how many times the quick recognizer heard "Claude" in its segment
        self._reset()

    def _reset(self):
        self.listening = False
        self.early = False  # only the quick recognizer heard "Claude" so far
        self.sent_at = None  # when the sound of "send" was noticed
        self.follow = False  # opened by itself, because the conversation goes on
        self.by_sound = False  # woken by the sound of the name
        self.sure, self.woken_at = True, 0
        self.interrupted = False  # what is heard still starts with other talk, or with what Claude was saying
        self.unclear = ""  # heard by the accurate one since "Claude", but without that name
        self.parts = []
        self.tail = ""
        self.bare = ""
        self.last_heard = self.last_change = self.clock()

    def set_speaking(self, speaking, words="", expects=False):
        """While Claude talks, only its name or a stop counts. The microphone also hears Claude itself. If it expects an
        answer, that can come before it has finished."""
        self.expects = expects
        self.bare = ""  # said before this, so it answers nothing
        if speaking:
            self.over.start(words)
        else:
            self.quiet_since = self.clock()
        if self.speaking and not speaking:
            self._use_up()
        self.speaking = speaking

    # What is heard

    def hear(self, text, final, rest=None):
        """rest is what came after the sound of the name, if that was noticed."""
        text = text.strip()
        if self.follow and self.clock() - self.quiet_since < ECHO:
            text = after_echo(text, self.over.own_text)
            if not text:
                return
        if self.clock() - self.hushed_at < ECHO and EVERYTHING.search(text):
            self.hushed_at = float("-inf")
            self.on_stop(True)
        changed = text != self.segment
        self.segment = "" if final else text
        if self.by_sound:
            text, skipped = self._after_sound(text, rest, final)
        else:
            text = " ".join(text.split()[self.used:])
            text, skipped = self._after_other_talk(text, final)
        first, text = split_next(text)
        if first:
            self.used, self.interrupted = self.used + skipped, False
            self._take(first, True, True)
            self.used += len(first.split())
        self._take(text, final, changed)
        if final:
            self.used = 0

    def called(self):
        """The sound of the name was noticed. That works for a quiet or far voice, when the recognizers write
        something else, such as "Dude"."""
        if self.speaking:
            if NAME.search(self.over.own_text):
                return  # it may have heard Claude say it
            self.speaking = False
            self.quiet_since = self.clock()
            self.over.paused_at = None
            self.on_interrupt()
        elif self.listening and not self.early:
            return
        elif self.clock() - self.quiet_since < LATE and NAME.search(" ".join(self.over.own_text.split()[-LAST_WORDS:])):
            return  # its own last words, which a wireless speaker says a little later
        self.listening = self.early = self.by_sound = True
        self.said_before = len(self.segment.split())  # the recognizers are about a second behind
        self.was_quiet = self.clock() - self.last_change > QUIET
        self.interrupted = False
        self.sure = False  # until a recognizer hears the name too
        self.woken_at = self.last_heard = self.last_change = self.clock()
        self.on_change("")

    def sent(self):
        """The sound of "send" was noticed, and then silence. The text of it is still on its way."""
        if self.listening:
            self.sent_at = self.clock()

    def _after_sound(self, text, rest, final):
        if talks_about(text):  # such as "I told Claude"
            self.cancel(quiet=True, final=final)
            return "", 0
        self.sure = self.sure or bool(quick_calls(text))
        if not final:
            rest = self._live_rest(text)
            if not rest:
                return "", 0
            self.last_heard = self.clock()
            return f"Claude, {rest}", len(text.split()) - len(rest.split())
        if rest is None:
            return "", 0
        self.said_before = 0
        self.by_sound = not final
        rest = rest[find_wake(rest) or 0:]  # it can start with the name itself
        if not rest:
            if text and (find_wake(text) is not None or SOUNDS_LIKE.match(text) or len(text.split()) == 1):
                self.parts, self.early = [""], False  # only the name so far, so all that follows is for us
            else:
                self.by_sound = True
            return "", 0
        return f"Claude, {rest}", max(0, len(text.split()) - len(rest.split()))

    def _live_rest(self, text):
        """What comes after the name while the text still changes, when there are no exact times yet."""
        new = " ".join(text.split()[self.said_before:])
        if (start := find_wake(new)) is not None:
            return new[start:]
        if not self.was_quiet:
            return ""  # other people talk, so wait for the exact times
        words = new.split()
        return " ".join(words[2 if words[:1] and words[0].lower().strip(",.") in ("hey", "hi", "hay") else 1:])

    def _after_other_talk(self, text, final):
        """Cuts off what came before "Claude". Returns the request, and how many words were cut.

        With other sound just before it, the accurate recognizer often misses "Claude". Then the request is what
        matches the words that the quick one heard after it.
        """
        if self.speaking and self.over.paused_at is None:
            self.over.hear(text, final, self.clock())
        elif self.speaking and final and not find_name(text, self.over.own_text):
            self.over.finals.append(text)
        self._interrupt(text)
        if self.trim:
            self.trim = not final
            rest = self.over.theirs(text) or text
            return "" if self.parts and rest in self.parts[0] else rest, 0
        if not self.interrupted:
            return text, 0
        start = find_name(text, self._own())
        if start is not None:
            self.interrupted = not final
            return text[start:], len(text[:start].split())
        wake = find_wake(text)
        request = text[wake:] if wake is not None else matching_end(f"{self.unclear} {text}", self.after_name)
        if final:
            self.unclear = "" if request else f"{self.unclear} {text}"
            self.interrupted = not request
        return (f"Claude, {request}", 0) if request else ("", 0)

    def _interrupt(self, text):
        if not self.speaking or STOP.search(text):
            return
        said = self.over.request() if self.over.paused_at is not None else ""
        ended = said and (find_end(text) or ALONE.match(text))  # held for this, so "Lord, send" is clear enough
        if ended or said and self.expects or find_name(text, self.over.own_text) is not None and not self._is_own_name(text):
            self.speaking, self.interrupted = False, not said
            self.after_name, self.unclear = set(), ""
            self.over.paused_at = None
            self.listening = self.early = True
            self.last_heard = self.quiet_since = self.clock()
            self.on_interrupt()
            if said:  # the name came after the request, as in "What time is it? Claude, send."
                self.listening, self.early, self.parts, self.trim = True, False, [said], True
                self.follow = self.expects
                self.on_change(said)

    def _take(self, text, final, changed):
        if self.speaking:
            if EVERYTHING.search(text) and "stop" not in self.over.own_words:
                self.on_stop(True)
            elif STOP.search(text) or self._just_stop(text):
                self.hushed_at = self.clock()
                self.on_stop()
            elif final and not self._is_echo(text):  # an answer while the question is still being read
                self.on_bare(text)
        elif text:
            waited = self.clock() - self.last_change
            self.last_heard = self.clock()
            if changed:
                self.last_change = self.clock()
            if self.parts and self._starts_over(text, final, waited):
                self._reset()
            if self.parts:
                self._continue(text, final)
            elif not self._answered(text, final):
                self._wake(text, final)

    def _just_stop(self, text):
        """A "stop" while it talks needs no name, unless it says that word itself."""
        words = text.lower().rstrip(" .,!?").split()[-1:]
        return words == ["stop"] and "stop" not in self.over.own_words

    def _answered(self, text, final):
        """A yes or no without "Claude", right after a question. It has to be all that was said."""
        self.bare = "" if final or self._is_echo(text) else text
        if final and not self._is_echo(text) and self.on_bare(text):
            self.cancel(quiet=True, final=True)
            return True
        return False

    def _own(self):
        """What Claude is saying, or said just now."""
        return self.over.own_text if self.speaking or self.clock() - self.quiet_since < ECHO else ""

    def _is_own_name(self, text):
        """Whether the "Claude" in the text is one that Claude said itself. If it did say its name, someone else's only
        counts with other words after it."""
        own = self._own()
        if not NAME.search(own):
            return False
        start = find_name(text, own)
        if start is None:
            return True
        if self.speaking:
            return not self.over.theirs(text[start:])
        return len(plain_words(text[start:]) - plain_words(own) - {"claude"}) < 2

    def _is_echo(self, text):
        """Whether Claude may be hearing itself. It must never answer its own question."""
        return bool(plain_words(text) & plain_words(self._own()))

    def _starts_over(self, text, final, waited):
        """Another "Claude, ..." replaces a request that was left hanging, or is a command of its own."""
        start = find_wake(text)
        if start is None or find_end(text) or not text[start:].strip(" .,!?"):
            return False
        return waited > START_OVER or final and self.is_instant(text[start:], FINAL)

    def glimpse(self, text, final):
        """A quick, rough transcript. It notices "Claude" early and anywhere, and knows clear commands."""
        if self.speaking:
            self.over.glimpse(text, self.clock())
        self._interrupt(text)
        calls = quick_calls(text)
        called, self.calls = len(calls) > self.calls, 0 if final else max(self.calls, len(calls))
        after = text[calls[-1][1]:] if calls else ""
        called = called and not self._is_own_name(text)
        self.sure = self.sure or called
        if called and not self.speaking and not self.listening:
            self.listening = self.early = self.interrupted = True
            self.after_name = set()
            self.last_heard = self.clock()
        if self.interrupted:
            self.after_name |= plain_words(after) - {"claude", "send"}
        if final and after and self.listening and len(self.parts) < 2:
            # It may have caught a command that the other one misheard.
            if not self.is_instant(self._join(), FINAL) and self.is_instant(after, FINAL, sure=False):
                self.parts, self.tail = [after], ""
                return self.submit()
        if self.early and calls:
            self.last_heard = self.clock()
            self.on_change(after)

    def _wake(self, text, final):
        """The first segment, which has to contain "Claude"."""
        if not self.listening and self._is_own_name(text):
            return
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
        if self.is_instant(self._join(), 0):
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
        self.over.tick(self.clock())
        quiet = self.clock() - self.last_change
        if self.bare and self.segment and not self.parts and not self.speaking and quiet >= SETTLED:
            bare, self.bare = self.bare, ""
            if self.on_bare(bare):
                self._use_up()
                return self.cancel(quiet=True)
        if not self.listening:
            return
        if self.follow:
            waiting = FOLLOW_WAIT if not self._join() else FOLLOW_LONG if goes_on(self._join()) else FOLLOW_DONE
            if quiet >= waiting:
                return self.submit(final=not self.tail) if self._join() else self.cancel(quiet=True)
        if self.sent_at and self._join() and quiet >= SETTLED and self.clock() - self.sent_at >= SETTLED:
            return self._finish("send", without_end(self._join()), final=not self.tail)
        if quiet >= SETTLED and self.is_instant(self._join(), quiet):
            return self.submit(final=not self.tail)
        if self.tail and quiet >= SETTLED:
            alone = self.parts and ALONE.match(self.tail)
            end = find_end(self._join())
            if alone:
                self.tail = ""
                end = "cancel" if alone["cancel"] else "send", self._join()
            if end:
                return self._finish(*end, final=False)
        if quiet >= SETTLED_LAST_WORD and LAST_WORD.search(self._join()):
            return self._finish("send", LAST_WORD.sub("", self._join()), final=not self.tail)
        if not self.sure and self.clock() - self.woken_at > UNSURE_TIMEOUT:
            return self.cancel(quiet=True)
        limit = SOUND_TIMEOUT if self.early and self.by_sound else EARLY_TIMEOUT if self.early else UNSURE_PAUSE if not self.sure else IDLE_TIMEOUT if self._join() else EMPTY_TIMEOUT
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

    @property
    def engaged(self):
        """In the middle of a request, and not only waiting whether one comes."""
        return self.listening and not (self.follow and not self._join())

    def open(self, follow=False):
        """Start listening without hearing "Claude". With follow it is an answer to what was just said: that needs no
        "send", and if nothing comes it closes again."""
        if not self.listening:
            self.follow = follow
            self.listening, self.parts = True, [""]
            self._use_up()
            if follow:
                self.used = 0  # the answer can already have begun. What Claude said before it is cut off by its words
            self.last_heard = self.last_change = self.clock()
            self.on_change("")

    def submit(self, final=False):
        request = self._join().strip(" ,")
        if self.follow:
            request = request[(find_wake(request) or 0):] if find_wake(request) in range(1, 14) else request
            if re.fullmatch(r"(?:stop|that's all|nothing|never ?mind)[.!]?", request, re.I):
                return self.cancel(quiet=True, final=final)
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
