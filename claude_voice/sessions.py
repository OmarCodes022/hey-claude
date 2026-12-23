"""Finds the Claude sessions on this Mac, and opens closed ones."""
import json
import subprocess
import time
from dataclasses import dataclass

from .config import CLAUDE, CLOSED_SESSION_DAYS, DESKTOP_LINK, DESKTOP_SESSIONS, MAX_CLOSED, STATE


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
