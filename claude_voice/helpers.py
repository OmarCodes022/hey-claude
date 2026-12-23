"""What the brain hands out, so that it is always free to listen: opening things, Hands, the general helper, and the
Mac control session.

The brain sends what clearly takes eyes straight to Mac control. The rest starts with the fast ones, because only they
can find out whether names or commands are enough. If not, they pass it on to Mac control without asking.
"""
import subprocess
import threading
from concurrent.futures import ThreadPoolExecutor

from .config import setting
from .helper import NEEDS_EYES, Helper, worker
from .pilot import Pilot

MAC_SESSION = "Mac control"
ACTIONS = ("open", "app", "do", "task", "mac")


def brief(text, goal, earlier):
    names = setting("names")
    return "\n\n".join(filter(None, [f"The user said: {text}", goal, earlier and f"Before that the user said: {' / '.join(earlier)}",
                                     names and f"Names that are often misheard: {', '.join(names)}"]))


class Helpers:
    def __init__(self, hands, confirm, speak, show, to_session, pilot=None, helper=None, worker_=None):
        self.speak, self.show, self.to_session = speak, show, to_session
        self.pilot = pilot or Pilot(hands, confirm)
        self.helper = helper or Helper()
        self.worker = worker_ or worker()
        self.using_app = threading.Lock()  # one pair of hands
        self.jobs = {}  # what is being done, by who does it
        self.round = 0  # goes up when everything is stopped
        self.workers = {name: ThreadPoolExecutor(max_workers=1) for name in ACTIONS}

    @property
    def parts(self):
        return self.pilot, self.helper, self.worker

    @property
    def busy(self):
        """What to show in the pop-up, or nothing."""
        return next(iter(list(self.jobs.values())), "")

    def start(self, action, decision, text, remember, earlier=()):
        goal, target = decision["prompt"] or text, decision["target"]
        doing, work = {
            "open": ("Opening it", lambda: self._open(target)),
            "app": (f"Working in {target}", lambda: self._use_app(target, goal)),
            "do": ("Working on it", lambda: self._do(goal)),
            "task": ("Working on it", lambda: self.worker.do(brief(text, goal, earlier))),
            "mac": ("Handing it over", lambda: self._to_mac_session(goal)),
        }[action]

        made_in = self.round

        def run():
            if made_in != self.round:
                return
            self.jobs[action] = doing
            try:
                said = work()
            except Exception as error:
                said = f"That didn't work. {error}"
            finally:
                self.jobs.pop(action, None)
            stopped = made_in != self.round
            remember("Stopped by the user" if stopped else said)
            if said and not stopped:
                self.speak(said)
        self.workers[action].submit(run)

    def stop(self):
        """Stop what is being done, and what is still waiting to be done."""
        self.pilot.stopped = True
        self.round += 1
        for action, who in (("do", self.helper), ("task", self.worker)):
            if action in self.jobs:
                who.stop()

    def _open(self, target):
        """An app, or a web page in the usual browser. Other kinds of links could start anything."""
        target = f"https://{target}" if "." in target and "://" not in target and " " not in target else target
        if "://" in target and not target.startswith("https://"):
            return "I only open normal web pages."
        if subprocess.run(["open", *([] if "://" in target else ["-a"]), target], capture_output=True).returncode:
            return f"I could not open {target}."
        self.show({"kind": "done", "text": f"Opened {target}"})
        return ""

    def use_app(self, app, goal, full=False):
        with self.using_app:
            return self.pilot.run(app, goal, full)

    def _use_app(self, app, goal):
        status, say = self.use_app(app, goal)
        if status != "stuck":
            return say
        return self._to_mac_session(f"{goal}\n\nThis is about the app {app}. Its button names were not enough.")

    def _do(self, goal):
        said = self.helper.do(goal)
        return self._to_mac_session(goal) if NEEDS_EYES in said else said

    def _to_mac_session(self, goal):
        """One session does everything that needs eyes, so an app has to be allowed only once."""
        name = setting("mac_session") or MAC_SESSION
        if self.to_session(name, goal):
            return "I'm looking at it on your screen."
        return f"I need a session called {name} in the Claude app for that."
