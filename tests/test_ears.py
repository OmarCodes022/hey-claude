import unittest

from claude_voice.approvals import plain_answer
from claude_voice.ears import Ears
from claude_voice.learn import learned


class EarsTest(unittest.TestCase):
    def setUp(self):
        self.now = 100
        self.log = []
        self.shown = []
        self.pending = False
        self.ears = Ears(
            on_change=self.shown.append,
            on_submit=lambda text: self.log.append(("submit", text)),
            on_cancel=lambda quiet: self.log.append(("cancel", quiet)),
            on_stop=lambda: self.log.append("stop"),
            is_instant=lambda text: self.pending and plain_answer(text) is not None,
            clock=lambda: self.now,
        )

    def say(self, *segments):
        for text in segments:
            self.ears.hear(text, True)

    def wait(self, seconds):
        self.now += seconds
        self.ears.tick()

    def test_pauses_do_not_send(self):
        self.say("Claude, um, tell the iconic one to fix the tests.", "And push it, claud, send.")
        self.assertEqual(self.log, [("submit", "um, tell the iconic one to fix the tests. And push it")])

    def test_send_and_cancel_alone_after_a_pause(self):
        self.say("Claude, what time is it in Cairo?", "Send.")
        self.say("Hey, Claude, skip this song.", "Cancel.")
        self.assertEqual(self.log, [("submit", "what time is it in Cairo?"), ("cancel", False)])

    def test_send_inside_a_sentence_is_part_of_the_request(self):
        self.say("Claude, write to Sam.", "Send it to him tomorrow and cancel the other one.")
        self.assertEqual(self.log, [])
        self.say("Claude, send.")
        self.assertIn("Send it to him tomorrow", self.log[0][1])

    def test_other_talk_does_not_wake_it(self):
        self.say("I was looking at the cloud today.", "I told Claude to do it.", "Cancel.", "Send.")
        self.assertEqual((self.log, self.shown), ([], []))

    def test_wakes_after_another_sentence_and_when_misheard(self):
        for text in ("That was good. Claude, stop the music", "Cloud, stop the music", "Okay, Claude stop the music"):
            self.say(text, "send")
        self.assertEqual(self.log, [("submit", "stop the music")] * 3)

    def test_works_with_song_lyrics_around_it(self):
        self.say("make you famous Claude, what time is it?", "Claude, send. First night I caught")
        self.assertEqual(self.log, [("submit", "what time is it?")])
        self.say("and I told Claude, stop it", "he is with Claude, right")
        self.assertEqual(len(self.log), 1)

    def test_quick_guess_opens_early_but_decides_nothing(self):
        self.ears.glimpse("Claude", False)
        self.ears.glimpse("Claude send", False)
        self.assertEqual((self.shown, self.log), (["", "send"], []))
        self.say("Claude, what time is it?", "send")
        self.assertEqual(self.log, [("submit", "what time is it?")])
        self.ears.glimpse("Claude what time is it send", False)  # still the old request
        self.assertFalse(self.ears.listening)
        self.ears.glimpse("Claude what time is it send", True)
        self.ears.glimpse("Claude", False)
        self.assertTrue(self.ears.listening)
        self.say("The door is open.")
        self.assertEqual(self.log[-1], ("cancel", True))

    def test_misheard_send(self):
        self.say("Claude, what can you do?", "Clothes and.")
        self.assertEqual(self.log, [("submit", "what can you do?")])
        self.say("Claude, find me some clothes and shoes.")
        self.assertEqual(len(self.log), 1)

    def test_shows_words_live_and_takes_back_a_wrong_guess(self):
        self.ears.hear("Claude", False)
        self.ears.hear("Claude what's", False)
        self.assertEqual(self.shown, ["", "what's"])
        self.ears.hear("Clouds are nice", True)
        self.assertEqual(self.log, [("cancel", True)])

    def test_yes_is_instant_only_when_something_is_waiting(self):
        self.say("Claude, yes.")
        self.assertEqual(self.log, [])
        self.ears.cancel()
        self.pending = True
        self.say("Claude, yes.")
        self.assertEqual(self.log[-1], ("submit", "yes."))

    def test_name_then_pause_then_request(self):
        self.say("Claude.", "Open YouTube.", "Claude send")
        self.assertEqual(self.log, [("submit", "Open YouTube.")])

    def test_ignores_its_own_voice_but_can_be_stopped(self):
        self.ears.set_speaking(True)
        self.say("Claude, delete it. Send.")
        self.assertEqual(self.log, [])
        self.say("Claude, stop.")
        self.assertEqual(self.log, ["stop"])
        self.ears.hear("Claude, this is still its own", False)
        self.ears.set_speaking(False)
        self.say("Claude, this is still its own voice. Send.", "Claude, now me", "send")
        self.assertEqual(self.log[1:], [("submit", "now me")])

    def test_real_misheard_wakes(self):
        for heard in ("Clude, open it", "Clogged, open it", "Hey clothes open it", "A cloud, open it", "Plug, open it"):
            self.say(heard, "Send.")
        self.assertEqual(self.log, [("submit", "open it")] * 5)

    def test_normal_words_do_not_wake_it(self):
        self.say("Close the door please.", "Clouds are nice today.", "My clothes are dirty.", "I love it.",
                 "Glad you came.", "He applauded loudly.")
        self.assertEqual((self.log, self.shown), ([], []))

    def test_quick_recognizer_helps_when_the_other_mishears(self):
        self.ears.glimpse("Claude", False)
        self.say("Clogged up in my last session.", "Send.")
        self.assertEqual(self.log, [("submit", "up in my last session.")])

    def test_repeated_tries_to_send_are_all_removed(self):
        self.say("Claude, does the music go down when it is speaking, send. Clothes and... Clothes and...")
        self.assertEqual(self.log, [("submit", "does the music go down when it is speaking")])

    def test_send_does_not_wait_for_the_final_text(self):
        self.say("Claude, what time is it?")
        self.ears.hear("Send", False)
        self.wait(0.3)
        self.assertEqual(self.log, [])
        self.wait(0.3)
        self.assertEqual(self.log, [("submit", "what time is it?")])
        self.ears.hear("Send.", True)  # the late final text changes nothing
        self.say("Claude, again", "send")
        self.assertEqual(self.log[1:], [("submit", "again")])

    def test_plain_send_at_the_end_of_a_sentence_needs_a_longer_pause(self):
        self.ears.hear("Claude, what time is it send", False)
        self.wait(0.7)
        self.assertEqual(self.log, [])
        self.wait(0.7)
        self.assertEqual(self.log, [("submit", "what time is it")])

    def test_accents_from_the_real_microphone(self):
        self.say("Clude, open my last session, sound.")
        self.wait(1.3)
        self.say("Lord, open my last session.", "Zen.")
        self.say("Clog open my last session, song.")
        self.wait(1.3)
        self.assertEqual(self.log, [("submit", "open my last session"), ("submit", "open my last session."),
                                    ("submit", "open my last session")])
        self.say("Claude, turn up the sound.")
        self.wait(5)
        self.assertEqual(len(self.log), 3)

    def test_going_on_after_send_keeps_listening(self):
        self.ears.hear("Claude, write it and then send", False)
        self.wait(0.7)
        self.ears.hear("Claude, write it and then send it to Sam", False)
        self.wait(5)
        self.assertEqual(self.log, [])

    def test_learns_words_that_keep_coming_up(self):
        heard = ["Cloth, cloth, cloth, cloth, claude.", "Clothes Claude Claude Claude Claude"]
        self.assertEqual(learned(heard, "claude"), ["cloth"])

    def test_cancel_misheard(self):
        self.say("Claude, how's it going?", "Cancer.")
        self.assertEqual(self.log, [("cancel", False)])

    def test_claude_again_right_after_sending(self):
        self.ears.hear("Claude, run the tests. Claude, send", False)
        self.wait(0.6)
        self.ears.hear("Claude, run the tests. Claude, send. Claude, how's it", False)
        self.say("Claude, run the tests. Claude, send. Claude, how's it going?", "Cancer.")
        self.assertEqual(self.log, [("submit", "run the tests."), ("cancel", False)])

    def test_two_requests_in_one_breath(self):
        self.say("Claude, open my last session.")
        self.ears.hear("Send. Claude, tell", False)
        self.assertEqual(self.log, [("submit", "open my last session.")])
        self.say("Send. Claude, tell Iconik to run the tests.", "Send.")
        self.assertEqual(self.log[1:], [("submit", "tell Iconik to run the tests.")])

    def test_by_hand(self):
        self.ears.open()
        self.ears.hear("what time is it", False)
        self.ears.submit()
        self.ears.hear("what time is it?", True)
        self.assertEqual(self.log, [("submit", "what time is it")])

    def test_closes_when_nothing_follows(self):
        self.say("Claude.")
        self.wait(9)
        self.assertEqual(self.log, [("cancel", True)])
        self.say("Claude, a long thought")
        self.wait(60)
        self.assertEqual(len(self.log), 1)


if __name__ == "__main__":
    unittest.main()
