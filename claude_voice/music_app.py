"""Shortcuts inside the YouTube Music app: find and play a song, liked music, video mode.

No AI here. The app names its buttons clearly, such as "Play Snooze - SZA", so they can be pressed by name.
"""
import re
import subprocess
import time

from .config import setting
from .hands import RETURN, HandsError

APP = "uk.co.wearecocoon.YT-Music"
COMMAND_A = 0, 0x100000
SETTLE = 2.5  # the same search twice gives the same results, so do not wait for a change forever
NOTHING_FITS = 99
REPEAT = ("Repeat off", "Repeat all", "Repeat one")
GUESTS = re.compile(r"\s*[(\[](?:feat|ft|with)\b[^)\]]*[)\]]", re.I)
FRESH = 10  # seconds that a search done ahead still counts


def words(text):
    return set(re.findall(r"\w+", text.lower().replace("'", "")))


def misfit(choice, wanted):
    """Counts words that are too many in the title, and three times those that are missing. 0 is exactly right."""
    title, _, artist = choice["text"].removeprefix("Play ").rpartition(" - ")
    title = GUESTS.sub("", title)
    asked, title, artist = words(wanted) - {"by"}, words(title) - {"by"}, words(artist)
    if not asked & (title | artist):
        return NOTHING_FITS, True
    extra = len(title - asked) if title & asked else 0  # only an artist was named, so any title is fine
    singer = words(wanted.rpartition(" by ")[2]) if " by " in wanted else set()
    cover = 2 if singer and not singer & artist else 0  # such as "Snooze (by SZA) - Karaoke"
    return extra + 3 * len(asked - title - artist) + cover, not asked & artist


def pick(choices, wanted):
    """An artist if that is the top result, else the song that fits best. The app's own order settles a tie."""
    if choices[0]["text"] == "Shuffle":
        return choices[0]
    return min(choices, key=lambda choice: misfit(choice, wanted))


def is_new(names, old):
    """Whether most results are new. A single one also changes when its song starts playing."""
    return 2 * len(set(names) & set(old)) <= len(names)


class MusicApp:
    def __init__(self, hands):
        self.hands = hands
        self.app = setting("music_app") or APP
        self.searched, self.searched_at, self.old = None, 0, []

    def search(self, wanted):
        """Can be done ahead of play(), while the user may still be talking. It does not touch the music."""
        self._open()
        self.old = self._names()
        self._search(wanted)
        self.searched, self.searched_at = wanted, time.monotonic()

    def play(self, wanted):
        """Shuffle an artist, or play the song that fits best."""
        if self.searched != wanted or time.monotonic() - self.searched_at > FRESH:
            self.search(wanted)
        self.searched = None
        best = self._best(wanted, self.old)
        if best and best["text"] != "Shuffle" and misfit(best, wanted)[0]:
            old = self._names()
            songs = self.hands.wait_for(self.app, "AXRadioButton", "Songs", lambda e: e["text"] == "Songs", timeout=1.5)
            if songs:  # leaves out fan uploads and live videos
                self.hands.press(songs)
                best = self._best(wanted, old) or best
        if not best:
            raise HandsError(f"I could not find {wanted}")
        self.hands.press(best)

    def _names(self):
        return [choice["text"] for choice in self._choices()]

    def _best(self, wanted, old, timeout=8):
        """The best result, once the page has changed and then stopped moving."""
        started, last = time.monotonic(), None
        while time.monotonic() - started < timeout:
            choices = self._choices()
            names = [choice["text"] for choice in choices]
            if names and names == last and (is_new(names[:6], old) or time.monotonic() - started > SETTLE):
                return pick(choices, wanted)
            last = names
            time.sleep(0.05)
        return None

    def play_liked(self, shuffle=False):
        self._open()
        link = self._need("AXLink", "Liked Music")
        top, height = link["frame"][1], link["frame"][3]
        buttons = [b for b in self.hands.find(self.app, "AXButton") if top <= b["frame"][1] < top + height]
        play = next((b for b in buttons if b["text"] == "Play"), None)
        if play:  # otherwise it is already playing
            self.hands.press(play)
        if shuffle:
            self.hands.press(self._need("AXLink", "Liked Music"))
            button = self.hands.wait_for(self.app, "AXButton", "Shuffle", lambda e: e["text"] in ("Shuffle on", "Shuffle off"))
            if button and button["text"] == "Shuffle off":
                self.hands.press(button)

    def repeat(self, wanted):
        """Set repeat to "one", "all" or "off". The button's name says what it is set to, and each press moves it on."""
        self._open()
        if not self._repeat_button(timeout=0.5):
            self.hands.press(self._need("AXPopUpButton", "More player controls"))
        for _ in range(4):
            button = self._repeat_button()
            if not button:
                break
            if button["text"] == f"Repeat {wanted}":
                return
            self.hands.press(button)
            time.sleep(0.4)
        raise HandsError("I could not change repeat")

    def _repeat_button(self, timeout=3):
        return self.hands.wait_for(self.app, "AXButton", "Repeat", lambda e: e["text"] in REPEAT, timeout)

    def show(self, mode):
        """Switch between "Song" and "Video"."""
        self._open()
        if not self._has("AXCheckBox", mode):
            self.hands.press(self._need("AXButton", "Open player page"))
        self.hands.press(self._need("AXCheckBox", mode))

    def _open(self):
        running = subprocess.run(["open", "-g", "-b", self.app], capture_output=True).returncode == 0
        if not running or not self.hands.wait_for(self.app, "AXComboBox", timeout=12):
            raise HandsError("I could not open YouTube Music")

    def _search(self, text):
        box = self.hands.wait_for(self.app, "AXComboBox")
        self.hands.press(box)
        time.sleep(0.15)
        self.hands.key(self.app, *COMMAND_A)
        self.hands.type(self.app, text)
        time.sleep(0.1)
        self.hands.key(self.app, RETURN)

    def _choices(self):
        """What can be played, best first: an artist's "Shuffle", or songs called "Play Title - Artist".
        The up-next list only says "Play Title", and the sidebar's playlists only "Play"."""
        buttons = self.hands.find(self.app, "AXButton", limit=300)
        return [b for b in buttons if b["text"] == "Shuffle" or b["text"].startswith("Play ") and " - " in b["text"]]

    def _has(self, role, text):
        return any(e["text"] == text for e in self.hands.find(self.app, role, text))

    def _need(self, role, text):
        """The element with this name, or starting with it for links."""
        def fits(element):
            return element["text"].startswith(text) if role == "AXLink" else element["text"] == text
        element = self.hands.wait_for(self.app, role, text, fits)
        if not element:
            raise HandsError(f"I could not find {text} in YouTube Music")
        return element
