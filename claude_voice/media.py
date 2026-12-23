"""Controls whatever is playing, in any app, the same way the keyboard's media keys do."""
import ctypes
import json
import re
import subprocess
import time

COMMANDS = {"play": 0, "pause": 1, "next": 4, "previous": 5}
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
PHRASES = {name: re.compile(pattern) for name, pattern in PHRASES.items()}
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
    return None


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
        before = now_playing()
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
