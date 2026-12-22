import unittest
from unittest import mock

from claude_voice import media, music_app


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
            "song hips don't lie": ["Play Hips Don't Lie.", "play the song hips don't lie please"],
            "song someone like you by adele": ["play Someone Like You by Adele"],
            "song shakira": ["play some Shakira", "play some music by Shakira", "can you play me some Shakira, please"],
            "liked": ["play my liked songs", "play my light songs", "play my liked music", "my favorites"],
            "liked shuffled": ["play my liked list on shuffle", "shuffle my liked songs"],
            "mode Video": ["video mode", "switch to video mode", "put it on the video version"],
            "mode Song": ["go back to song mode", "audio mode"],
            "repeat one": ["put it on repeat", "Put this song on repeat.", "repeat this song", "loop it", "turn on repeat"],
            "repeat off": ["turn off repeat", "turn off repeat for this song", "repeat off", "stop repeating"],
            "what": ["What's playing?", "what song is this", "what is this song called"],
        }
        for command, texts in phrases.items():
            for text in texts:
                self.assertEqual(media.parse(text), command, text)

    def test_leaves_real_requests_to_the_brain(self):
        for text in ("Play something that", "Play something that like will fire me up, something so like energetic, you know?",
                     "play some music for working out", "play the one that goes like", "play a sad song", "play a youtube video about cats", "play something by", "play the", "run the video", "stop the tests in Iconik", "go back", "next steps for the project",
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

    def test_searches_ahead_only_once(self):
        player = media.Media(mock.Mock())
        with mock.patch.object(media.threading, "Thread") as thread:
            for command in ("song hips", "song hips don't", "song hips don't lie", "next"):
                player.get_ready(command)
        self.assertEqual(thread.call_count, 1)

    def test_nothing_playing(self):
        with mock.patch.object(media, "now_playing", return_value={}), mock.patch.object(media, "send") as send:
            self.assertEqual(media.Media().run("pause"), media.NOTHING)
            send.assert_not_called()


class FakeHands:
    """A tiny music app: search results show up a moment after pressing Return."""

    def __init__(self):
        self.pressed, self.typed, self.page = [], "", ["Play Old - Song", "Play Snooze"]

    def find(self, app, role=None, text=None, limit=200):
        names = {"AXButton": self.page, "AXRadioButton": ["YT MUSIC", "Songs"], "AXComboBox": ["Search"]}.get(role, [])
        return [{"id": i, "role": role, "text": name, "frame": [0, 0, 9, 9]} for i, name in enumerate(names)]

    def wait_for(self, app, role=None, text=None, matching=lambda element: True, timeout=6):
        return next((e for e in self.find(app, role, text) if matching(e)), None)

    def press(self, element):
        self.pressed.append(element["text"])
        if element["text"] == "Songs":
            self.page = ["Play Kill Bill - SZA", "Play Snooze - SZA", "Play Snooze - Agust D"]

    def type(self, app, text):
        self.typed = text

    def key(self, app, code, flags=0):
        if code == 36:
            self.page = ["Play", "Clear", "Play Snooze live - Fan"]


class MusicAppTest(unittest.TestCase):
    def test_plays_the_first_new_result(self):
        hands = FakeHands()
        with mock.patch.object(music_app.subprocess, "run", return_value=mock.Mock(returncode=0)):
            music_app.MusicApp(hands).play("snooze")
        self.assertEqual((hands.typed, hands.pressed), ("snooze", ["Search", "Songs", "Play Snooze - SZA"]))

    def test_an_exact_first_result_needs_no_second_page(self):
        hands = FakeHands()
        with mock.patch.object(music_app.subprocess, "run", return_value=mock.Mock(returncode=0)):
            app = music_app.MusicApp(hands)
            app.search("snooze live by fan")
            self.assertEqual(hands.pressed, ["Search"])  # nothing plays yet
            app.play("snooze live by fan")
        self.assertEqual(hands.pressed, ["Search", "Play Snooze live - Fan"])  # and it did not search twice

    def test_repeat_presses_until_it_is_right(self):
        hands, names = FakeHands(), ["Repeat all", "Repeat one", "Repeat off"]
        hands.page = [names[0]]
        real = hands.press
        hands.press = lambda e: (real(e), hands.page.__setitem__(0, names[(names.index(e["text"]) + 1) % 3]))
        with mock.patch.object(music_app.subprocess, "run", return_value=mock.Mock(returncode=0)):
            music_app.MusicApp(hands).repeat("off")
        self.assertEqual((hands.pressed, hands.page), (["Repeat all", "Repeat one"], ["Repeat off"]))

    def test_picks_what_was_asked_for(self):
        songs = [{"text": t} for t in ("Play La Fuerte - Shakira", "Play Hips Don't Lie - Shakira", "Play Hips - X")]
        self.assertEqual(music_app.pick(songs, "hips dont lie")["text"], "Play Hips Don't Lie - Shakira")
        self.assertEqual(music_app.pick(songs, "something else")["text"], "Play La Fuerte - Shakira")
        self.assertEqual(music_app.pick([{"text": "Shuffle"}, *songs], "shakira")["text"], "Shuffle")

    def test_prefers_the_named_artist_over_covers_and_live_versions(self):
        songs = [{"text": f"Play {t}"} for t in ("Kill Bill - SZA", "Snooze (Sped Up) - SZA", "Snooze by SZA - Covers", "Snooze - SZA")]
        self.assertEqual(music_app.pick(songs, "snooze by sza")["text"], "Play Snooze - SZA")

    def test_a_karaoke_version_is_not_exact(self):
        self.assertGreater(music_app.misfit({"text": "Play Pink + White (By Frank Ocean) - Karaoke"}, "Pink + White by Frank Ocean")[0], 0)
        self.assertEqual(music_app.misfit({"text": "Play Pink + White - Frank Ocean"}, "Pink + White by Frank Ocean")[0], 0)

    def test_guests_in_the_title_do_not_count(self):
        songs = [{"text": "Play Superman - Eminem"}, {"text": "Play 'Till I Collapse (feat. Nate Dogg) - Eminem"}]
        self.assertEqual(music_app.pick(songs, "Till I Collapse by Eminem"), songs[1])

    def test_a_misheard_name_still_finds_the_closest_song(self):
        songs = [{"text": "Play Love Me Not - Ravyn Lenae"}, {"text": "Play Hips Don't Lie - Shakira"}]
        self.assertEqual(music_app.pick(songs, "hits don't live")["text"], "Play Hips Don't Lie - Shakira")

    def test_one_changed_button_is_not_a_new_page(self):
        self.assertFalse(music_app.is_new(["a", "b", "c", "x"], ["a", "b", "c", "d"]))
        self.assertTrue(music_app.is_new(["Shuffle", "x", "y"], ["Shuffle", "b", "c"]))


if __name__ == "__main__":
    unittest.main()
