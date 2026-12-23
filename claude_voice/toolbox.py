"""What each tool does. The brain gets a job number at once and the result later. Others wait for the result."""
import queue
import re
import subprocess
import threading

from . import sessions
from .agent import Agents
from .config import JOBS, ROOT, setting
from .courier import start_session
from .jobs import Jobs
from .pilot import Pilot

MAC_SESSION = "Mac control"
SESSION_TIME = 3600  # seconds to wait for the answer of a session


class Toolbox:
    def __init__(self, hands, confirm, media, show, courier, find_sessions, on_done, pilot=None, agents=None):
        self.media, self.show, self.courier, self.find_sessions = media, show, courier, find_sessions
        self.pilot = pilot or Pilot(hands, confirm)
        self.agents = agents or Agents()
        self.jobs = Jobs(on_done)
        self.one_pair = threading.Lock()  # of hands
        self.sending = threading.Lock()
        self.answers = {}  # who waits for the answer of which session
        self.settle = lambda ref, allowed: "Nothing is waiting"  # answers a permission
        self.calls = 0

    def call(self, who, name, given):
        """One call of a tool. Returns text for the Claude that made it."""
        self.calls += 1
        slow = getattr(self, f"_job_{name}", None)
        if not slow:
            return getattr(self, f"_{name}")(**given)
        work, stop = slow(**given)
        if who != "brain":
            return work()
        job = self.jobs.start(name, " | ".join(given.values()), work, stop)
        return f"Job {job.number} has started. Its result comes later."

    @property
    def busy(self):
        """What to show in the pop-up. Sessions can take long, and are visible in the Claude app."""
        kinds = {job.kind: job for job in list(self.jobs.running.values())}
        if "hands" in kinds:
            return f"Working in {kinds['hands'].goal.split(' | ')[0]}"
        return "Working on it" if "helper" in kinds else ""

    def stop(self, number=None):
        return self.jobs.stop(number)

    # Work that takes a while: each returns what to do, and how to stop it.

    def _job_hands(self, app, goal):
        def work():
            with self.one_pair:
                status, said = self.pilot.run(app, goal)
            return f"Hands could not find how to do this by names. {said}" if status == "stuck" else said or status
        return work, self.pilot.stop

    def _job_helper(self, goal):
        claude = self.agents.take()
        names = ", ".join(setting("names") or [])
        return lambda: self.agents.work(claude, f"{goal}\n\nNames that are often misheard: {names}" if names else goal), claude.stop

    def _job_mac_control(self, goal):
        name = setting("mac_session") or MAC_SESSION
        session = next((s for s in self.find_sessions() if s.name == name), None)
        if not session:
            return lambda: f"There is no session called {name}. The user has to make one in the Claude app.", lambda: None
        return self._job_ask_session(session.ref, goal)

    def _job_ask_session(self, ref, message):
        session = self._session(ref)
        gone = threading.Event()

        def work():
            if not session:
                return "No session has this ref"
            return self._wait_for(session.ref, lambda: self._send(session, message), gone, session.status == "busy")
        return work, gone.set

    def _job_start_session(self, title, goal, folder=""):
        gone = threading.Event()

        def work():
            ref = start_session(title, goal, folder)
            return self._wait_for(ref, lambda: None, gone)
        return work, gone.set

    def _send(self, session, message):
        with self.sending:
            self.courier.send(session, message)

    def _wait_for(self, ref, send, gone, was_busy=False):
        answer = self.answers[ref] = queue.Queue()
        try:
            send()
            for _ in range(SESSION_TIME):
                if gone.is_set():
                    return ""
                try:
                    said = answer.get(timeout=1)
                except queue.Empty:
                    continue
                return f"It was still busy with something else, so this may be about that: {said}" if was_busy else said
            return "It is still working on it"
        finally:
            if self.answers.get(ref) is answer:
                self.answers.pop(ref)

    def session_finished(self, event):
        """A session ended its turn. Only the ones we wait for matter."""
        if answer := self.answers.get(event["session_id"][:8]):
            answer.put((event.get("last_assistant_message") or "It said nothing")[-6000:])

    # Done at once.

    def _session(self, ref):
        return next((s for s in self.find_sessions() if s.ref == ref[:8]), None)

    def _sessions(self):
        return sessions.as_text(self.find_sessions())

    def _read_session(self, ref):
        session = self._session(ref)
        messages = sessions.last_messages(session) if session else []
        return "\n\n".join(f"{'The user' if m['who'] == 'user' else session.name}: {m['text']}" for m in messages) or "Nothing was found"

    def _folders(self, name):
        return "\n".join(map(str, sessions.find_folders(name))) or "No folder is called like that"

    def _look(self, command):
        try:
            done = subprocess.run([ROOT / "bin/look", command], capture_output=True, text=True, timeout=10, cwd=JOBS.parent)
        except subprocess.TimeoutExpired:
            return "That took more than 10 seconds. Give it to a helper"
        return (done.stdout + (f"\nProblem: {done.stderr.strip()[-500:]}" if done.returncode else ""))[:8000].strip() or "Nothing came out"

    def _music(self, command):
        card = self.media.run(command)
        self.show(card)
        return " ".join(str(value) for key, value in card.items() if key != "kind")

    def _open(self, target):
        """An app, or a web page in the usual browser. Other kinds of links could start anything."""
        if re.fullmatch(r"[\w-]+(\.[\w-]+)+(/\S*)?", target):
            target = f"https://{target}"
        if "://" in target and not target.startswith("https://"):
            return "Only normal web pages can be opened"
        if subprocess.run(["open", *([] if "://" in target else ["-a"]), target], capture_output=True).returncode:
            return f"{target} could not be opened"
        self.show({"kind": "done", "text": f"Opened {target}"})
        return "Opened"

    def _answer_permission(self, ref, answer):
        return self.settle(ref, answer.strip().lower() == "yes")

    def _stop_job(self, job):
        return f"Stopped {self.stop(None if job.strip().lower() == 'all' else int(job))} jobs"

    def close(self):
        self.stop()
        self.agents.close()
        if hasattr(self.pilot, "claude"):
            self.pilot.claude.stop()
