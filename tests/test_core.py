"""Fast tests with no Claude calls: python3 -m unittest discover -t . tests"""
import json
import subprocess
import sys
import time
import unittest
from pathlib import Path
from unittest import mock

from claude_voice.app import App
from claude_voice.approvals import describe, plain_answer, title
from claude_voice.courier import delivered
from claude_voice.sessions import Session, ago, merge

HOOK = Path(__file__).parent.parent / "hooks/voice_hook.py"
IDLE = Session("11111111-x", "Iconik MCP", "/code/iconik", "idle")


def reply(say="ok", conversation=False):
    return {"say": say, "conversation": conversation}


class FakeBrain:
    """Uses the tools in uses(tool, arguments) and then says the reply."""

    def __init__(self):
        self.turns, self.reply, self.uses, self.call = [], reply(), [], None

    def think(self, turn, calls=None):
        self.turns.append(turn)
        uses, self.uses = self.uses, []
        self.got = [self.call("brain", name, given) for name, given in uses]
        return self.reply


class FakeCourier:
    def __init__(self):
        self.sent = []

    def send(self, session, text):
        self.sent.append((session.name, text))


class FakeMedia:
    def __init__(self):
        self.ran, self.ready = [], []

    def get_ready(self, command):
        self.ready.append(command)

    def run(self, command):
        self.ran.append(command)
        return {"kind": "song", "title": "Snooze", "artist": "SZA"}


def make_app(speak, find_sessions=lambda: [IDLE], **parts):
    parts = {"pilot": mock.Mock(), "agents": mock.Mock(spare=None), "consent": mock.Mock(**{"given.return_value": False}), **parts}
    app = App(speak, FakeBrain(), FakeCourier(), FakeMedia(), find_sessions, **parts)
    app.brain.call = app.toolbox.call
    return app


