"""Permission requests that are waiting for a spoken yes or no."""
import re
import threading
from dataclasses import dataclass, field
from pathlib import PurePath

YES = {"yes", "yeah", "yep", "yup", "yes please", "okay", "ok", "sure", "allow", "allow it", "yes allow it", "approve",
       "approve it", "accept", "go ahead", "yes go ahead", "yeah go ahead", "okay go ahead", "do it", "yes do it"}
NO = {"no", "nope", "nah", "no thanks", "deny", "denny", "deny it", "no deny it", "don't", "don't do it", "no don't",
      "don't allow it", "refuse", "reject", "reject it", "not now"}


@dataclass
class Approval:
    ref: str
    session_id: str
    session: str
    request: str
    title: str = ""
    answered: threading.Event = field(default_factory=threading.Event)
    allowed: bool = False

    @property
    def question(self):
        """The whole request, for the screen."""
        return f"{self._who} to {self.request}. Allow it?"

    @property
    def spoken(self):
        """Just enough to say out loud. It must not end in an answer, because the microphone hears it too."""
        return f"{self._who} to {self.title or self.request}. Is that fine?"

    @property
    def _who(self):
        return f"{self.session} wants" if self.session else "I want"


class Approvals:
    def __init__(self):
        self._lock = threading.Lock()
        self._pending = {}
        self._count = 0

    def add(self, session_id, session, request, title=""):
        with self._lock:
            self._count += 1
            approval = Approval(f"a{self._count}", session_id, session, request, title)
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
    words = re.sub(r"^(\w+)(?: \1)+$", r"\1", words)  # "yes, yes"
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


WITH_SUBCOMMAND = {"git", "gh", "npm", "pnpm", "yarn", "docker", "brew", "make", "cargo", "uv", "pip", "kubectl", "aws"}
# Always said, wherever they are in a longer command.
SERIOUS = {r"\brm\b": "delete files", r"\bgit\b.*\bpush\b": "push code", r"\bgit reset\b": "undo Git work",
           r"\bsudo\b": "act as administrator"}


def title(tool, tool_input):
    """A few words for the voice, made from the real request."""
    if tool != "Bash":
        name = tool.split("__")[-1].replace("_", " ")
        return describe(tool, tool_input) if tool in ("Write", "Edit", "NotebookEdit", "ExitPlanMode") else f"use {name}"
    command = tool_input.get("command", "")
    serious = [said for pattern, said in SERIOUS.items() if re.search(pattern, command)]
    if serious:
        return " and ".join(serious)
    parts = []
    for part in re.split(r"&&|\|\||[;|\n]", command):
        words = [word for word in part.split() if not re.match(r"\w+=", word)]
        if words:
            program = PurePath(words[0]).name
            follow = words[1] if program in WITH_SUBCOMMAND and len(words) > 1 and words[1][0].isalpha() else ""
            parts.append(f"{program} {follow}".strip())
    if not parts:
        return "run a command"
    return f"run {parts[0]}" + (f" and {len(parts) - 1} more" if len(parts) > 1 else "")
