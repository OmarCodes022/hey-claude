import unittest
from unittest import mock

from claude_voice import media


class MediaTest(unittest.TestCase):
    def test_everyday_phrases(self):
        phrases = {
            "next": ["Next song.", "skip", "Skip this one", "play the next track please", "um, next"],
            "previous": ["Previous song", "play the last song", "go back one song"],
            "pause": ["Pause.", "stop the music", "can you pause it", "stop"],
            "play": ["Play", "resume the music", "continue"],
            "louder": ["louder", "Turn it up", "turn up the music", "volume up a bit"],
            "quieter": ["quieter please", "turn the volume down", "turn down the music"],
            "volume 40": ["volume 40", "Set the volume to 40%.", "volume at 40 percent"],
            "what": ["What's playing?", "what song is this", "what is this song called"],
        }
        for command, texts in phrases.items():
            for text in texts:
                self.assertEqual(media.parse(text), command, text)

    def test_leaves_real_requests_to_the_brain(self):
        for text in ("play something calm by SZA", "stop the tests in Iconik", "go back", "next steps for the project",
                     "pause the deployment", "turn it into a PDF", "what is this error", "skip the failing test"):
            self.assertIsNone(media.parse(text), text)

    def test_volume_stays_in_range(self):
        with mock.patch.object(media, "osascript", side_effect=["95", "", "missing value"]) as script:
            self.assertEqual(media.Media().run("louder"), {"kind": "volume", "level": 100})
            script.assert_called_with("set volume output volume 100")
            self.assertEqual(media.Media().run("louder")["kind"], "done")

    def test_next_shows_the_new_song(self):
        songs = [{"title": "One", "artist": "A"}, {"title": "One", "artist": "A"}, {"title": "Two", "artist": "B"}]
        with mock.patch.object(media, "now_playing", side_effect=songs), mock.patch.object(media, "send") as send:
            card = media.Media().run("next")
            self.assertEqual(card, {"kind": "song", "title": "Two", "artist": "B", "playing": True})
            self.assertEqual(media.in_words(card), "Two by B")
            send.assert_called_once_with("next")

    def test_nothing_playing(self):
        with mock.patch.object(media, "now_playing", return_value={}), mock.patch.object(media, "send") as send:
            self.assertEqual(media.Media().run("pause"), media.NOTHING)
            send.assert_not_called()


if __name__ == "__main__":
    unittest.main()
