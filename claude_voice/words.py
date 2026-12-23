"""What "Claude", "send" and "cancel" look like once speech recognition has had its way with them.

It is generous about what opens the pop-up, because opening does nothing by itself. A word that is also
normal English, such as "close", only counts when it stands alone or is followed by a comma.
"""
import json
import re
from difflib import SequenceMatcher

from .config import VOICE, setting


def _also(word):
    """Spellings learned from the user's own recordings, ready to add to a pattern."""
    try:
        learned = json.loads((VOICE / "words.json").read_text()).get(word, [])
    except (OSError, ValueError):
        learned = []
    return "".join(f"|{re.escape(other)}" for other in learned)


EXACT = rf"(?:claudes?|claude's|claud|klaud|clude|clode|clod|klod|clawed|clogs?|clogged|clute{_also('claude')})"
LOOSE = (r"(?:clouds?|cloudy|clothes?|cloths?|close[ds]?|clause|claws?|club|clad|clot|clout|clued?|glad"
         r"|glod|plug|flood|lord)")
SEND = rf"(?:send|sent|sand|scent|cent|sound|zen{_also('send')})"
CANCEL = rf"(?:cancel|cancelled|canceled|cancer|counsel|council{_also('cancel')})"
FILLER = r"(?:(?:um|uh|so|okay|ok|and|a)[, ]+)*"
AFTER_NAME = r"[,.!?]*\s*"

_flags = re.I
START = r"(?:^|[.?!]\s+)"
WAKE = re.compile(
    rf"{START}{FILLER}(?:(?:hey|hi)[, ]+)?{EXACT}\b{AFTER_NAME}"
    rf"|{START}{FILLER}(?:hey|hi)[, ]+{LOOSE}\b{AFTER_NAME}"
    rf"|{START}{FILLER}{LOOSE}(?:,\s*|[.!?]*$)", _flags)
# Someone being called in the middle of a sentence, such as right after song lyrics.
CALLED = re.compile(
    r"(?<!\btold )(?<!\btell )(?<!\bask )(?<!\basked )(?<!\bwith )(?<!\band )(?<!\bto )(?<!\bfor )"
    rf"\b(?:hey {EXACT}\b|{EXACT}(?=,)){AFTER_NAME}", _flags)
ABOUT = "".join(rf"(?<!\b{word} )" for word in ("told", "tell", "ask", "asked", "with", "and", "to", "for", "the", "a", "my", "use",
                                               "using", "by", "from", "of", "or", "is", "in", "on", "like", "called", "say", "word"))
CALL = re.compile(rf"{ABOUT}\b{EXACT}\b{AFTER_NAME}", _flags)  # calling Claude, not talking about it
HEY = re.compile(rf"\b(?:hey|hay|hi|ey|he)[,.]?\s+(?:{EXACT}|{LOOSE})\b{AFTER_NAME}", _flags)
# Trusted only when the quick recognizer already heard "Claude" at the same moment.
SOUNDS_LIKE = re.compile(rf"\s*{FILLER}(?:[ckgpfb]l\w+|l[aou]\w*|cr\w+){AFTER_NAME}", _flags)

FAINT = r"(?:loads?|loud|dude|bloods?|floats?|clat|clot)"  # the name from far away, only trusted right before "send"
HANGING = re.compile(r"(?:,|\b(?:the|a|an|to|my|your|and|or|but|of|for|with|that|because|if|so|um|uh|like|is|in|on|at|from))[.\u2026]*$", re.I)
NAMED_END = re.compile(
    rf"(?:^|[\s,.!?])(?:{EXACT}|{LOOSE}|{FAINT})[,.]*\s+"
    rf"(?:(?P<cancel>{CANCEL})|{SEND}|song|and|end|then|set)(?: it| that)?[.!?]*$", _flags)
HEARD_END = re.compile(rf"[\s,.!?]*\b(?:(?:{EXACT}|{LOOSE}|{FAINT})[,.]*\s+)?(?:{SEND}|said|set|sen|son|should|then|end|seven|7)[.!?]*$", _flags)
# Said clearly, it also counts with other sound right behind it, such as song lyrics.
CLEAR_END = re.compile(rf"(?:^|[\s,.!?]){EXACT}[,.]?\s+(?:(?P<cancel>cancel)|send)[.!?]+(?=\s)", _flags)
ALONE = re.compile(rf"^\W*(?:(?P<cancel>{CANCEL}|never ?mind)|{SEND})(?: it| that)?\W*$", _flags)
# A last "send", unless the words before it show that the sentence goes on, such as "fix the send" or "what should I send".
UNFINISHED = "".join(rf"(?<!\b{word})" for word in ("the", "a", "to", "my", "your", "I", "you", "we", "they", "not", "don't", "can",
                                                   "will", "should", "word", "or", "and", "of", "called", "say", "says"))
