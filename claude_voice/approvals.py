"""Permission requests that are waiting for a spoken yes or no."""
import re
import threading
from dataclasses import dataclass, field
from pathlib import PurePath

YES = {"yes", "yeah", "yep", "allow", "allow it", "approve", "go ahead", "yes go ahead", "do it"}
NO = {"no", "nope", "deny", "deny it", "don't", "don't do it", "refuse"}


@dataclass
class Approval:
    ref: str
    session_id: str
    session: str
    request: str
    answered: threading.Event = field(default_factory=threading.Event)
    allowed: bool = False

    @property
    def question(self):
        return f"{self.session} wants to {self.request}. Allow it?"


class Approvals:
    def __init__(self):
        self._lock = threading.Lock()
        self._pending = {}
        self._count = 0

    def add(self, session_id, session, request):
        with self._lock:
            self._count += 1
            approval = Approval(f"a{self._count}", session_id, session, request)
            self._pending[approval.ref] = approval
            return approval

    def drop(self, approval):
        with self._lock:
            self._pending.pop(approval.ref, None)

    def pending(self):
        with self._lock:
            return list(self._pending.values())

    def answer(self, ref, allowed):
        """Answer one request. Returns it, or None if it is no longer waiting."""
        with self._lock:
            approval = self._pending.pop(ref, None)
        if approval:
            approval.allowed = allowed
            approval.answered.set()
        return approval


def plain_answer(text):
    """True or False for a bare yes or no, None for anything else."""
    words = re.sub(r"[^\w' ]", "", text.lower().replace("\u2019", "'")).strip()
    words = re.sub(r"^(hey )?claude ", "", words)
    return True if words in YES else False if words in NO else None


def describe(tool, tool_input):
    """Say what is being approved, from the real request and not the session's own description."""
    if tool == "Bash":
        return f"run this command: {tool_input.get('command', '')}"
    if tool in ("Write", "Edit", "NotebookEdit"):
        path = tool_input.get("file_path") or tool_input.get("notebook_path") or "a file"
        return f"change the file {PurePath(path).name}"
    if tool == "ExitPlanMode":
        return "start on its plan"
    detail = next((str(v) for v in tool_input.values() if isinstance(v, str)), "")
    return f"use {tool.split('__')[-1].replace('_', ' ')}: {detail[:200]}"
