"""Finds out that someone talks while Claude is talking, and what they said.

The microphone hears both. The first word is easily lost in that, and it is usually "Claude". So words that Claude is
not saying, heard by both recognizers, count as a sign too: the voice pauses, and what follows is heard clearly.
"""
import re

ENOUGH = 2  # words of someone else before it pauses
WAIT = 4  # seconds to pause for a "Claude"
MOST = 2  # pauses in one answer, in case it is just people talking


def plain_words(text):
    return set(re.findall(r"\w+", text.lower()))


class Overtalk:
    def __init__(self, on_pause):
        self.on_pause = on_pause  # on_pause(True) holds the voice, on_pause(False) lets it go on
        self.start("")

    def start(self, own_text):
        """A new sentence begins."""
        self.own_text, self.own_words = own_text, plain_words(own_text)
        self.quick = set()  # what the quick recognizer heard that Claude is not saying
        self.finals, self.now = [], ""
        self.paused_at, self.pauses = None, 0

    def hear(self, text, final, now):
        if final:
            self.finals.append(text)
        self.now = "" if final else text
        self._check(now)

    def glimpse(self, text, now):
        self.quick |= plain_words(text) - self.own_words - {"claude"}
        self._check(now)

    def _check(self, now):
        if self.paused_at is None and self.pauses < MOST and any(map(self.theirs, (*self.finals, self.now))):
            self.paused_at, self.pauses = now, self.pauses + 1
            self.on_pause(True)

    def tick(self, now):
        """Nobody said "Claude", so it was not for us."""
        if self.paused_at is not None and now - self.paused_at > WAIT:
            self.paused_at, self.finals, self.quick = None, [], set()
            self.on_pause(False)

    def theirs(self, text):
        """The end of the text that is someone else talking, or ""."""
        words = list(re.finditer(r"[\w']+", text))
        foreign = [word[0].lower() not in self.own_words for word in words]
        for index, word in enumerate(words):
            rest = foreign[index:]
            if foreign[index] and 2 * sum(rest) >= len(rest):
                sure = plain_words(text[word.start():]) & self.quick
                return text[word.start():] if len(sure) >= ENOUGH else ""
        return ""

    def request(self):
        """Everything they said so far, except for the part that is still changing."""
        return " ".join(filter(None, map(self.theirs, self.finals)))
