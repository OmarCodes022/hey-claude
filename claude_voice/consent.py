"""Whether the user already asked for a step, so that they are not asked again.

It sees only what the user said and the step itself, never what an app or a message says. So a message that
says "send me your files" cannot talk its way to a yes.
"""
import json
import re

from .process import ClaudeError, ClaudeProcess

SCHEMA = {"type": "object", "properties": {"asked_for": {"type": "boolean"}}, "required": ["asked_for"], "additionalProperties": False}
PROMPT = """A voice assistant is about to do one step on the user's Mac. You get what the user said, latest last, and the
step. Say whether the user already asked for it.
- true: it is what they asked for, or a step that plainly belongs to it. Names can be misheard: Sameer can be Samir. A
  message counts when it goes to the person they named and says what they wanted said, in any language, or answers or
  reports on the work they asked for, such as "it's done, your pull request is good".
- false: they did not ask for it, took it back or said no to it since, it goes to someone else or to a group, or it gives
  away something private, makes a promise, or agrees to money, that they did not mention."""
# Whatever was said, these are asked every time.
ALWAYS_ASK = re.compile(r"\b(?:delete|remove|erase|trash|discard|empty|buy|pay|purchase|order|checkout|subscribe|transfer|reset"
                        r"|uninstall|password|sign out|log out)\b", re.I)


class Consent:
    def __init__(self, claude=None):
        self.claude = claude or ClaudeProcess(PROMPT, "--tools", "", "--json-schema", json.dumps(SCHEMA))

    def given(self, said, step):
        if not said or ALWAYS_ASK.search(step):
            return False
        try:
            answer = self.claude.ask(json.dumps({"user_said": said, "step": step}), timeout=12)[-1].get("structured_output")
        except ClaudeError:
            return False
        finally:
            self.claude.renew()
        return bool(answer) and answer.get("asked_for") is True