LAST_WORD = re.compile(rf"(?:{UNFINISHED}[\s,]+send|[,.!?]+\s*(?:{SEND}|song))[.!?]*$", _flags)  # misheard only after a pause
# "send. Claude, ..." in one breath: one request ends and the next begins.
NEXT = re.compile(rf"(?:(?<=^)|(?<=[\s,.!?]))(?:{CANCEL}|{SEND})[.!?]+\s+(?={EXACT}\b)", _flags)
NAME = re.compile(rf"\b{EXACT}\b", _flags)
EVERYTHING = re.compile(r"\b(?:stop|cancel|quit|end) (?:everything|all(?: of it)?|it all|working|the work|what you(?:'re| are) doing)\b", _flags)
STOP = re.compile(rf"\b(?:{EXACT}|{LOOSE})[,.]?\s+(?:stop|quiet|{CANCEL})\b", _flags)


def sounds():
    """The files with the trained sounds of the chosen wake word and of "send"."""
    return {"call": str(VOICE / ("hey-claude.bin" if needs_hey() else "claude.bin")), "send": str(VOICE / "send.bin")}


def without_end(text):
    """The request without the "send" at its end, however that was written down."""
    return HEARD_END.sub("", text)


def goes_on(text):
    """Whether a sentence is clearly not finished, such as "tell him that the"."""
    return bool(HANGING.search(text))


def after_echo(text, own):
    """What someone said after Claude's own last words, which the microphone can still hear."""
    said, last = re.findall(r"\w+", own.lower())[-20:], list(re.finditer(r"\w+", text))
    blocks = SequenceMatcher(None, said, [word[0].lower() for word in last], autojunk=False).get_matching_blocks()
    # Only its very last words: someone can also answer with words from the question.
    ends = [b.b + b.size for b in blocks if b.size >= 2 and b.a + b.size >= len(said) - 2 or b.size and len(last) == 1 and b.a == len(said) - 1]
    return text[last[ends[-1] - 1].end():].lstrip(" ,.!?") if ends else text


def talks_about(text):
    """Whether Claude is mentioned in the text, but never called."""
    return bool(NAME.search(text)) and not quick_calls(text) and find_wake(text) is None


def find_name(text, own=""):
    """Where someone first said "Claude" in the text, or None. own is what Claude itself is saying: a word that sits
    where one of its own belongs does not count, such as "is clogged into" for "is plugged into"."""
    mine = re.findall(r"\w+", own.lower())
    for match in NAME.finditer(text):
        before = re.findall(r"\w+", text[:match.start()].lower())[-1:]
        after = re.findall(r"\w+", text[match.end():].lower())[:1]
        name = match[0].lower()
        for index, word in enumerate(mine):
            follows, leads = mine[index - 1:index] == before, mine[index + 1:index + 2] == after
            alike = SequenceMatcher(None, word, name).ratio() >= 0.6
            if (follows and leads and after) or alike and (follows if not after else leads):
                break
        else:
            return match.start()
    return None


def matching_end(text, heard):
    """The end of the text that fits the words in heard best, or None."""
    words = list(re.finditer(r"[\w']+", text))
    best, score, found = 0, 0, None
    for word in reversed(words):  # a word that does not fit counts double
        fits = word[0].lower() in heard
        score += 1 if fits else -2
        if fits and score > best:
            best, found = score, word.start()
    return text[found:] if found is not None else None


def quick_calls(text):
    """Where each call is in a quick transcript, also in the middle of other talk or lyrics: (start, end) of the name."""
    return [(match.start(), match.end()) for match in (HEY if needs_hey() else CALL).finditer(text)]


def needs_hey():
    """A choice in the settings, read each time: "claude", or "hey claude" for people who say Claude a lot."""
    return (setting("wake") or "").lower().startswith("hey")


def find_wake(text):
    """Where the request starts, right after "Claude", or None."""
    if needs_hey():
        match = HEY.search(text)
        return match.end() if match else None
    match = WAKE.search(text) or CALLED.search(text)
    return match.end() if match else None


def split_next(text):
    """Cut the text after a "send" or "cancel" that another "Claude" follows."""
    match = NEXT.search(text)
    return (text[:match.end()].strip(), text[match.end():]) if match else (None, text)


def find_end(text):
    """("send" or "cancel", the text before it), or None. Repeated tries are all taken off."""
    word = None
    if match := CLEAR_END.search(text):
        word, text = "cancel" if match["cancel"] else "send", text[:match.start()]
    while match := NAMED_END.search(text):
        word = word or ("cancel" if match["cancel"] else "send")
        text = text[:match.start()]
    while word and (match := LAST_WORD.search(text)):
        text = text[:match.start()]
    return (word, text) if word else None
