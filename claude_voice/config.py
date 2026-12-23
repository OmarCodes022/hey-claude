"""Paths and settings in one place."""
import json
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CLAUDE = os.environ.get("CLAUDE_BIN", str(Path.home() / ".local/bin/claude"))
MODEL = os.environ.get("CLAUDE_VOICE_MODEL", "claude-haiku-5-5")

JOBS = ROOT / "jobs"
STATE = ROOT / "state"
SETTINGS = STATE / "settings.json"
VOICE = Path(os.environ.get("CLAUDE_VOICE_RECORDINGS", STATE / "voice"))
APP = ROOT / "build/Claude Voice.app"
HANDS_APP = ROOT / "build/Claude Voice Hands.app"
SOCKET = Path(os.environ.get("CLAUDE_VOICE_SOCKET", STATE / "voice.sock"))

DESKTOP_SESSIONS = Path.home() / "Library/Application Support/Claude/claude-code-sessions"
TRANSCRIPTS = Path.home() / ".claude/projects"
DESKTOP_LINK = "claude://claude.ai/epitaxy/"
CLOSED_SESSION_DAYS = 30
MAX_CLOSED = 12

# Never read, whatever is asked.
PRIVATE = [".ssh", ".aws", ".gnupg", ".netrc", ".config/gh", "Library/Keychains", "Library/Messages", "Library/Mail",
           "Library/Cookies", "Library/Application Support/Google/Chrome"]


def setting(name):
    """Read a choice from state/settings.json each time, so another app can change it while this runs."""
    try:
        return json.loads(SETTINGS.read_text()).get(name)
    except (OSError, ValueError):
        return None
