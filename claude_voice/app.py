"""Connects the parts: what you say and what jobs report goes to the brain, and what it says goes to the voice."""
import queue
import time
from collections import deque

from . import sessions
from .approvals import Approvals, describe, plain_answer, title
from .brain import Brain
from .config import STATE, setting
from .consent import Consent
from .courier import Courier
from .hands import Hands, running_apps
from .media import Media, now_playing, parse, waiting_for
from .music_app import MusicApp
from .server import HookServer
from .toolbox import Toolbox

ANSWER_TIME = 60  # seconds to say yes before a press is given up


class App:
    def __init__(self, speak, brain=None, courier=None, media=None, find_sessions=sessions.list_sessions,
                 pilot=None, agents=None, consent=None):
        self.speak = speak  # speak(text, conversation=False)
        self.show = lambda card, aloud=False: None
        self.brain = brain or Brain()
        self.courier = courier or Courier()
        self.consent = consent or Consent()
        self.hands = Hands()
        self.media = media or Media(MusicApp(self.hands))
        self.find_sessions = find_sessions
        self.approvals = Approvals()
        self.finished = queue.Queue()  # jobs whose result the brain has to see
        self.said = deque(maxlen=4)  # what the user said last, word for word
        self.toolbox = Toolbox(self.hands, self.confirm, self.media, lambda card: self.show(card), self.courier, find_sessions,
                               lambda job: self.finished.put({"job": job}), pilot, agents)
        self.toolbox.settle = self._settle_for_brain
        self.heard = []  # permissions that were waiting when the user spoke

    def start(self, screen=None):
        self.server = HookServer(self.approvals, self.on_permission, self.toolbox.session_finished,
                                 self.on_needs_click, screen, self.hands, self.toolbox.call)
        self.server.start()

    def warm_up(self):
        """Start the parts now, so the first request is not the slow one."""
        for part in (self.consent, self.toolbox.pilot):
            part.claude.renew()
        self.toolbox.agents.prepare()
        self.brain.warm_up()

    def close(self):
        self.server.close()
        self.toolbox.close()
        for part in (self.brain, self.courier, self.consent):
            if hasattr(part, "claude"):
                part.claude.stop()

    # Turns of the brain

    def hear(self, text, still_wanted=lambda: True):
        """One thing the user said, unless they cancel while the brain is thinking."""
        self.said.append(text)
        self.heard = self.approvals.pending()
        answer = plain_answer(text)
        if answer is not None and len(self.heard) == 1:
            return self._settle(self.heard[0].ref, answer, self.heard)
        self._turn({"user_said": text}, still_wanted)

    def job_done(self, job):
        self.heard = []  # nobody spoke, so nothing can be allowed now
        self._turn({"job": job.number, "tool": job.kind, "goal": job.goal[:1500], "result": job.result})

    def _turn(self, news, still_wanted=lambda: True):
        reply = self.brain.think({**news, **self._situation()}, lambda: self.toolbox.calls)
        if still_wanted() and reply["say"]:
            waiting = bool(self.toolbox.jobs.running) and "?" not in reply["say"]
            self.speak(reply["say"], reply["conversation"] and not waiting)

    def _situation(self):
        now = time.time() * 1000
        return {
            "time": time.strftime("%A %d %B %Y, %H:%M"), "now_playing": now_playing(), "open_apps": running_apps(),
            "names": setting("names") or [], "jobs_running": [job.describe() for job in list(self.toolbox.jobs.running.values())],
            "sessions": [{"ref": s.ref, "name": s.name, "folder": s.cwd, "status": s.status, "last_used": sessions.ago(s.last_used, now)}
                         for s in self.find_sessions()],
            "waiting_permissions": [{"ref": a.ref, "session": a.session, "request": a.request} for a in self.heard],
        }

    def cancel(self):
        """Stop thinking, and end all work."""
        if hasattr(self.brain, "cancel"):
            self.brain.cancel()
        self.stop_work()

    def stop_work(self):
        self.toolbox.stop()
        for approval in self.approvals.pending():
            if not approval.session_id:
                self.approvals.answer(approval.ref, False)

    # Without the brain

    def instant(self, text):
        """Do a clear media command right away. False if it is not one."""
        command = parse(text)
        if not command:
            return False
        if waiting := waiting_for(command):
            self.show(waiting)
        self.show(self.media.run(command), aloud=command == "what")
        return True

    # Permissions

    def _name(self, session_id):
        return next((s.name for s in self.find_sessions() if s.id == session_id), "A session")

    def on_needs_click(self, event):
        """The app will not take a spoken answer for this one, so say so instead of asking."""
        self.speak(f"{self._name(event['session_id'])} is asking for access on screen. That one needs a click.")

    def on_permission(self, event):
        own = event.get("cwd") == str(STATE)  # a helper, so it says "I want to"
        session_id = "" if own else event["session_id"]
        details = (f(event["tool_name"], event["tool_input"]) for f in (describe, title))
        approval = self.approvals.add(session_id, "" if own else self._name(session_id), *details)
        self.speak(approval.spoken)
        return approval

    def confirm(self, what):
        """Ask before a press that matters, unless the user just asked for it. No answer means no."""
        if self.consent.given(list(self.said), what):
            return True
        approval = self.approvals.add("", "", what)
        self.speak(approval.spoken)
        approval.answered.wait(ANSWER_TIME)
        self.approvals.drop(approval)
        return approval.allowed

    def settle(self, approval, allowed):
        """Answer the request that was on screen when its button was clicked."""
        self._settle(approval.ref, allowed, [approval])

    def _settle(self, ref, allowed, heard):
        """Only requests that were already waiting when the user spoke can be answered."""
        approval = self.approvals.answer(ref, allowed) if ref in {a.ref for a in heard} else None
        if not approval:
            return self.speak("Nothing is waiting for that anymore.")
        self.speak("Allowed." if allowed else "Denied.")

    def _settle_for_brain(self, ref, allowed):
        approval = self.approvals.answer(ref, allowed) if ref in {a.ref for a in self.heard} else None
        return ("Allowed" if allowed else "Denied") if approval else "The user did not answer this one"
