"""The app helper and the web helper, with no Claude, no network and no real app."""
import json
import os
import subprocess
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest import mock

from claude_voice import consent, courier, pilot, sessions
from claude_voice.app import App
from claude_voice.brain import Brain
from claude_voice.config import ROOT
from claude_voice.process import ClaudeError
from claude_voice.sessions import Session
from tests.test_core import FakeBrain, FakeCourier, FakeMedia, decision


def step(do, id=0, text="", risky=False):
    return {"do": do, "id": id, "text": text, "risky": risky}


def plan(*steps, status="working", say=""):
    return {"steps": list(steps), "status": status, "say": say}


class FakeClaude:
    def __init__(self, *answers):
        self.answers, self.renewed = list(answers), 0

    def ask(self, text, timeout=60):
        answer = self.answers.pop(0)
        if isinstance(answer, Exception):
            raise answer
        return [{"structured_output": answer, "result": text}]

    def renew(self):
        self.renewed += 1


class FakeHands:
    def __init__(self, *names):
        self.names, self.did = names, []

    def find(self, app, role=None, text=None, limit=200):
        return [{"id": i, "role": "AXButton", "text": n} for i, n in enumerate(self.names, 1)]

    def wait_for(self, app, timeout=6):
        return True

    def press(self, element):
        self.did.append(self.names[element["id"] - 1])

    def type(self, app, text):
        self.did.append(text)

    def key(self, app, code, flags=0):
        self.did.append(code)


class PilotTest(unittest.TestCase):
    def setUp(self):
        self.asked, self.yes = [], True
        for patch in (mock.patch.object(pilot.subprocess, "run", return_value=mock.Mock(returncode=0)),
                      mock.patch.object(pilot.time, "sleep")):
            patch.start()
            self.addCleanup(patch.stop)

    def run_pilot(self, app, hands, *answers):
        self.claude = FakeClaude(*answers)
        return pilot.Pilot(hands, lambda what: (self.asked.append(what), self.yes)[1], self.claude).run(app, "goal")

    def test_presses_until_done_and_starts_fresh(self):
        hands = FakeHands("New Note", "Bold")
        result = self.run_pilot("Notes", hands, plan(step("press", 1), step("type", text="milk")), plan(status="done", say="Done."))
        self.assertEqual((result, hands.did, self.asked), (("done", "Done."), ["New Note", "milk"], []))
        self.assertEqual(self.claude.renewed, 1)

    def test_asks_before_a_serious_press_even_if_the_model_says_it_is_safe(self):
        self.yes = False
        hands = FakeHands("Delete Note")
        self.assertEqual(self.run_pilot("Notes", hands, plan(step("press", 1)))[0], "stopped")
        self.assertEqual((hands.did, self.asked), ([], ["press Delete Note in Notes"]))

    def test_says_what_it_would_send(self):
        self.run_pilot("Discord", FakeHands("Message"), plan(step("type", text="On it"), step("key", text="return")), plan(status="done"))
        self.assertEqual(self.asked, ["send \u201cOn it\u201d in Discord"])

    def test_return_sends_in_a_chat_app_so_it_asks(self):
        self.assertTrue(pilot.needs_yes("Slack", step("key", text="return"), "return"))
        self.assertTrue(pilot.needs_yes("Messages", step("type", text="hi\n"), "hi\n"))
        self.assertFalse(pilot.needs_yes("Notes", step("key", text="return"), "return"))
        self.assertTrue(pilot.needs_yes("Notes", step("press", risky=True), "Fine"))

    def test_never_touches_claude_or_a_terminal(self):
        for app in ("Claude Voice Hands", "Terminal", "Code", "Passwords"):
            hands = FakeHands("Allow")
            self.assertEqual(self.run_pilot(app, hands)[0], "stopped")
            self.assertEqual(hands.did, [])

    def test_does_not_give_up_on_the_first_look(self):
        hands = FakeHands("More")
        result = self.run_pilot("Notes", hands, plan(status="stuck"), plan(step("press", 1)), plan(status="done", say="Done."))
        self.assertEqual((result[0], hands.did), ("done", ["More"]))
        self.assertEqual(self.run_pilot("Notes", hands, *[plan(status="stuck")] * 3)[0], "stuck")

    def test_in_claude_it_only_sends_what_you_typed(self):
        box = [{"id": 1, "role": "AXTextArea", "text": "Prompt"}, {"id": 2, "role": "AXButton", "text": "Send"},
               {"id": 3, "role": "AXButton", "text": "Delete session"}]
        hands = FakeHands("Prompt", "Send", "Delete session")
        hands.find = lambda *a, **k: box
        self.assertEqual(self.run_pilot("Claude", hands, plan(step("press", 1), step("key", text="return")), plan(status="done"))[0], "done")
        self.assertEqual(hands.did, ["Prompt", 36])
        for bad in (step("press", 3), step("type", text="hi"), step("menu", text="File > New")):
            self.assertEqual(self.run_pilot("Claude", hands, plan(bad))[0], "stopped")
        box.append({"id": 4, "role": "AXButton", "text": "Allow once"})
        with self.assertRaises(pilot.HandsError):
            self.run_pilot("Claude", hands, plan(step("key", text="return")))
        self.assertEqual(hands.did, ["Prompt", 36])

    def test_gives_up_instead_of_going_round_in_circles(self):
        self.assertEqual(self.run_pilot("Notes", FakeHands("A"), *[plan(step("press", 1))] * pilot.LOOKS)[0], "stuck")


