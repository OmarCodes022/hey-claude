"""The whole flow, with a fake brain, voice and pop-up."""
import threading
import time
import unittest

from claude_voice.approvals import plain_answer
from claude_voice.conversation import Conversation
from claude_voice.jobs import Job
from tests.test_core import IDLE, make_app, reply


class FakeVoice:
    def __init__(self):
        self.said, self.stopped, self.skipped, self.muted = [], 0, 0, False
        self.on_change = None

    def speak(self, text):
        self.said.append(text)

    def stop(self):
        self.stopped += 1

    waiting = False

    def skip(self):
        self.skipped += 1

    def pause(self, on):
        pass


class FakeScreen:
    def __init__(self):
        self.now, self.flashed, self.ducking = ("idle", ""), [], False

    def show(self, state, text="", card=None, more=False):
        self.now = (state, card["title"] if card else text)

    def duck(self, on):
        self.ducking = on

    def flash(self, state, card=None):
        self.flashed.append((state, card.get("title") or card["text"] if card else ""))

    def expect(self, names):
        self.names = names


class ConversationTest(unittest.TestCase):
    def setUp(self):
        self.voice, self.screen = FakeVoice(), FakeScreen()
        app = make_app(None)
        self.brain = app.brain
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
        self.assertEqual(self.brain.turns[0]["user_said"], "how is it going?")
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
        self.assertEqual(self.brain.turns[0]["user_said"], "how is it going")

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
        self.brain.think = lambda turn, calls: release.wait(3) and reply()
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

    def test_rough_recognizer_can_play_music_but_not_allow(self):
        approval = self.talk.app.on_permission(
            {"session_id": IDLE.id, "tool_name": "Bash", "tool_input": {"command": "ls"}})
        self.hear("Claude, guess.")
        self.talk.on_screen_event({"early": "Claude yes", "final": True})
        self.assertFalse(approval.answered.is_set())
        self.press_escape()
        self.hear("Claude, place news.")
        self.talk.on_screen_event({"early": "Claude play snooze", "final": True})
        self.wait_for(lambda: self.talk.app.media.ran == ["song snooze"])

    def test_play_waits_for_the_song_after_a_pause(self):
        now = [100]
        self.talk.ears.clock = lambda: now[0]
        self.hear("Claude, play.")
        now[0] += 0.8
        self.talk.ears.tick()
        self.hear("Hips Don't Lie.")
        now[0] += 1.5
        self.talk.ears.tick()
        self.wait_for(lambda: self.talk.app.media.ran == ["song hips don't lie"])

    def test_waits_for_the_rest_of_a_song_name(self):
        now = [100]
        self.talk.ears.clock = lambda: now[0]
        self.hear("Claude, play hips don't", final=False)
        now[0] += 0.7
        self.talk.ears.tick()
        self.hear("Claude, play hips don't lie", final=False)
        now[0] += 1.5
        self.talk.ears.tick()
        self.wait_for(lambda: self.talk.app.media.ran)
        self.assertEqual(self.talk.app.media.ran, ["song hips don't lie"])

    def test_searches_ahead_while_waiting_for_the_rest(self):
        self.hear("Claude, play snooze")
        self.assertEqual((self.talk.app.media.ready, self.talk.app.media.ran), (["song snooze"], []))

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
        self.brain.think = lambda turn, calls: release.wait(3) and reply("too late")
        self.hear("Claude, do x", "send")
        self.assertEqual(self.screen.now[0], "thinking")
        self.press_escape()
        release.set()
        self.talk.work.put({"request": 99, "text": "old"})  # handled after the cancelled one
        self.wait_for(self.talk.work.empty)
        time.sleep(0.05)
        self.assertEqual((self.voice.said, self.talk.app.courier.sent), ([], []))

    def test_stop_skips_one_message_and_everything_ends_the_work(self):
        jobs, ended = self.talk.app.toolbox.jobs, []
        for steps, skipped, ends in (([self.press_escape], 0, 1), ([lambda: self.press("skip")], 1, 0), ([lambda: self.talk.submit("stop")], 1, 0),
                                     ([lambda: self.talk.submit("stop everything")], 0, 1)):
            self.voice.skipped, ended[:], jobs.running = 0, [], {}
            jobs.running[1] = Job(1, "helper", "x", None, lambda: ended.append(1))
            self.talk.saying = "a long answer"
            for step in steps:
                step()
            self.assertEqual((self.voice.skipped, len(ended)), (skipped, ends))
        jobs.running[1] = Job(1, "helper", "x", None, lambda: ended.append(1))
        self.talk.saying = None
        self.talk.submit("stop")  # it is not talking, so this is about the work
        self.assertEqual((jobs.running, self.talk.app.media.ran), ({}, []))

    def finish_saying(self, text, conversation):
        self.talk._speak(text, conversation)
        self.talk._voice_changed(text)
        self.talk._voice_changed(None)

    def test_a_conversation_goes_on_without_the_name_and_without_send(self):
        now = [100]
        self.talk.ears.clock = lambda: now[0]
        self.finish_saying("What do you have in the fridge?", True)
        self.assertEqual(self.screen.now[0], "listening")
        self.hear("in the fridge?", final=False)  # its own last words
        self.assertEqual(self.talk.ears._join(), "")
        now[0] += 3
        self.hear("Eggs and", final=False)
        now[0] += 2
        self.talk.ears.tick()
        self.assertTrue(self.talk.ears.listening)  # that sentence is not finished
        self.hear("Eggs and some rice.")
        now[0] += 1.9
        self.talk.ears.tick()
        self.wait_for(lambda: self.brain.turns)
        self.assertEqual(self.brain.turns[0]["user_said"], "Eggs and some rice.")

    def test_it_stops_listening_when_nothing_follows_or_it_is_done(self):
        now = [100]
        self.talk.ears.clock = lambda: now[0]
        self.finish_saying("It is done.", False)
        self.assertFalse(self.talk.ears.listening)
        self.finish_saying("Anything else?", True)
        now[0] += 8
        self.talk.ears.tick()
        self.assertFalse(self.talk.ears.listening)
        self.finish_saying("Anything else?", True)
        now[0] += 5
        self.hear("That's all.")
        now[0] += 2
        self.talk.ears.tick()
        self.assertEqual((self.talk.ears.listening, self.brain.turns), (False, []))

    def test_a_video_is_not_an_answer(self):
        self.finish_saying("Anything else?", True)
        self.talk.on_screen_event({"heard": "Subscribe to my channel.", "final": True, "played": True})
        self.assertEqual(self.talk.ears._join(), "")

    def test_a_result_waits_until_you_have_finished_talking(self):
        self.hear("Claude, I want", final=False)
        self.talk._speak("The report is ready.")
        self.assertEqual(self.voice.said, [])
        self.press_escape()
        self.talk._speak_held()
        self.assertEqual(self.voice.said, ["The report is ready."])

    def test_a_video_that_says_claude_does_not_wake_it(self):
        self.talk.on_screen_event({"early": "Claude what time is it", "final": False, "played": True})
        self.talk.on_screen_event({"heard": "Claude, what time is it?", "final": True, "played": True})
        self.assertFalse(self.talk.ears.listening)
        self.hear("Claude, what time is it?")
        self.assertTrue(self.talk.ears.listening)

    def test_talking_over_it_does_not_end_the_work(self):
        self.talk._voice_changed("It is seven degrees.")
        self.talk.app.toolbox.jobs.running[1] = Job(1, "helper", "x", None, None)
        self.hear("It is seven. Claude, what about Cairo", final=False)
        self.assertEqual((self.voice.stopped, len(self.talk.app.toolbox.jobs.running)), (1, 1))

    def test_permission_by_voice_needs_no_send(self):
        approval = self.talk.app.on_permission(
            {"session_id": IDLE.id, "tool_name": "Bash", "tool_input": {"command": "ls"}})
        self.talk._draw()
        self.assertEqual(self.screen.now, ("asking", approval.question))
        self.hear("Yes.")  # not read out yet
        self.assertFalse(approval.answered.is_set())
        self.hear("Claude, yes.")
        self.assertTrue(approval.answered.wait(3) and approval.allowed)

    def ask(self, command):
        approval = self.talk.app.on_permission(
            {"session_id": IDLE.id, "tool_name": "Bash", "tool_input": {"command": command}})
        self.talk._voice_changed(approval.spoken)
        return approval

    def test_a_bare_answer_counts_once_the_question_was_read_out(self):
        for word, allowed in (("Yes.", True), ("Okay.", True), ("Deny.", False), ("No, no.", False)):
            approval = self.ask("ls")
            self.hear("Allow it?")  # its own voice
            self.assertFalse(approval.answered.is_set())
            self.talk._voice_changed(None)
            self.hear("Yes, I told him that yesterday.")  # talking to someone else
            self.assertFalse(approval.answered.is_set())
            self.hear(word)
            self.assertEqual((approval.answered.is_set(), approval.allowed), (True, allowed), word)

    def test_it_never_answers_its_own_question(self):
        approval = self.ask("ls")
        self.hear("A session wants to run", final=False)
        self.talk._voice_changed(None)  # quiet, but its last words are still on their way
        for own in ("Is that fine?", "that fine", "fine"):
            self.hear(own)
        self.assertFalse(approval.answered.is_set())
        risky = self.ask("allow it")  # even when an answer is part of the command
        risky.title = "run allow it"
        self.talk._voice_changed(risky.spoken)
        self.talk._voice_changed(None)
        self.hear("Allow it.")
        self.assertFalse(risky.answered.is_set())
        self.hear("Yes.")
        self.assertTrue(risky.allowed)

    def test_an_old_yes_does_not_answer_a_new_question(self):
        now = [100]
        self.talk.ears.clock = lambda: now[0]
        self.hear("Yes", final=False)
        self.hear("Yes.")
        approval = self.ask("ls")
        self.hear("Okay.")  # too soon to be about this one
        self.hear("A session", final=False)
        now[0] += 5
        self.talk._voice_changed(None)
        self.talk.ears.tick()
        self.assertFalse(approval.answered.is_set())

    def test_can_answer_while_the_question_is_still_being_read(self):
        approval = self.ask("ls")
        self.talk.read_out = approval, time.monotonic()  # a moment later
        self.hear("Allow.")
        self.assertTrue(approval.allowed)
        self.assertEqual(self.voice.stopped, 1)

    def test_no_question_ends_in_an_answer(self):
        ending = self.ask("ls").spoken.split(". ")[-1].split()
        self.assertTrue(all(plain_answer(" ".join(ending[i:])) is None for i in range(len(ending))))

    def test_a_bare_answer_does_not_wait_for_the_final_text(self):
        now = [100]
        self.talk.ears.clock = lambda: now[0]
        approval = self.ask("ls")
        self.talk._voice_changed(None)
        self.hear("Yes", final=False)
        self.talk.ears.tick()
        self.assertFalse(approval.answered.is_set())
        now[0] += 0.6
        self.talk.ears.tick()
        self.assertTrue(approval.allowed)
        later = self.ask("rm x")
        self.talk._voice_changed(None)
        self.hear("Yes.")  # the late final text of the first answer
        self.assertFalse(later.answered.is_set())

    def test_a_bare_answer_is_for_the_last_question_and_not_for_an_old_one(self):
        first, second = self.ask("one"), self.ask("two")
        self.talk._voice_changed(None)
        self.hear("Yes.")
        self.assertEqual((first.answered.is_set(), second.allowed), (False, True))
        self.assertEqual(self.voice.said[-1], first.spoken)  # so it is asked again
        self.talk._voice_changed(first.spoken)
        self.talk._voice_changed(None)
        self.talk.read_out = first, time.monotonic() - 61
        self.hear("Yes.")
        self.assertFalse(first.answered.is_set())

    def test_escape_hides_a_question_without_answering_it(self):
        approval = self.talk.app.on_permission(
            {"session_id": IDLE.id, "tool_name": "Bash", "tool_input": {"command": "ls"}})
        self.press_escape()
        self.assertEqual(self.screen.now[0], "idle")
        self.assertFalse(approval.answered.is_set())
        self.assertEqual(len(self.talk.app.approvals.pending()), 1)


if __name__ == "__main__":
    unittest.main()
