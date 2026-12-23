import unittest
from unittest import mock

from claude_voice.approvals import plain_answer
from claude_voice import words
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
            on_stop=lambda everything=False: self.log.append("stop everything" if everything else "stop"),
            on_interrupt=lambda: self.log.append("stop"),
            is_instant=lambda text, quiet, sure=True: self.pending and plain_answer(text) is not None,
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
        self.wait(4)
        self.assertEqual(self.log[-1], ("cancel", True))

    def test_send_is_enough_but_not_inside_a_sentence(self):
        self.say("Claude, I want you to fix the send")
        self.wait(2)
        self.say("workflow")
        self.wait(2)
        self.assertEqual(self.log, [])
        self.say("Send.")
        self.assertEqual(self.log, [("submit", "I want you to fix the send workflow")])
        for text in ("Claude, what should I send", "Claude, open the word send"):
            self.log.clear()
            self.say(text)
            self.wait(2)
            self.assertEqual(self.log, [], text)
            self.ears.cancel()

    def test_hears_its_name_in_the_middle_of_other_talk(self):
        self.ears.glimpse("and then he said it was fine Claude", False)
        self.assertTrue(self.ears.listening)
        self.ears.glimpse("and then he said it was fine Claude what time is it", False)
        self.say("And then he said it was fine.", "What time is it?", "Send.")
        self.assertEqual(self.log, [("submit", "What time is it?")])

    def test_the_sound_of_the_name_is_enough(self):
        self.now += 5
        self.ears.called()  # the text says something else, and comes later
        self.assertTrue(self.ears.listening)
        self.ears.hear("Dude", False)
        self.ears.hear("Dude, what time is it?", False)
        self.assertEqual(self.shown[-1], "what time is it?")
        self.ears.hear("Dude, what time is it?", True, "what time is it?")
        self.ears.hear("load send", False)
        self.wait(1)
        self.assertEqual(self.log, [("submit", "what time is it?")])

    def test_the_sound_of_send_is_enough(self):
        for heard in ("open my last session, set", "open my last session. Should", "open my last session, load, sent.", "open my last session"):
            self.log.clear()
            self.say(f"Claude, {heard}")
            self.ears.sent()
            self.wait(0.6)
            self.assertEqual(self.log, [("submit", "open my last session")], heard)

    def test_the_sound_cuts_other_talk_at_the_right_moment(self):
        self.ears.hear("The council met on Tuesday", False)
        self.ears.called()
        self.ears.hear("The council met on Tuesday to talk about", False)
        self.ears.hear("The council met on Tuesday to talk about true, what time is it?", True, "what time is it?")
        self.say("Send.")
        self.assertEqual(self.log, [("submit", "what time is it?")])

    def test_the_sound_does_not_count_when_someone_talks_about_claude(self):
        self.ears.called()
        self.ears.hear("I told Claude to do it", False)
        self.assertFalse(self.ears.listening)

    def test_only_the_name_then_a_pause(self):
        self.now += 5
        self.ears.called()
        self.ears.hear("Lord.", True, "")
        self.wait(2)
        self.ears.hear("What time is it?", True, "What time is it?")
        self.say("Send.")
        self.assertEqual(self.log, [("submit", "What time is it?")])

    def test_hey_claude_is_a_choice(self):
        with mock.patch.object(words, "setting", return_value="hey claude"):
            self.ears.glimpse("Claude is a word I say a lot", True)
            self.say("Claude, what time is it?", "Send.")
            self.assertEqual((self.log, self.ears.listening), ([], False))
            self.ears.glimpse("hey Claude", False)
            self.assertTrue(self.ears.listening)
            self.say("Hey cloth, what time is it?", "Send.")
        self.assertEqual(self.log, [("submit", "what time is it?")])

    def test_everything_can_follow_stop(self):
        self.ears.set_speaking(True, "It is seven degrees.")
        self.ears.hear("Claude, stop", False)
        self.ears.set_speaking(False)
        self.ears.hear("Claude, stop everything", False)
        self.ears.hear("Claude, stop everything.", True)
        self.assertEqual([entry for entry in self.log if isinstance(entry, str)], ["stop", "stop everything"])

    def test_a_plain_stop_is_enough_while_it_talks(self):
        self.ears.set_speaking(True, "It is seven degrees.")
        self.ears.hear("It is seven stop", False)
        self.assertEqual(self.log, ["stop"])
        self.log.clear()
        self.ears.set_speaking(True, "Do not stop the tests.")
        self.ears.hear("Do not stop", False)
        self.assertEqual(self.log, [])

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
        self.ears.set_speaking(True, "Claude, delete it. Send. Claude, this is still its own voice.")
        self.say("Claude, delete it. Send.")
        self.assertEqual(self.log, [])
        self.say("Claude, stop.")
        self.assertEqual(self.log, ["stop"])
        self.ears.hear("Claude, this is still its own", False)
        self.ears.set_speaking(False)
        self.say("Claude, this is still its own voice. Send.", "Claude, now me", "send")
        self.assertEqual(self.log[1:], [("submit", "now me")])

    def test_its_name_interrupts_it_and_starts_a_request(self):
        self.ears.set_speaking(True, "It is seven degrees in Paris, with rain later.")
        self.ears.hear("It is seven", False)
        self.assertEqual(self.log, [])
        self.ears.hear("It is seven degrees Claude", False)
        self.assertEqual(self.log, ["stop"])
        self.ears.hear("It is seven degrees. Claude what about", False)
        self.ears.set_speaking(False)  # the voice reports that it is quiet a moment later
        self.ears.hear("It is seven degrees. Claude, what about Cairo?", True)
        self.say("send")
        self.assertEqual(self.log, ["stop", ("submit", "what about Cairo?")])

    def test_talking_over_it_when_only_the_quick_one_hears_the_name(self):
        own = "Your Mac is plugged into power and the battery is full at one hundred percent."
        for heard in (["Your Mac is plugged into power and...", "What time is it?"],
                      ["The battery is full at 100%.", "So, no...", "What time is it?"],
                      ["You made 50 to commit suits. What time is it?"]):
            self.log.clear()
            self.ears.set_speaking(True, own)
            self.ears.hear("Your Mac is", False)
            self.ears.glimpse("Your Mac is plugged Claude", False)
            self.assertEqual(self.log, ["stop"])
            self.ears.set_speaking(False)
            self.ears.glimpse("Your Mac is plugged Claude what time is it", False)
            self.say(*heard, "Claude, send.")
            self.assertEqual(self.log[1:], [("submit", "What time is it?")], heard)
            self.ears.glimpse("Claude, send", True)
            self.now += 10

    def test_pauses_for_other_words_and_waits_for_the_name(self):
        held = []
        self.ears.over.on_pause = held.append
        own = "Your Mac is plugged into power and the battery is full at one hundred percent."
        self.ears.set_speaking(True, own)
        self.ears.hear("Your Mac is clogged into flower", False)  # misheard by one of them only
        self.ears.glimpse("your Mac is plugged into power", False)
        self.assertEqual(held, [])
        self.say("Lord, what time is it?")
        self.ears.glimpse("your Mac what time is it", False)
        self.assertEqual((held, self.log), ([True], []))
        self.say("Lord, send.")
        self.assertEqual(self.log[0], "stop")
        self.assertIn("what time is it?", self.log[1][1])

    def test_an_answer_can_come_before_the_question_is_finished(self):
        self.ears.set_speaking(True, "What do you have in the fridge, and are you in a hurry?", expects=True)
        self.ears.glimpse("what do you have in the fridge I have eggs and rice", False)
        self.say("What do you have in the fridge? I have eggs and rice.")
        self.say("Not in a hurry.")
        self.wait(2)
        self.assertEqual(self.log[0], "stop")
        self.assertIn("eggs and rice", self.log[1][1])

    def test_an_answer_right_at_the_end_keeps_its_first_words(self):
        for own, heard, meant in (("Which mood sounds right?", "Which mood sounds right? The second one sounds good", "The second one sounds good"),
                                  ("Something funny, tense, or emotional? Short, or a full-length one?", "a full-length one? Something funny", "Something funny"),
                                  ("Area or Ghost?", "Area", "Area")):
            self.log.clear()
            self.ears.set_speaking(True, own, expects=True)
            self.ears.hear(heard, False)
            self.log.clear()
            self.ears.set_speaking(False)
            self.ears.open(follow=True)
            self.ears.hear(heard, True)
            self.wait(2)
            self.assertEqual(self.log, [("submit", meant)])

    def test_goes_on_talking_if_it_was_not_for_us(self):
        held = []
        self.ears.over.on_pause = held.append
        self.ears.set_speaking(True, "Your Mac is plugged into power.")
        self.ears.glimpse("dinner is ready", False)
        self.say("Dinner is ready.")
        self.wait(5)
        self.assertEqual((held, self.log), ([True, False], []))

    def test_its_own_name_in_the_answer_does_not_block_you(self):
        self.ears.set_speaking(True, "All commits are in the Claude Voice project, and the Claude app is open.")
        self.ears.hear("All commits are in the Claude", False)
        self.ears.hear("All commits are in the Claude Voice project, and the Claude app", False)
        self.assertEqual(self.log, [])
        self.ears.glimpse("all commits are in the Claude what time is it", False)
        self.say("All commits are in the Claude Voice project. Claude, what time is it?", "send")
        self.assertEqual(self.log, ["stop", ("submit", "what time is it?")])

    def test_never_wakes_from_its_own_name(self):
        own = "I sent the group this: hi, it's Claude, Omar's famous Jarvis."
        self.ears.set_speaking(True, own)
        self.ears.called()
        self.ears.glimpse("I sent the group this hi its Claude almost", False)
        self.ears.hear("I sent the group this high it's Claude, all Mars", False)
        self.ears.set_speaking(False)
        self.ears.called()  # the speaker is a little late, and the recognizers even more
        self.ears.glimpse("I sent the group this hi its Claude almost famous", True)
        self.ears.hear("I sent the group this. High, it's Claude, Omar's famous Jarvis.", True)
        self.ears.hear("Claude, Omar's famous Jarvis.", True)
        self.assertEqual((self.log, self.ears.listening), ([], False))
        self.now += 2.5
        self.ears.called()  # but you can call it right after that
        self.assertTrue(self.ears.listening)

    def test_can_be_called_at_once_when_it_did_not_say_its_name(self):
        self.ears.set_speaking(True, "It is seven degrees.")
        self.ears.set_speaking(False)
        self.ears.called()
        self.assertTrue(self.ears.listening)

    def test_the_quick_recognizer_can_interrupt_it_too(self):
        self.ears.set_speaking(True, "It is seven degrees in Paris.")
        self.ears.glimpse("it is seven Claude", False)
        self.assertEqual(self.log, ["stop"])
        self.assertTrue(self.ears.listening)
        self.say("It is seven. Claude, pause that.", "send")
        self.assertEqual(self.log[1:], [("submit", "pause that.")])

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

    def test_a_forgotten_request_does_not_swallow_the_next(self):
        self.say("Claude, place news by.")
        self.now += 6
        self.say("Claude, what's up?", "send")
        self.assertEqual(self.log, [("submit", "what's up?")])

    def test_a_pause_does_not_start_over(self):
        self.say("Claude, write a poem.")
        self.now += 30
        self.say("About the sea.", "send")
        self.assertEqual(self.log, [("submit", "write a poem. About the sea.")])

    def test_second_opinion_on_a_misheard_command(self):
        self.pending = True
        self.say("Claude, yet.")
        self.ears.glimpse("Claude yes", True)
        self.assertEqual(self.log, [("submit", "yes")])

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
