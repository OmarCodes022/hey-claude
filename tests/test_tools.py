"""Hands and all the tools, with no Claude, no network and no real app."""
import json
import os
import subprocess
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest import mock

from claude_voice import consent, courier, pilot, sessions, tools
from claude_voice.brain import Brain
from claude_voice.config import ROOT
from claude_voice.process import ClaudeError
from claude_voice.sessions import Session
from tests.test_core import make_app, reply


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


class ToolsTest(unittest.TestCase):
    def setUp(self):
        self.said, self.conversation = [], []
        self.mac = Session("22222222-x", "Mac control", "/x", "idle")
        self.area = Session("33333333-x", "Area", "/code/area", "idle")
        self.pilot, self.agents, self.consent = mock.Mock(), mock.Mock(spare=None), mock.Mock(**{"given.return_value": False})
        self.app = make_app(self.speak, lambda: [self.mac, self.area], pilot=self.pilot, agents=self.agents, consent=self.consent)
        self.brain = self.app.brain

    def speak(self, text, conversation=False):
        self.said.append(text)
        self.conversation.append(conversation)

    def hear(self, text, *uses, say=""):
        self.brain.uses, self.brain.reply = list(uses), reply(say)
        self.app.hear(text)

    def result(self):
        """The next result that comes back to the brain."""
        self.app.job_done(self.app.finished.get(timeout=3)["job"])
        return self.brain.turns[-1]["result"]

    def wait_for(self, check):
        deadline = time.monotonic() + 3
        while not check():
            self.assertLess(time.monotonic(), deadline, "timed out")
            time.sleep(0.01)

    def test_goes_on_from_one_result_to_the_next(self):
        self.pilot.run.return_value = ("done", "He wants a review of area/pull/7")
        self.hear("see what Sam wants", ("hands", {"app": "Chat", "goal": "Read"}), say="I'm looking.")
        self.assertEqual((self.said, self.brain.got), (["I'm looking."], ["Job 1 has started. Its result comes later."]))
        self.brain.uses = [("ask_session", {"ref": self.area.ref, "message": "Review area/pull/7"})]
        self.assertEqual(self.result(), "He wants a review of area/pull/7")
        self.wait_for(lambda: self.app.courier.sent)
        self.assertEqual(self.app.courier.sent, [("Area", "Review area/pull/7")])
        self.brain.reply = reply("It looks good.")
        self.app.toolbox.session_finished({"session_id": self.area.id, "last_assistant_message": "Looks good"})
        self.assertEqual((self.result(), self.said[-1]), ("Looks good", "It looks good."))

    def test_the_brain_is_free_while_work_goes_on(self):
        go = threading.Event()
        self.agents.work.side_effect = lambda claude, goal: go.wait(3) and "Report"
        self.hear("find out", ("helper", {"goal": "Find out"}))
        self.hear("and what time is it", say="Noon.")
        self.assertEqual((self.said, self.brain.turns[-1]["jobs_running"][0]["tool"]), (["Noon."], "helper"))
        go.set()
        self.assertEqual(self.result(), "Report")

    def test_a_job_that_fails_reports_too(self):
        self.pilot.run.side_effect = pilot.HandsError("Chat is not open")
        self.hear("read it", ("hands", {"app": "Chat", "goal": "Read"}))
        self.assertEqual(self.result(), "It failed: Chat is not open")

    def test_hands_say_when_names_are_not_enough(self):
        self.pilot.run.return_value = ("stuck", "It is a picture.")
        self.hear("draw", ("hands", {"app": "Preview", "goal": "Draw"}))
        self.assertIn("could not find how", self.result())

    def test_stopping_ends_all_work_without_a_report(self):
        go = threading.Event()
        self.agents.work.side_effect = lambda claude, goal: go.wait(3)
        self.agents.take.return_value.stop.side_effect = go.set
        self.hear("a", ("helper", {"goal": "a"}), ("ask_session", {"ref": self.area.ref, "message": "b"}))
        self.app.cancel()
        time.sleep(0.05)
        self.assertEqual((self.app.toolbox.jobs.running, self.app.finished.empty()), ({}, True))

    def test_helpers_and_sessions_wait_for_the_result_themselves(self):
        self.pilot.run.return_value = ("done", "Sent")
        self.assertEqual(self.app.toolbox.call("worker", "hands", {"app": "Chat", "goal": "Send"}), "Sent")
        self.assertTrue(self.app.finished.empty())

    def test_any_claude_gets_the_same_tools(self):
        ours = {t["name"] for t in tools.answer("brain", {"method": "tools/list"})["tools"]}
        theirs = {t["name"] for t in tools.answer("worker", {"method": "tools/list"})["tools"]}
        self.assertEqual(ours - theirs, {"helper", "start_session", "answer_permission", "stop_job"})
        for name in ours:
            self.assertTrue(hasattr(self.app.toolbox, f"_{name}") or hasattr(self.app.toolbox, f"_job_{name}"), name)

    def test_tools_reach_the_running_assistant(self):
        self.app.start()
        self.addCleanup(self.app.server.close)
        request = {"method": "tools/call", "params": {"name": "sessions", "arguments": {}}}
        self.assertIn("Area | /code/area", tools.answer("worker", request)["content"][0]["text"])
        request["params"] = {"name": "nonsense"}
        self.assertIn("did not work", tools.answer("worker", request)["content"][0]["text"])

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
        self.app.stop_work()
        self.wait_for(lambda: answers)
        self.assertEqual(answers, [False])

    def test_does_not_ask_for_what_you_just_asked_for(self):
        self.consent.given.return_value = True
        self.hear("reply to him")
        self.assertTrue(self.app.confirm("press Send in Chat"))
        self.consent.given.assert_called_once_with(["reply to him"], "press Send in Chat")
        self.assertEqual(self.app.approvals.pending(), [])

    def test_opens_only_apps_and_secure_pages(self):
        with mock.patch("claude_voice.toolbox.subprocess.run", return_value=mock.Mock(returncode=0)) as run:
            for target in ("youtube.com", "Notes", "ssh://host"):
                self.app.toolbox.call("brain", "open", {"target": target})
        self.assertEqual([call.args[0] for call in run.call_args_list], [["open", "https://youtube.com"], ["open", "-a", "Notes"]])

    def test_a_turn_is_tried_again_only_if_it_did_nothing(self):
        claude = FakeClaude(ClaudeError("no answer"), reply("hi"))
        claude.cancelled = False
        self.assertEqual(Brain(claude).think({"user_said": "hi"})["say"], "hi")
        claude.answers, count = [ClaudeError("no answer"), reply("hi")], iter((0, 1))
        with self.assertRaises(ClaudeError):
            Brain(claude).think({"user_said": "send it"}, lambda: next(count))

    def test_the_brain_starts_fresh_but_knows_the_last_things(self):
        claude = mock.Mock(cancelled=False, **{"ask.return_value": [{"structured_output": reply("ok")}]})
        brain = Brain(claude)
        for number in range(41):
            brain.think({"user_said": f"thing {number}"})
        claude.renew.assert_called_once()
        self.assertEqual(json.loads(claude.ask.call_args.args[0])["before_this"][-1], {"turn": "thing 39", "you_said": "ok"})

    def test_finds_folders_that_were_misheard(self):
        with tempfile.TemporaryDirectory() as home, mock.patch.object(sessions, "desktop_records", return_value=[]), \
                mock.patch.object(sessions.Path, "home", return_value=Path(home)):
            for name in ("code/area", "code/area-old", "music"):
                (Path(home) / name).mkdir(parents=True)
            self.assertEqual([p.name for p in sessions.find_folders("aria")][:1], ["area"])
            self.assertEqual(sessions.find_folders("nothing like it"), [])

    def test_own_sessions_share_one_folder(self):
        done = mock.Mock(returncode=0, stdout="backgrounded · 10902cbe · Tool check")
        with tempfile.TemporaryDirectory() as folder, mock.patch.object(courier, "JOBS", Path(folder) / "jobs"), \
                mock.patch.object(courier.subprocess, "run", return_value=done) as run:
            self.assertEqual(courier.start_session("Rename photos", "x"), "10902cbe")
            courier.start_session("Fix it", "x", folder)
            self.assertEqual([c.kwargs["cwd"] for c in run.call_args_list], [Path(folder) / "jobs", Path(folder)])
            self.assertEqual(run.call_args.args[0][-2:], ["--", "x"])
            with self.assertRaises(courier.DeliveryError):
                courier.start_session("Fix it", "x", "/no/such/folder")

    def test_some_things_are_always_asked(self):
        claude = FakeClaude({"asked_for": True})
        self.assertFalse(consent.Consent(claude).given(["delete it"], "press Delete in Finder"))
        self.assertTrue(consent.Consent(claude).given(["reply"], "press return in Discord"))
        self.assertFalse(consent.Consent(FakeClaude(ClaudeError("no"))).given(["reply"], "press return in Discord"))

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


if __name__ == "__main__":
    unittest.main()
