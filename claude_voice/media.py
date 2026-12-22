"""Controls whatever is playing, in any app, the same way the keyboard's media keys do."""
import contextlib
import ctypes
import json
import re
import subprocess
import threading
import time

COMMANDS = {"play": 0, "pause": 1, "next": 4, "previous": 5}
ONCE = 15  # seconds before searching ahead again, unless something was played
STEP = 12  # how much "louder" and "quieter" change the volume

THING = r"(?: (?:it|this|that|the|my))?(?: (?:song|music|track|one|video))?"
PHRASES = {
    "next": rf"(?:play |go to )?(?:the )?next{THING}|skip{THING}",
    "previous": rf"(?:play |go (?:back )?to )?(?:the )?(?:previous|last) (?:song|track|one)|go back (?:a|one) (?:song|track)",
    "pause": rf"(?:pause|stop){THING}",
    "play": r"(?:play|resume|unpause|continue)(?: it| the music| the song| music)?",
    "louder": r"louder|(?:turn )?(?:it |the (?:volume|music) |volume )up(?: a (?:bit|little))?|turn up the (?:volume|music)",
    "quieter": r"quieter|(?:turn )?(?:it |the (?:volume|music) |volume )down(?: a (?:bit|little))?"
               r"|turn down the (?:volume|music)",
    "volume": r"(?:set |turn |put )?(?:the )?volume (?:to |at |on )?(\d{1,3})(?: ?%| percent)?",
    "what": r"(?:what(?:'s| is) (?:this song|playing|this track|the song)|what song is (?:this|it|playing))(?: called)?(?: now)?",
}
PHRASES |= {
    "repeat off": rf"(?:turn |switch )?(?:off (?:the )?(?:repeat|loop)|(?:the )?(?:repeat|loop) off)(?: for{THING})?"
                  rf"|(?:stop|don't) (?:repeat|loop)(?:ing)?{THING}",
    "repeat one": rf"(?:put|play|keep|set|turn){THING} on (?:repeat|loop)|(?:turn |switch )?(?:on (?:the )?repeat|repeat on)"
                  rf"|(?:repeat|loop){THING}",
}
PHRASES = {name: re.compile(pattern) for name, pattern in PHRASES.items()}
LIKED = re.compile(r"(?P<first>shuffle )?(?:play )?(?:my )?(?:liked?|light|loved|favou?rites?)"
                   r"(?: (?:songs?|music|list|playlist|ones))*(?P<last> (?:on |in )?shuffled?)?")
MODE = re.compile(r"(?:(?:switch|change|go|turn|put)(?: (?:it|this|the music|the song))? )?(?:(?:back )?(?:to|on|in) )?"
                  r"(?:the )?(?P<mode>video|song|audio) (?:mode|version)")
SONG = re.compile(r"play (?:me )?(?:some )?(?:the song |a song called |songs by |music by |something by )?(?P<name>.+)")
# Not about music, or the sentence is not finished yet.
NOT_A_SONG = re.compile(r"\b(?:youtube|videos?|website|browser|chrome|game|tests?|file|recording|playlist)\b"
                        r"|\b(?:by|the|a|an|some|called|from|and|with|of|my|something|song|that|like|which|um|uh|or|for)$")
# A description of what to play. The brain turns it into a song, and the user says when it is finished.
DESCRIBED = re.compile(r"(?:something|anything|whatever|stuff|music|songs?|a|an|that|this|the (?:one|song|kind)|like|one of)\b.*")
LONGEST_NAME = 8  # words
NOTHING = {"kind": "done", "text": "Nothing is playing"}
EXTRA = re.compile(r"^(?:(?:um|uh|please|just|okay|can you|could you) )+|(?: (?:please|now|for me))+$")

NOW_PLAYING = """
$.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/').load
const request = $.NSClassFromString('MRNowPlayingRequest')
const item = request.localNowPlayingItem
const read = key => ObjC.unwrap(item.nowPlayingInfo.valueForKey('kMRMediaRemoteNowPlayingInfo' + key)) || ''
item ? JSON.stringify({title: read('Title'), artist: read('Artist'), playing: request.localIsPlaying}) : '{}'
"""


def parse(text):
    """The command in a short, clear phrase such as "skip this song", or None if the brain should decide."""
    text = re.sub(r"[^\w' %]", "", text.lower().replace("\u2019", "'")).strip()
    text = EXTRA.sub("", text)
    for name, pattern in PHRASES.items():
        if match := pattern.fullmatch(text):
            return f"volume {match[1]}" if name == "volume" else name
    if match := LIKED.fullmatch(text):
        return "liked shuffled" if match["first"] or match["last"] else "liked"
    if match := MODE.fullmatch(text):
        return "mode Video" if match["mode"] == "video" else "mode Song"
    if (match := SONG.fullmatch(text)) and not NOT_A_SONG.search(match["name"]):
        name = match["name"]
        if len(name.split()) <= LONGEST_NAME and not DESCRIBED.fullmatch(name):
            return f"song {name}"
    return None


