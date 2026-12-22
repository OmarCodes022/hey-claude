"""The whole flow, with a fake brain, voice and pop-up."""
import threading
import time
import unittest

from claude_voice.app import App
from claude_voice.conversation import Conversation
from tests.test_core import IDLE, FakeBrain, FakeCourier, FakeMedia, decision


class FakeVoice:
    def __init__(self):
        self.said, self.stopped, self.muted = [], 0, False
        self.on_change = None

    def speak(self, text):
        self.said.append(text)

    def stop(self):
        self.stopped += 1


class FakeScreen:
    def __init__(self):
        self.now, self.flashed, self.ducking = ("idle", ""), [], False

    def show(self, state, text="", card=None):
        self.now = (state, card["title"] if card else text)

    def duck(self, on):
        self.ducking = on

    def flash(self, state, card=None):
        self.flashed.append((state, card["title"] if card else ""))

    def expect(self, names):
        self.names = names


class ConversationTest(unittest.TestCase):
    def setUp(self):
        self.brain, self.voice, self.screen = FakeBrain(), FakeVoice(), FakeScreen()
        app = App(None, self.brain, FakeCourier(), FakeMedia(), lambda: [IDLE])
        self.talk = Conversation(app, self.voice, self.screen)
        self.talk.app.finished = self.talk.work
        threading.Thread(target=self.talk._think, daemon=True).start()

    def hear(self, *segments, final=True):
        for text in segments:
            self.talk.on_screen_event({"heard": text, "final": final})

    def press(self, key):
        self.talk.on_screen_event({"key": key})

    def press_escape(self):
        self.press("escape")

    def wait_for(self, check):
        deadline = time.monotonic() + 3
        while not check():
            self.assertLess(time.monotonic(), deadline, "timed out")
            time.sleep(0.01)

    def test_pop_up_follows_a_request(self):
        self.hear("Claude", final=False)
        self.assertEqual(self.screen.now, ("listening", ""))
        self.assertTrue(self.screen.ducking)
        self.hear("Claude, how is it going", final=False)
        self.assertEqual(self.screen.now, ("listening", "how is it going"))
        self.hear("Claude, how is it going?", "Claude, send.")
        self.wait_for(lambda: self.voice.said == ["ok"])
        self.assertEqual(self.brain.turns[0]["text"], "how is it going?")
        self.assertFalse(self.screen.ducking)
        self.talk._voice_changed("ok")
        self.assertEqual(self.screen.now, ("speaking", "ok"))
        self.assertTrue(self.screen.ducking)
        self.talk._voice_changed(None)
        self.assertEqual(self.screen.now, ("idle", ""))

    def test_everything_by_hand(self):
        self.press("listen")
        self.assertEqual(self.screen.now, ("listening", ""))
        self.hear("how is it going", final=False)
        self.press("send")
        self.wait_for(lambda: self.voice.said == ["ok"])
        self.assertEqual(self.brain.turns[0]["text"], "how is it going")

    def test_buttons_answer_the_question_on_screen(self):
        event = {"session_id": IDLE.id, "tool_name": "Bash", "tool_input": {"command": "one"}}
        first = self.talk.app.on_permission(event)
        self.talk._draw()
        second = self.talk.app.on_permission({**event, "tool_input": {"command": "two"}})
        self.press("no")
        self.assertTrue(first.answered.is_set() and not first.allowed)
        self.assertFalse(second.answered.is_set())

    def test_media_commands_need_no_send_and_do_not_wait_for_the_brain(self):
        release = threading.Event()
        self.brain.decide = lambda turn: release.wait(3) and decision()
        self.hear("Claude, think about something", "send", "Claude, next song.")
        self.wait_for(lambda: self.screen.flashed == [("song", "Snooze")])
        self.assertEqual(self.talk.app.media.ran, ["next"])
        self.assertEqual(self.screen.now[0], "thinking")
        release.set()

    def test_asking_about_the_song_says_it_and_shows_its_card(self):
        self.hear("Claude, what's playing?")
        self.wait_for(lambda: self.voice.said == ["Snooze by SZA"])
        self.talk._voice_changed("Snooze by SZA")
        self.assertEqual(self.screen.now, ("song", "Snooze"))
        self.talk._voice_changed("something else")
        self.assertEqual(self.screen.now, ("speaking", "something else"))

    def test_steps_aside_for_a_call(self):
        self.hear("Claude, tell the team")
        self.talk._voice_changed("a long answer")
        self.talk.on_screen_event({"busy": ["com.tinyspeck.slackmacgap"]})
        self.assertFalse(self.talk.ears.listening or self.screen.ducking)
        self.assertEqual((self.voice.stopped, self.voice.muted), (1, True))
        self.talk._voice_changed("done")
        self.assertEqual(self.screen.now, ("note", "done"))
        self.talk.on_screen_event({"busy": []})
        self.assertFalse(self.voice.muted)

    def test_escape_discards_what_you_said(self):
        self.hear("Claude, delete everything")
        self.press_escape()
        self.hear("Send.")
        self.assertEqual(self.screen.flashed, [("cancelled", "")])
        self.assertEqual(self.brain.turns, [])

    def test_escape_while_thinking_stops_the_action(self):
        release = threading.Event()
        reply = decision(action="send", ref=IDLE.ref, prompt="x")
        self.brain.decide = lambda turn: release.wait(3) and reply
        self.hear("Claude, do x", "send")
        self.assertEqual(self.screen.now[0], "thinking")
        self.press_escape()
        release.set()
        self.talk.work.put({"session_id": "other"})  # handled after the cancelled one
        self.wait_for(self.talk.work.empty)
        time.sleep(0.05)
        self.assertEqual((self.voice.said, self.talk.app.courier.sent), ([], []))

    def test_escape_stops_its_voice(self):
        self.talk._voice_changed("a long answer")
        self.press_escape()
        self.assertEqual(self.voice.stopped, 1)

    def test_permission_by_voice_needs_no_send(self):
        approval = self.talk.app.on_permission(
            {"session_id": IDLE.id, "tool_name": "Bash", "tool_input": {"command": "ls"}})
        self.talk._draw()
        self.assertEqual(self.screen.now, ("asking", approval.question))
        self.hear("Yes.")
        self.assertFalse(approval.answered.is_set())
        self.hear("Claude, yes.")
        self.assertTrue(approval.answered.wait(3) and approval.allowed)

    def test_escape_hides_a_question_without_answering_it(self):
        approval = self.talk.app.on_permission(
            {"session_id": IDLE.id, "tool_name": "Bash", "tool_input": {"command": "ls"}})
        self.press_escape()
        self.assertEqual(self.screen.now[0], "idle")
        self.assertFalse(approval.answered.is_set())
        self.assertEqual(len(self.talk.app.approvals.pending()), 1)


if __name__ == "__main__":
    unittest.main()
