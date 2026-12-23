"""Finds the Claude sessions on this Mac, and opens closed ones."""
import difflib
import json
import re
import subprocess
import time
from dataclasses import dataclass
from pathlib import Path

from .config import CLAUDE, CLOSED_SESSION_DAYS, DESKTOP_LINK, DESKTOP_SESSIONS, MAX_CLOSED, STATE, TRANSCRIPTS


@dataclass
class Session:
    id: str
    name: str
    cwd: str
    status: str
    desktop_id: str = ""
    last_used: float = 0  # in milliseconds, or 0 if unknown

    @property
    def ref(self):
        return self.id[:8]

    @property
    def live(self):
        return self.status != "closed"


def live_sessions():
    output = subprocess.run([CLAUDE, "agents", "--json"], capture_output=True, text=True, timeout=15).stdout
    return [
        Session(s["sessionId"], s["name"], s["cwd"], s.get("status") or s["state"])
        for s in json.loads(output or "[]") if s.get("name") and (s.get("status") or s.get("state")) and s["cwd"] != str(STATE)  # not our own
    ]


def desktop_records():
    """Read the desktop app's own session files, for the account used last."""
    accounts = [p for p in DESKTOP_SESSIONS.glob("*/*") if p.is_dir()]
    if not accounts:
        return []
    records = []
    for path in max(accounts, key=lambda p: p.stat().st_mtime).glob("local_*.json"):
        try:
            record = json.loads(path.read_text())
        except (OSError, ValueError):
            continue
        if record.get("cliSessionId") and record.get("title") and not record.get("isArchived"):
            records.append(record)
    return sorted(records, key=lambda r: r.get("lastActivityAt", 0), reverse=True)


def merge(live, records, now_ms):
    """Live sessions first, then recently used closed ones."""
    by_id = {r["cliSessionId"]: r for r in records}
    for session in live:
        record = by_id.get(session.id, {})
        session.desktop_id, session.last_used = record.get("sessionId", ""), record.get("lastActivityAt", 0)
    known = {s.id for s in live}
    oldest = now_ms - CLOSED_SESSION_DAYS * 86_400_000
    closed = [
        Session(r["cliSessionId"], r["title"], r.get("cwd", ""), "closed", r["sessionId"], r["lastActivityAt"])
        for r in records if r["cliSessionId"] not in known and r.get("lastActivityAt", 0) > oldest
    ]
    return live + closed[:MAX_CLOSED]


def ago(then_ms, now_ms):
    """How long ago, in words the brain can repeat."""
    if not then_ms:
        return "unknown"
    minutes = max(0, int((now_ms - then_ms) / 60_000))
    for size, unit in ((1440, "days"), (60, "hours")):
        if minutes >= size:
            return f"{minutes // size} {unit} ago"
    return f"{minutes} minutes ago"


def list_sessions():
    return merge(live_sessions(), desktop_records(), time.time() * 1000)


def last_messages(session, count=12):
    """What was said last in a session, open or closed, from Claude Code's own record."""
    path = next(TRANSCRIPTS.glob(f"*/{session.id}.jsonl"), None)
    if not path:
        return []
    with path.open("rb") as file:
        file.seek(max(0, path.stat().st_size - 3_000_000))
        lines = file.read().decode(errors="ignore").splitlines()
    messages = []
    for line in lines:
        try:
            record = json.loads(line)
        except ValueError:
            continue
        if record.get("type") not in ("user", "assistant") or record.get("isMeta") or record.get("isSidechain"):
            continue
        content = record["message"]["content"]
        blocks = [{"type": "text", "text": content}] if isinstance(content, str) else content
        text = "\n".join(b["text"] for b in blocks if b.get("type") == "text")
        text = re.sub(r"<system-reminder>.*?</system-reminder>", "", text, flags=re.S).strip()
        if text:
            messages.append({"who": record["type"], "text": text[:4000]})
    return messages[-count:]


def find_folders(name):
    """Folders by path or by name, best first. A name can be misheard, such as "aria" for "area"."""
    path = Path(name).expanduser()
    if path.is_absolute():
        return [path] if path.is_dir() else []
    home = Path.home()
    folders = {Path(r["cwd"]) for r in desktop_records() if r.get("cwd")}
    folders |= {p for pattern in ("*", "*/*", "*/*/*") for p in home.glob(pattern) if not {"Library"} & set(p.parts)}
    plain = {f: re.sub(r"\W|_", "", f.name.lower()) for f in folders if "/." not in str(f) and f.is_dir()}
    wanted = re.sub(r"\W|_", "", name.lower())
    close = set(difflib.get_close_matches(wanted, set(plain.values()), 5, 0.7))
    fits = [f for f, short in plain.items() if short in close or wanted and wanted in short]
    return sorted(fits, key=lambda f: (-difflib.SequenceMatcher(None, wanted, plain[f]).ratio(), len(f.parts)))[:8]


def as_text(found):
    now = time.time() * 1000
    return "\n".join(f"{s.ref} | {s.name} | {s.cwd} | {s.status} | last used {ago(s.last_used, now)}" for s in found) or "There are none"


def show(session):
    """Bring a desktop session up on screen. This also wakes a closed one."""
    if session.desktop_id:
        subprocess.run(["open", DESKTOP_LINK + session.desktop_id], check=True)


def wait_until_live(session, timeout=25):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if any(s.id == session.id for s in live_sessions()):
            return True
        time.sleep(1)
    return False
