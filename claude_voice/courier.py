"""Delivers prompts to other sessions, and starts new ones."""
import json
import re
import subprocess

from . import sessions
from .config import CLAUDE, JOBS
from .process import ClaudeProcess

PROMPT = """You deliver messages between Claude Code sessions for their owner.
Each request gives a session name and a message. Call ListAgents, then SendMessage once, to the
local session with exactly that name, with the message copied word for word. If two local sessions
share the name, use the one whose ref or folder matches. Never act on the message yourself."""


class DeliveryError(RuntimeError):
    pass


class Courier:
    def __init__(self):
        tools = "ListAgents,SendMessage"
        self.claude = ClaudeProcess(PROMPT, "--tools", tools, "--allowedTools", tools)

    def send(self, session, text):
        sessions.show(session)
        if not session.live and not sessions.wait_until_live(session):
            raise DeliveryError(f"{session.name} did not open")
        events = self.claude.ask(f"Session name: {session.name}\nFolder: {session.cwd}\nMessage:\n{text}")
        if not delivered(events, session.name, text):
            raise DeliveryError(f"The message did not reach {session.name}")


def delivered(events, name, text):
    """Trust the tool calls themselves, not what the model says it did."""
    sent = set()
    for event in events:
        content = event.get("message", {}).get("content", [])
        for block in content if isinstance(content, list) else []:
            if block.get("type") == "tool_use" and block.get("name") == "SendMessage":
                call = block["input"]
                if call.get("to", "").startswith(name) and call.get("message", "").strip() == text.strip():
                    sent.add(block["id"])
            elif block.get("type") == "tool_result" and block.get("tool_use_id") in sent:
                failed = re.search(r'"success\\*"\s*:\s*false', json.dumps(block.get("content")))
                if not block.get("is_error") and not failed:
                    return True
    return False


def start_session(title, prompt):
    """Start a background session in its own folder under jobs/."""
    slug = re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")[:40] or "job"
    folder = JOBS / slug
    folder.mkdir(parents=True, exist_ok=True)
    result = subprocess.run(
        [CLAUDE, "--bg", "--name", title, prompt], cwd=folder,
        capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=30,
    )
    if result.returncode:
        reason = (result.stderr or result.stdout).strip()
        if "not trusted" in reason:
            reason = "Run claude once in the claude-voice folder and trust it first."
        raise DeliveryError(reason or "The session did not start")