def patience(command):
    """Seconds of quiet before a command counts. The name of a song may still be coming."""
    return 1.4 if command.split()[0] in ("song", "liked", "play") else 0


def waiting_for(command):
    """What to show while a slower command is on its way, or None."""
    name, _, value = command.partition(" ")
    text = {"song": f"Looking for {value}", "liked": "Your liked music"}.get(name)
    return {"kind": "done", "text": text} if text else None


def osascript(*lines, language="AppleScript"):
    command = ["osascript", "-l", language, *(part for line in lines for part in ("-e", line))]
    return subprocess.run(command, capture_output=True, text=True, timeout=5).stdout.strip()


def now_playing():
    """{"title", "artist", "playing"}, or {} when nothing is."""
    try:
        return json.loads(osascript(NOW_PLAYING, language="JavaScript") or "{}")
    except (ValueError, subprocess.TimeoutExpired):
        return {}


def send(command):
    remote = ctypes.CDLL("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote")
    remote.MRMediaRemoteSendCommand.restype = ctypes.c_bool
    remote.MRMediaRemoteSendCommand(ctypes.c_int(COMMANDS[command]), None)


def set_volume(change):
    """Takes the new volume from the current one. Returns it."""
    current = osascript("output volume of (get volume settings)")
    if not current.isdigit():
        return None
    level = max(0, min(100, change(int(current))))
    osascript(f"set volume output volume {level}")
    return level


def song_card(song):
    return {"kind": "song", **song} if song.get("title") else NOTHING


def in_words(card):
    """A card as a short sentence, to say or to log."""
    if card["kind"] == "volume":
        return f"Volume {card['level']}"
    if card["kind"] == "song":
        paused = "" if card.get("playing", True) else "Paused: "
        return paused + " by ".join(part for part in (card["title"], card.get("artist")) if part)
    return card["text"]


class Media:
    def __init__(self, music_app=None):
        self.music_app = music_app
        self.ahead, self.ahead_at = None, 0
        self.lock = threading.Lock()  # one thing at a time in the music app

    def get_ready(self, command):
        """Search for a song while the user may still be adding to its name. Only once per request."""
        name, _, value = command.partition(" ")
        if name == "song" and time.monotonic() - self.ahead_at > ONCE:
            self.ahead, self.ahead_at = value, time.monotonic()
            threading.Thread(target=self._search, args=(value,), daemon=True).start()

    def _search(self, value):
        with self.lock:
            if value == self.ahead:  # else it is playing already
                with contextlib.suppress(Exception):  # playing it tries again, and reports it
                    self.music_app.search(value)

    def run(self, command):
        """Carry out a command. Returns a card for the pop-up: its kind, and what goes on it."""
        name, _, value = command.partition(" ")
        if name == "what":
            return song_card(now_playing())
        if name in ("louder", "quieter", "volume"):
            level = set_volume({"louder": lambda now: now + STEP, "quieter": lambda now: now - STEP,
                                "volume": lambda now: int(value)}[name])
            if level is None:
                return {"kind": "done", "text": "This speaker has no volume control"}
            return {"kind": "volume", "level": level}
        if name == "repeat":
            with self.lock:
                self.music_app.repeat(value)
            return {"kind": "done", "text": "Repeat is off" if value == "off" else "On repeat"}
        if name == "mode":
            with self.lock:
                self.music_app.show(value)
            return {"kind": "done", "text": f"{value} mode"}
        before = now_playing()
        if name in ("song", "liked"):
            with self.lock:
                self.ahead, self.ahead_at = None, 0
                if name == "song":
                    self.music_app.play(value)
                else:
                    self.music_app.play_liked(shuffle=value == "shuffled")
            return song_card({**self._after_change(before, 6), "playing": True})
        if not before:
            return NOTHING
        send(name)
        if name in ("play", "pause"):
            return song_card({**before, "playing": name == "play"})
        return song_card({**self._after_change(before), "playing": True})

    @staticmethod
    def _after_change(before, timeout=3):
        """The next song takes a moment to load."""
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            song = now_playing()
            if song.get("title") and song["title"] != before.get("title"):
                return song
            time.sleep(0.2)
        return before
