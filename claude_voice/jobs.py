"""Work that goes on beside the conversation."""
import itertools
import threading
import time


class Job:
    def __init__(self, number, kind, goal, work, stop):
        self.number, self.kind, self.goal = number, kind, goal
        self.work, self.stop = work, stop
        self.started = time.monotonic()
        self.stopped = False
        self.result = ""

    def describe(self):
        return {"job": self.number, "tool": self.kind, "goal": self.goal[:300], "seconds": int(time.monotonic() - self.started)}


class Jobs:
    """Every job ends with a report through on_done(job), also when it fails. Only a stopped one is silent."""

    def __init__(self, on_done):
        self.on_done = on_done
        self.numbers = itertools.count(1)
        self.running = {}

    def start(self, kind, goal, work, stop=lambda: None):
        job = Job(next(self.numbers), kind, goal, work, stop)
        self.running[job.number] = job
        threading.Thread(target=self._run, args=(job,), daemon=True).start()
        return job

    def _run(self, job):
        try:
            job.result = job.work() or "It is done, without a report"
        except Exception as error:
            job.result = f"It failed: {error}"
        self.running.pop(job.number, None)
        if not job.stopped:
            self.on_done(job)

    def stop(self, number=None):
        """Stop one job, or all of them. Returns how many."""
        chosen = [job for job in list(self.running.values()) if number in (None, job.number)]
        for job in chosen:
            job.stopped = True
            self.running.pop(job.number, None)
            job.stop()
        return len(chosen)
