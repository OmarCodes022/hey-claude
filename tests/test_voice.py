import threading
import time
import unittest

from claude_voice.voice import Voice, pick_device

LISTING = "   94 Kitchen Speaker\n   82 MacBook Air Speakers\n"


class FakeProcess:
    """Talks until it is stopped, or finishes at once."""

    def __init__(self, endless=False):
        self.done = threading.Event()
        if not endless:
            self.done.set()

    def wait(self):
        self.done.wait(5)

    def poll(self):
        return 0 if self.done.is_set() else None

    def terminate(self):
        self.done.set()


class VoiceTest(unittest.TestCase):
    def test_uses_the_chosen_speaker_only_when_connected(self):
        self.assertEqual(pick_device(LISTING, "Kitchen"), "Kitchen Speaker")
        self.assertIsNone(pick_device("   82 MacBook Air Speakers\n", "Kitchen"))
        self.assertIsNone(pick_device(LISTING, None))

    def test_sentences_keep_their_order(self):
        said = []
        voice = Voice(start=lambda text: said.append(text) or FakeProcess(), tail=0)
        for text in ("one", "two", "three"):
            voice.speak(text)
        voice.finish()
        self.assertEqual(said, ["one", "two", "three"])

    def test_skip_ends_one_and_goes_on_with_the_next(self):
        said = []
        voice = Voice(start=lambda text: said.append(text) or FakeProcess(endless=text == "one"), tail=0)
        voice.speak("one")
        voice.speak("two")
        while voice._process is None:
            time.sleep(0.01)
        voice.skip()
        voice.finish()
        self.assertEqual(said, ["one", "two"])

    def test_stop_goes_quiet_and_drops_the_rest(self):
        said, changes = [], []
        voice = Voice(changes.append, lambda text: said.append(text) or FakeProcess(endless=True), tail=0)
        voice.speak("one")
        voice.speak("two")
        while voice._process is None:
            time.sleep(0.01)
        voice.stop()
        voice.finish()
        self.assertEqual(said, ["one"])
        self.assertIsNone(changes[-1])


if __name__ == "__main__":
    unittest.main()
