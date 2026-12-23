"""Learns how someone says the command words, from recordings of each word said several times.

Run `python3 -m claude_voice.learn` after saving claude.wav, send.wav and cancel.wav in state/voice/.
Words heard often are written to state/voice/words.json, which words.py adds to its own list.
"""
import json
import re
import subprocess
from collections import Counter

from .config import APP, VOICE

ENOUGH = 0.25  # share of the tries a word has to come up in


def learned(transcripts, word):
    """The other spellings that kept coming up for this word."""
    found = set()
    for text in transcripts:
        heard = Counter(re.findall(r"[a-z']+", text.lower()))
        total = sum(heard.values())
        found |= {other for other, count in heard.items() if other != word and count >= max(2, total * ENOUGH)}
    return sorted(found)


def main():
    words = {}
    for word in ("claude", "send", "cancel"):
        recording = VOICE / f"{word}.wav"
        if recording.exists():
            output = subprocess.run([APP / "Contents/MacOS/ClaudeVoice", "--transcribe", recording],
                                    capture_output=True, text=True, check=True, timeout=60).stdout
            words[word] = learned(json.loads(output).values(), word)
            print(f"{word}: also {words[word] or 'nothing'}")
    (VOICE / "words.json").write_text(json.dumps(words, indent=2) + "\n")


if __name__ == "__main__":
    main()