class HelpingTest(unittest.TestCase):
    def setUp(self):
        self.said = []
        self.mac = Session("22222222-x", "Mac control", "/x", "idle")
        self.pilot, self.helper, self.worker = mock.Mock(stopped=False), mock.Mock(), mock.Mock()
        self.consent = mock.Mock(**{"given.return_value": False})
        self.app = App(self.said.append, FakeBrain(), FakeCourier(), FakeMedia(), lambda: [self.mac], self.pilot, self.helper, self.worker, self.consent)

    def hear(self, text, **fields):
        self.app.brain.reply = decision(**fields)
        self.app.hear(text)

    def wait_for(self, check):
        deadline = time.monotonic() + 3
        while not check():
            self.assertLess(time.monotonic(), deadline, "timed out")
            time.sleep(0.01)

    def test_a_stuck_app_job_goes_to_the_mac_session_by_itself(self):
        self.pilot.run.return_value = ("stuck", "")
        self.hear("draw a circle", action="app", target="Preview", prompt="Draw a circle")
        self.wait_for(lambda: self.app.courier.sent)
        name, message = self.app.courier.sent[0]
        self.assertEqual(name, "Mac control")
        self.assertTrue(message.startswith("Draw a circle"))
        self.assertIn(self.mac.id, self.app.followed)

    def test_the_helper_passes_on_what_takes_eyes(self):
        self.helper.do.return_value = "NEEDS EYES"
        self.hear("what is on my screen", action="do", prompt="What is on the screen?")
        self.wait_for(lambda: self.app.courier.sent)
        self.assertEqual(self.app.courier.sent, [("Mac control", "What is on the screen?")])
        self.assertNotIn("NEEDS EYES", " ".join(self.said))

    def test_the_general_helper_does_anything_else(self):
        self.helper.do.return_value = "Three files."
        self.hear("how many files", action="do", prompt="How many files are on the Desktop?")
        self.wait_for(lambda: self.said)
        self.assertEqual((self.said, self.app.courier.sent), (["Three files."], []))
        self.helper.do.assert_called_once_with("How many files are on the Desktop?")
        self.hear("and folders")
        self.assertEqual(self.app.brain.turns[-1]["recent"], [{"asked": "how many files", "did": "do", "result": "Three files."}])

    def test_a_task_gets_the_real_words_and_one_owner(self):
        self.worker.do.return_value = "Reviewed and approved, and Samir knows."
        self.hear("see what Sameer wants and do it", action="task", prompt="Read Discord and do it")
        self.wait_for(lambda: self.said)
        self.worker.do.assert_called_once_with(mock.ANY)
        self.assertTrue(self.worker.do.call_args.args[0].startswith("The user said: see what Sameer wants and do it\n\nRead Discord and do it"))

    def test_the_task_helper_can_use_apps_and_sessions(self):
        self.pilot.run.return_value = ("done", "He wants a review.")
        self.assertEqual(self.app.act({"kind": "app", "target": "Discord", "goal": "read"}), "He wants a review.")
        result = []
        threading.Thread(target=lambda: result.append(self.app.act({"kind": "session", "target": self.mac.ref, "goal": "Review"}))).start()
        self.wait_for(lambda: self.app.courier.sent)
        self.app.report_finished({"session_id": self.mac.id, "last_assistant_message": "Looks good."})
        self.wait_for(lambda: result)
        self.assertEqual((result, self.said), (["Looks good."], []))

    def test_does_not_ask_for_what_you_just_asked_for(self):
        self.consent.given.return_value = True
        self.hear("reply to him")
        self.assertTrue(self.app.confirm("press Send in Discord"))
        self.consent.given.assert_called_once_with(["reply to him"], "press Send in Discord")
        self.assertEqual(self.app.approvals.pending(), [])

    def test_some_things_are_always_asked(self):
        claude = FakeClaude({"asked_for": True})
        self.assertFalse(consent.Consent(claude).given(["delete it"], "press Delete in Finder"))
        self.assertTrue(consent.Consent(claude).given(["reply"], "press return in Discord"))
        self.assertFalse(consent.Consent(FakeClaude(ClaudeError("no"))).given(["reply"], "press return in Discord"))

    def test_a_project_that_has_a_session_gets_no_second_one(self):
        with mock.patch("claude_voice.app.sessions.find_folder", return_value=Path("/x")), \
                mock.patch("claude_voice.app.start_session", return_value="abcd1234") as start:
            self.hear("open up a session and review his PR", action="new_session", target="x", prompt="Review his pull request")
            self.wait_for(lambda: self.app.courier.sent)
            start.assert_not_called()
            self.hear("start a new session in x", action="new_session", target="x", prompt="y", title="t")
            self.wait_for(lambda: start.called)

    def test_you_hear_how_a_new_session_ends(self):
        self.app.brain.reply = decision(summary="It is approved.")
        with mock.patch("claude_voice.app.start_session", return_value="abcd1234"):
            self.app._start_session("Review", "x", "area")
        self.app.report_finished({"session_id": "abcd1234-more", "cwd": "/area", "last_assistant_message": "Done"})
        self.assertEqual(self.said, ["It is approved."])

    def test_it_can_be_stopped_without_an_error(self):
        started, stop = threading.Event(), threading.Event()

        def work(goal):
            started.set()
            stop.wait(3)
            raise ClaudeError("Claude did not answer")
        self.helper.do.side_effect, self.helper.stop.side_effect = work, stop.set
        self.hear("count everything", action="do", prompt="x")
        started.wait(3)
        self.assertEqual(self.app.helpers.busy, "Working on it")
        self.app.stop_helping()
        self.wait_for(lambda: self.app.recent)
        self.assertEqual((self.said, self.app.recent[0]["result"], self.app.helpers.busy), ([], "Stopped by the user", ""))

    def test_its_permissions_are_asked_as_our_own(self):
        self.helper.claude.session_id = "own"
        approval = self.app.on_permission({"session_id": "own", "tool_name": "Bash", "tool_input": {"command": "rm x"}})
        self.assertEqual(self.said, ["I want to delete files. Is that fine?"])
        self.app.stop_helping()
        self.assertEqual((approval.answered.is_set(), approval.allowed), (True, False))

    def test_the_box_can_look_but_not_touch(self):
        def look(command):
            return subprocess.run([ROOT / "bin/look", command], capture_output=True, text=True)
        with tempfile.TemporaryDirectory() as folder:
            (Path(folder) / "a.txt").write_text("hello")
            (Path(folder) / ".env").write_text("secret")
            self.assertEqual(look(f"cat '{folder}/a.txt' | wc -c").stdout.strip(), "5")
            for command in (f"touch '{folder}/b'", f"rm '{folder}/a.txt'", f"cat '{folder}/.env'", "curl -sm 3 https://apple.com",
                            f"bash -c \"echo x > '{folder}/b'\"", f"kill -0 {os.getpid()}", "open -a Calculator",
                            "osascript -e 'tell application \"Finder\" to activate'", "defaults write local.cv-test a 1 && defaults read local.cv-test"):
                self.assertNotEqual(look(command).returncode, 0, command)
            self.assertEqual(sorted(p.name for p in Path(folder).iterdir()), [".env", "a.txt"])

    def test_yes_reaches_a_waiting_press(self):
        answers = []
        threading.Thread(target=lambda: answers.append(self.app.confirm("press Send in Mail"))).start()
        self.wait_for(self.app.approvals.pending)
        self.app.hear("yes")
        self.wait_for(lambda: answers)
        self.assertEqual((answers, self.said[0]), ([True], "I want to press Send in Mail. Is that fine?"))

    def test_stopping_says_no_to_a_waiting_press(self):
        answers = []
        threading.Thread(target=lambda: answers.append(self.app.confirm("press Send in Mail"))).start()
        self.wait_for(self.app.approvals.pending)
        self.app.stop_helping()
        self.wait_for(lambda: answers)
        self.assertEqual((answers, self.pilot.stopped), ([False], True))

    def test_opens_only_apps_and_secure_pages(self):
        with mock.patch("claude_voice.helpers.subprocess.run", return_value=mock.Mock(returncode=0)) as run:
            self.app.helpers._open("youtube.com")
            self.app.helpers._open("Notes")
            self.app.helpers._open("ssh://host")
        self.assertEqual([call.args[0] for call in run.call_args_list], [["open", "https://youtube.com"], ["open", "-a", "Notes"]])

    def test_the_brain_tries_once_more(self):
        brain = Brain()
        brain.claude = FakeClaude(ClaudeError("no answer"), decision())
        self.assertEqual(brain.decide({})["action"], "answer")

    def test_the_brain_starts_fresh_after_a_while(self):
        brain = Brain()
        brain.claude = FakeClaude(*[decision()] * 30)
        for _ in range(30):
            brain.decide({})
        self.assertEqual(brain.claude.renewed, 1)

    def test_own_sessions_share_one_folder(self):
        done = mock.Mock(returncode=0, stdout="backgrounded · 10902cbe · Tool check")
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(courier, "JOBS", Path(folder) / "jobs"), \
                mock.patch.object(courier.subprocess, "run", return_value=done) as run:
            self.assertEqual(courier.start_session("Rename photos", "x"), "10902cbe")
            courier.start_session("Fix it", "x", folder)
            self.assertEqual([c.kwargs["cwd"] for c in run.call_args_list], [Path(folder) / "jobs", Path(folder)])
            with self.assertRaises(courier.DeliveryError):
                courier.start_session("Fix it", "x", "/no/such/folder")

    def test_reads_what_was_said_in_a_session(self):
        def line(kind, content, **more):
            return json.dumps({"type": kind, "message": {"content": content}, **more})
        with tempfile.TemporaryDirectory() as folder:
            (Path(folder) / "p").mkdir()
            (Path(folder) / "p/22222222-x.jsonl").write_text("\n".join([
                line("user", "<system-reminder>x</system-reminder>Fix it"), line("user", "hidden", isMeta=True),
                line("assistant", [{"type": "tool_use"}]), line("user", [{"type": "tool_result"}]), "broken",
                line("assistant", [{"type": "text", "text": "Commit it?"}])]))
            with mock.patch.object(sessions, "TRANSCRIPTS", Path(folder)):
                found = sessions.last_messages(Session("22222222-x", "A", "/x", "closed"))
        self.assertEqual(found, [{"who": "user", "text": "Fix it"}, {"who": "assistant", "text": "Commit it?"}])


if __name__ == "__main__":
    unittest.main()
