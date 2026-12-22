"""Connects the parts: what you say goes to the brain, and its decisions are carried out here."""
import queue
import time
from concurrent.futures import ThreadPoolExecutor

from . import sessions
from .approvals import Approvals, describe, plain_answer
from .brain import Brain
from .config import JOBS
from .courier import Courier, start_session
from .media import Media, now_playing, parse
from .server import HookServer


class App:
    def __init__(self, speak, brain=None, courier=None, media=None, find_sessions=sessions.list_sessions):
        self.speak = speak
        self.brain = brain or Brain()
        self.courier = courier or Courier()
        self.media = media or Media()
        self.show = lambda card, aloud=False: None
        self.find_sessions = find_sessions
        self.approvals = Approvals()
        self.followed = set()
        self.finished = queue.Queue()
        self.sender = ThreadPoolExecutor(max_workers=1)

    def start(self, screen=None):
        self.server = HookServer(self.approvals, self.on_permission, lambda e: self.finished.put(e), screen)
        self.server.start()

    def close(self):
        self.server.close()
        for part in (self.brain, self.courier):
            if hasattr(part, "claude"):
                part.claude.stop()

    def on_permission(self, event):
        session_id = event["session_id"]
        name = next((s.name for s in self.find_sessions() if s.id == session_id), "A session")
        approval = self.approvals.add(session_id, name, describe(event["tool_name"], event["tool_input"]))
        self.speak(approval.question)
        return approval

    def hear(self, text, still_wanted=lambda: True):
        """Handle one thing the user said, unless they cancel while the brain is thinking."""
        pending = self.approvals.pending()
        answer = plain_answer(text)
        if answer is not None and len(pending) == 1:
            return self._settle(pending[0].ref, answer, pending)
        known = self.find_sessions()
        decision = self.brain.decide({
            "type": "user_said", "text": text, "now_playing": now_playing(),
            "sessions": [{"ref": s.ref, "name": s.name, "folder": s.cwd, "status": s.status,
                          "last_used": sessions.ago(s.last_used, time.time() * 1000)} for s in known],
            "pending_approvals": [{"ref": a.ref, "session": a.session, "request": a.request} for a in pending],
        })
        if still_wanted():
            self._act(decision, known, pending)

    def report_finished(self, event):
        """Let the brain decide whether a finished turn is worth saying out loud."""
        if event["session_id"] not in self.followed and not event.get("cwd", "").startswith(f"{JOBS}/"):
            return
        name = next((s.name for s in self.find_sessions() if s.id == event["session_id"]), "A session")
        message = (event.get("last_assistant_message") or "")[-4000:]
        decision = self.brain.decide({"type": "session_finished", "session": name, "message": message})
        if decision["speak"] and decision["summary"]:  # a report can speak, never act
            self.speak(decision["summary"])

    def instant(self, text):
        """Do a clear media command right away, without the brain. False if it is not one."""
        command = parse(text)
        if not command:
            return False
        self.show(self.media.run(command), aloud=command == "what")
        return True

    def _act(self, decision, known, pending):
        action = decision["action"]
        if action in ("approve", "deny"):
            return self._settle(decision["ref"], action == "approve", pending)
        if action == "media":
            return self.show(self.media.run(decision["media"]))
        if action == "send":
            session = next((s for s in known if s.ref == decision["ref"]), None)
            if not session:
                return self.speak("I'm not sure which session you mean.")
            self.followed.add(session.id)
            self._later(self.courier.send, session, decision["prompt"])
        elif action == "new_session":
            self._later(start_session, decision["title"], decision["prompt"])
        if decision["summary"]:  # you spoke, so you always hear back
            self.speak(decision["summary"])

    def settle(self, approval, allowed):
        """Answer the request that was on screen when its button was clicked."""
        self._settle(approval.ref, allowed, [approval])

    def _settle(self, ref, allowed, heard):
        """Only requests that were already waiting when the user spoke can be answered."""
        approval = self.approvals.answer(ref, allowed) if ref in {a.ref for a in heard} else None
        if not approval:
            return self.speak("Nothing is waiting for that anymore.")
        self.speak("Allowed." if allowed else "Denied.")

    def _later(self, work, *args):
        """Send in the background, so the assistant keeps listening."""
        def run():
            try:
                work(*args)
            except Exception as error:
                self.speak(f"That didn't go through. {error}")
        self.sender.submit(run)
