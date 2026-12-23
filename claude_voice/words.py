"""What "Claude", "send" and "cancel" look like once speech recognition has had its way with them.

It is generous about what opens the pop-up, because opening does nothing by itself. A word that is also
normal English, such as "close", only counts when it stands alone or is followed by a comma.
"""
import json
import re

from .config import VOICE


def _also(word):
    """Spellings learned from the user's own recordings, ready to add to a pattern."""
    try:
        learned = json.loads((VOICE / "words.json").read_text()).get(word, [])
    except (OSError, ValueError):
        learned = []
    return "".join(f"|{re.escape(other)}" for other in learned)


EXACT = rf"(?:claudes?|claude's|claud|klaud|clude|clode|clod|klod|clawed|clogs?|clogged{_also('claude')})"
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
ROUGH_WAKE = re.compile(rf"\s*{FILLER}(?:(?:hey|hi) )?{EXACT}\b\s*", _flags)
# Trusted only when the quick recognizer already heard "Claude" at the same moment.
SOUNDS_LIKE = re.compile(rf"\s*{FILLER}(?:[ckgpfb]l\w+|l[aou]\w*|cr\w+){AFTER_NAME}", _flags)

NAMED_END = re.compile(
    rf"(?:^|[\s,.!?])(?:{EXACT}|{LOOSE})[,.]*\s+"
    rf"(?:(?P<cancel>{CANCEL})|{SEND}|song|and|end|then|set)(?: it| that)?[.!?]*$", _flags)
# Said clearly, it also counts with other sound right behind it, such as song lyrics.
CLEAR_END = re.compile(rf"(?:^|[\s,.!?]){EXACT}[,.]?\s+(?:(?P<cancel>cancel)|send)[.!?]+(?=\s)", _flags)
ALONE = re.compile(rf"^\W*(?:(?P<cancel>{CANCEL}|never ?mind)|{SEND})(?: it| that)?\W*$", _flags)
LAST_WORD = re.compile(rf"(?:[\s,.!?]+send|[,.!?]+\s*(?:{SEND}|song))[.!?]*$", _flags)  # misheard only after a pause
# "send. Claude, ..." in one breath: one request ends and the next begins.
NEXT = re.compile(rf"(?:(?<=^)|(?<=[\s,.!?]))(?:{CANCEL}|{SEND})[.!?]+\s+(?={EXACT}\b)", _flags)
STOP = re.compile(rf"\b(?:{EXACT}|{LOOSE})[,.]?\s+(?:stop|quiet|{CANCEL})\b", _flags)


def find_wake(text):
    """Where the request starts, right after "Claude", or None."""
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
