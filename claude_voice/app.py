"""Connects the parts: what you say goes to the brain, and its decisions are carried out here."""
import queue
import re
import time
from collections import deque
from concurrent.futures import ThreadPoolExecutor

from . import sessions
from .approvals import Approvals, describe, plain_answer, title
from .brain import Brain
from .consent import Consent
from .config import JOBS, STATE
from .courier import Courier, start_session
from .hands import Hands, running_apps
from .helpers import ACTIONS as HELPED, Helpers
from .media import Media, now_playing, parse, waiting_for
from .music_app import MusicApp
from .server import HookServer

ANSWER_TIME = 60  # seconds to say yes before a press is given up


class App:
    def __init__(self, speak, brain=None, courier=None, media=None, find_sessions=sessions.list_sessions,
                 pilot=None, helper=None, worker=None, consent=None):
        self.speak = speak
        self.brain = brain or Brain()
        self.courier = courier or Courier()
        self.hands = Hands()
        self.media = media or Media(MusicApp(self.hands))
        self.show = lambda card, aloud=False: None
        self.find_sessions = find_sessions
        self.approvals = Approvals()
        self.followed = set()
        self.finished = queue.Queue()
        self.sender = ThreadPoolExecutor(max_workers=1)
        self.helpers = Helpers(self.hands, self.confirm, lambda text: self.speak(text), lambda card: self.show(card),
                               self._to_session_named, pilot, helper, worker)
        self.consent = consent or Consent()
        self.said = deque(maxlen=4)  # what the user said last, word for word
        self.answers = {}  # who waits for the answer of a session
        self.recent = deque(maxlen=8)  # what was asked and what came of it, so that follow-ups make sense

    def start(self, screen=None):
        self.server = HookServer(self.approvals, self.on_permission, lambda e: self.finished.put(e),
                                 self.on_needs_click, screen, self.hands, self.act)
        self.server.start()

    def warm_up(self):
        """Start the helpers now, so the first request is not the slow one."""
        for part in (self.brain, self.consent, *self.helpers.parts):
            part.claude.renew()

    def close(self):
        self.server.close()
        for part in (self.brain, self.courier, self.consent, *self.helpers.parts):
            if hasattr(part, "claude"):
                part.claude.stop()

    def _name(self, session_id):
        return next((s.name for s in self.find_sessions() if s.id == session_id), "A session")

    def on_needs_click(self, event):
        """The app will not take a spoken answer for this one, so say so instead of asking."""
        self.speak(f"{self._name(event['session_id'])} is asking for access on screen. That one needs a click.")

    def on_permission(self, event):
        session_id = event["session_id"]
        if event.get("cwd") == str(STATE) or session_id in self._own_ids():
            session_id = name = ""  # our own helper, so it says "I want to"
        else:
            name = self._name(session_id)
        approval = self.approvals.add(session_id, name, *(f(event["tool_name"], event["tool_input"]) for f in (describe, title)))
        self.speak(approval.spoken)
        return approval

    def _own_ids(self):
        return {getattr(part.claude, "session_id", None) for part in self.helpers.parts if hasattr(part, "claude")}

    def act(self, request):
        """What the task helper asks for through bin/act. Returns what came of it, in words."""
        if request["kind"] == "app":
            status, say = self.helpers.use_app(request["target"], request["goal"], full=True)
            return {"stuck": "I could not find how to do that in this app. "}.get(status, "") + (say or status)
        session = next((s for s in self.find_sessions() if s.ref == request["target"]), None)
        if not session:
            return "No session has this ref"
        answer = self.answers[session.id] = queue.Queue()
        try:
            self.courier.send(session, request["goal"])
            return answer.get(timeout=1500)
        except queue.Empty:
            return "It is still working on it"
        finally:
            self.answers.pop(session.id, None)

    def hear(self, text, still_wanted=lambda: True):
        """Handle one thing the user said, unless they cancel while the brain is thinking."""
        self.said.append(text)
        pending = self.approvals.pending()
        answer = plain_answer(text)
        if answer is not None and len(pending) == 1:
            return self._settle(pending[0].ref, answer, pending)
        known = self.find_sessions()
        decision = self.brain.decide({
            "type": "user_said", "text": text, "now_playing": now_playing(),
            "open_apps": running_apps(), "recent": list(self.recent),
            "sessions": [{"ref": s.ref, "name": s.name, "folder": s.cwd, "status": s.status,
                          "last_used": sessions.ago(s.last_used, time.time() * 1000)} for s in known],
            "pending_approvals": [{"ref": a.ref, "session": a.session, "request": a.request} for a in pending],
        })
        if still_wanted():
            self._act(decision, known, pending, text)

    def report_finished(self, event):
        """Let the brain decide whether a finished turn is worth saying out loud."""
        if event["session_id"] in self.answers:  # the task helper asked, so it gets the answer
            return self.answers[event["session_id"]].put(event.get("last_assistant_message") or "It said nothing")
        if not self.followed & {event["session_id"], event["session_id"][:8]} and event.get("cwd") != str(JOBS):
            return
        name = self._name(event["session_id"])
        message = (event.get("last_assistant_message") or "")[-4000:]
        decision = self.brain.decide({"type": "session_finished", "session": name, "message": message})
        if decision["speak"] and decision["summary"]:  # a report can speak, never act
            self.recent.append({"from": name, "said": decision["summary"]})
            self.speak(decision["summary"])

    def instant(self, text):
        """Do a clear media command right away, without the brain. False if it is not one."""
        command = parse(text)
        if not command:
            return False
        self._control_media(command)
        return True

    def _control_media(self, command):
        if waiting := waiting_for(command):
            self.show(waiting)
        self.show(self.media.run(command), aloud=command == "what")

    def _act(self, decision, known, pending, text=""):
        action = decision["action"]
        if action in ("approve", "deny"):
            return self._settle(decision["ref"], action == "approve", pending)
        if action == "media":
            return self._control_media(decision["media"])
        session = next((s for s in known if s.ref == decision["ref"]), None)

        def remember(result):
            self.recent.append({"asked": text, "did": action, "result": result})
        if action in HELPED:
            return self.helpers.start(action, decision, text, remember, earlier=list(self.said)[:-1])
        if action == "send":
            if not session:
                return self.speak("I'm not sure which session you mean.")
            self.followed.add(session.id)
            self._later(self.courier.send, session, decision["prompt"])
        elif action == "new_session" and (session := self._session_in(decision["target"], text, known)):
            self.followed.add(session.id)
            self._later(self.courier.send, session, decision["prompt"])
        elif action == "new_session":
            self._later(self._start_session, decision["title"], decision["prompt"], decision["target"])
        remember(decision["summary"])
        if decision["summary"]:  # you spoke, so you always hear back
            self.speak(decision["summary"])

    @staticmethod
    def _session_in(place, text, known):
        """The session that already works in this folder, unless the user really said "new"."""
        folder = sessions.find_folder(place) if place and not re.search(r"\b(?:new|another|fresh)\b", text, re.I) else None
        return next((s for s in known if folder and s.cwd == str(folder)), None)

    def _start_session(self, *details):
        self.followed.add(start_session(*details))  # so you hear how it ends

    def _to_session_named(self, name, text):
        session = next((s for s in self.find_sessions() if s.name == name), None)
        if session:
            self.followed.add(session.id)
            self._later(self.courier.send, session, text)
        return session

    def confirm(self, what):
        """Ask before a press that matters, unless the user just asked for it. No answer means no."""
        if self.consent.given(list(self.said), what):
            return True
        approval = self.approvals.add("", "", what)
        self.speak(approval.spoken)
        approval.answered.wait(ANSWER_TIME)
        self.approvals.drop(approval)
        return approval.allowed

    def stop_helping(self):
        self.helpers.stop()
        for approval in self.approvals.pending():
            if not approval.session_id:
                self.approvals.answer(approval.ref, False)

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