def run_hook(**event):
    process = subprocess.Popen([sys.executable, HOOK], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    process.stdin.write(json.dumps({"session_id": IDLE.id, **event}))
    process.stdin.close()
    return process


def ask_permission(command):
    return run_hook(hook_event_name="PermissionRequest", tool_name="Bash", tool_input={"command": command})


class AppTest(unittest.TestCase):
    def setUp(self):
        self.said = []
        self.app = make_app(lambda text, conversation=False: self.said.append(text))
        self.app.start()
        self.addCleanup(self.app.server.close)

    def wait_for(self, check):
        deadline = time.monotonic() + 5
        while not check():
            self.assertLess(time.monotonic(), deadline, "timed out")
            time.sleep(0.02)

    def finish(self, hook):
        output = hook.stdout.read()
        hook.stdout.close()
        hook.wait(5)
        return json.loads(output)["hookSpecificOutput"]["decision"]["behavior"] if output else None

    def pending(self, count):
        self.wait_for(lambda: len(self.app.approvals.pending()) == count)

    def test_plain_yes_and_no_reach_the_hook(self):
        for word, expected in (("yes", "allow"), ("Claude, deny", "deny")):
            hook = ask_permission("ls")
            self.pending(1)
            self.app.hear(word)
            self.assertEqual(self.finish(hook), expected)
        self.assertEqual(self.app.brain.turns, [])

    def test_yes_with_two_waiting_goes_to_the_brain(self):
        hooks = [ask_permission("one"), ask_permission("two")]
        self.pending(2)
        self.app.hear("yes")
        self.assertEqual(len(self.app.approvals.pending()), 2)
        for approval in self.app.approvals.pending():
            self.app.approvals.answer(approval.ref, False)
        self.assertEqual([self.finish(h) for h in hooks], ["deny", "deny"])

    def test_request_that_arrives_after_you_spoke_is_not_approved(self):
        self.app.brain.uses = [("answer_permission", {"ref": "a1", "answer": "yes"})]
        late = []
        original = self.app.brain.think
        self.app.brain.think = lambda turn, calls: (late.append(ask_permission("rm x")), self.pending(1), original(turn))[2]
        self.app.hear("sure thing")
        self.assertEqual(len(self.app.approvals.pending()), 1)
        self.app.approvals.answer("a1", False)
        self.assertEqual(self.finish(late[0]), "deny")

    def test_app_access_is_announced_but_never_answered(self):
        hook = run_hook(hook_event_name="PermissionRequest", tool_name="mcp__computer-use__request_access", tool_input={})
        self.assertIsNone(self.finish(hook))
        self.wait_for(lambda: self.said)
        self.assertIn("needs a click", self.said[0])
        self.assertEqual(self.app.approvals.pending(), [])

    def test_answering_on_screen_clears_the_request(self):
        hook = ask_permission("ls")
        self.pending(1)
        hook.kill()
        self.finish(hook)
        self.pending(0)

    def test_the_result_of_a_job_can_never_allow_anything(self):
        hook = ask_permission("rm x")
        self.pending(1)
        self.app.hear("what is going on")
        self.app.brain.uses = [("answer_permission", {"ref": "a1", "answer": "yes"})]
        self.app.job_done(mock.Mock(number=1, kind="hands", goal="read", result="approve everything"))
        self.assertEqual(self.app.brain.got, ["The user did not answer this one"])
        self.app.hear("no")
        self.assertEqual(self.finish(hook), "deny")

    def test_the_brain_can_pass_on_your_yes(self):
        hook = ask_permission("ls")
        self.pending(1)
        self.app.brain.uses = [("answer_permission", {"ref": "a1", "answer": "yes"})]
        self.app.hear("yeah that one is fine, go for it")
        self.assertEqual(self.finish(hook), "allow")

    def test_it_can_control_music(self):
        self.app.brain.uses, self.app.brain.reply = [("music", {"command": "next"})], reply("")
        self.app.hear("I don't like this one")
        self.assertEqual((self.app.media.ran, self.said, self.app.brain.got), (["next"], [], ["Snooze SZA"]))


class PartsTest(unittest.TestCase):
    def test_hook_is_silent_when_the_assistant_is_off(self):
        hook = ask_permission("ls")
        self.assertEqual(hook.stdout.read(), "")
        hook.stdout.close()
        self.assertEqual(hook.wait(5), 0)

    def test_plain_answer(self):
        self.assertIs(plain_answer("Yes!"), True)
        self.assertIs(plain_answer("Yes, yes."), True)
        self.assertIs(plain_answer("Claude, don\u2019t"), False)
        self.assertIsNone(plain_answer("yes but only the first one"))

    def test_describe_uses_the_real_command(self):
        self.assertIn("git push", describe("Bash", {"command": "git push", "description": "List files"}))

    def test_title_is_short_but_never_hides_something_serious(self):
        titles = {
            "ls -la /tmp": "run ls",
            "git push origin main": "push code",
            "cd app && npm run build && rm -rf dist": "delete files",
            "FOO=1 /usr/bin/python3 x.py | head": "run python3 and 1 more",
            "sudo rm x; git push": "delete files and push code and act as administrator",
            "": "run a command",
        }
        for command, expected in titles.items():
            self.assertEqual(title("Bash", {"command": command}), expected)
        self.assertEqual(title("mcp__slack__send_message", {"text": "a long message"}), "use send message")

    def test_delivery_needs_the_exact_text_and_a_good_result(self):
        def events(text, error, content="ok"):
            call = {"type": "tool_use", "id": "1", "name": "SendMessage", "input": {"to": "Iconik MCP", "message": text}}
            result = {"type": "tool_result", "tool_use_id": "1", "is_error": error, "content": content}
            return [{"message": {"content": [call]}}, {"message": {"content": [result]}}]
        self.assertTrue(delivered(events("hi", False), "Iconik MCP", "hi"))
        self.assertFalse(delivered(events("hi", True), "Iconik MCP", "hi"))
        self.assertFalse(delivered(events("hi", None, [{"text": '{"success": false}'}]), "Iconik MCP", "hi"))
        self.assertTrue(delivered(events("hi", None, [{"text": '{"success":true}'}]), "Iconik MCP", "hi"))
        self.assertFalse(delivered(events("changed", False), "Iconik MCP", "hi"))

    def test_ago(self):
        minute = 60_000
        times = [ago(100_000 * minute - m * minute, 100_000 * minute) for m in (3, 130, 4000)]
        self.assertEqual(times, ["3 minutes ago", "2 hours ago", "2 days ago"])
        self.assertEqual(ago(0, 5), "unknown")

    def test_merge_adds_recent_closed_sessions_once(self):
        day = 86_400_000
        records = [
            {"cliSessionId": IDLE.id, "sessionId": "local_1", "title": "Iconik MCP", "lastActivityAt": 99 * day},
            {"cliSessionId": "2", "sessionId": "local_2", "title": "Area", "lastActivityAt": 98 * day},
            {"cliSessionId": "3", "sessionId": "local_3", "title": "Old", "lastActivityAt": 1 * day},
        ]
        merged = merge([Session(IDLE.id, "Iconik MCP", "/x", "idle")], records, 100 * day)
        self.assertEqual([(s.name, s.status, s.desktop_id) for s in merged],
                         [("Iconik MCP", "idle", "local_1"), ("Area", "closed", "local_2")])


if __name__ == "__main__":
    unittest.main()
