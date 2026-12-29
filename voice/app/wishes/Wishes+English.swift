extension Wishes.Table {
    static let english = Self(
        music: ["music", "song", "track", "tunes"], articles: ["", "the", "my"],
        numbers: ["zero": 0, "five": 5, "ten": 10, "fifteen": 15, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "half": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90, "hundred": 100],
        before: ["claude", "hey", "ok", "okay", "er", "ah", "oh", "yo", "well", "so", "now", "then", "yeah", "nah", "hang on", "please", "just", "can you", "could you", "would you", "will you", "can we", "let s", "i want you to", "go ahead and"],
        after: ["please", "for me", "now", "right now", "real quick", "thanks", "thank you", "claude", "a bit", "a little", "a little bit", "a sec", "a second", "for a sec", "for a second", "for a moment", "would you"],
        says: [
            (.pause, ["pause", "pause *", "pause it", "pause that", "stop *", "stop this song", "stop playing", "stop playing *", "turn off *", "turn * off", "put * on pause", "shut off *", "hold *", "pause this song", "stop playback", "pause playback"]),
            (.play, ["play music", "play the music", "play my music", "play some music", "resume", "resume *", "unpause", "unpause *", "start music", "start the music", "continue *", "keep playing", "turn on the music", "turn the music on", "turn * back on",
                     "put on music", "put on some music", "put some music on", "put the music on", "put * back on", "resume playback"]),
            (.next, ["next", "next *", "next one", "the next one", "skip", "skip this", "skip *", "skip this one", "skip this song", "skip this track", "play next *", "play the next song", "play the next track", "go to the next song", "go to the next track", "the next song", "change the music", "change the song", "change the track"]),
            (.louder, ["louder", "a bit louder", "a little louder", "make it louder", "make it a bit louder", "make it a little louder", "make * louder", "turn it up", "turn that up", "turn * up", "turn up *", "turn the volume up", "turn up the volume", "turn the sound up", "volume up", "raise the volume", "increase the volume"]),
            (.quieter, ["quieter", "softer", "a bit quieter", "a little quieter", "make it quieter", "make it a bit quieter", "make it a little quieter", "make * quieter", "turn it down", "turn that down", "turn * down", "turn down *", "turn the volume down", "turn down the volume", "turn the sound down", "volume down", "lower the volume", "decrease the volume"]),
            (.mute, ["mute", "mute it", "mute the sound", "mute the mac", "mute my mac", "mute the volume", "mute the music", "turn off the sound", "turn the sound off"]),
            (.unmute, ["unmute", "unmute it", "unmute the sound", "unmute the mac", "unmute my mac", "unmute the music", "turn on the sound", "turn the sound on", "turn the sound back on", "put the sound back on"])],
        levels: ["volume #", "volume to #", "volume at #", "the volume to #", "set volume to #", "set the volume to #", "set the volume at #", "put the volume at #", "put the volume to #", "put the volume on #", "put the sound at #", "turn the volume to #", "turn the volume up to #", "turn the volume all the way up to #", "put the volume all the way up to #", "turn the volume down to #", "change the volume to #"],
        opens: ["open", "open up", "launch", "switch to", "bring up", "pull up"],
        // These could be about anything: a list that Claude reads out, a question of his, an offer in a mail
        unclear: ["pause it", "pause that", "next", "next one", "the next one", "skip", "skip this", "skip this one", "turn it up", "turn that up", "turn it down", "turn that down", "make it louder", "make it a bit louder", "make it a little louder", "make it quieter", "make it a bit quieter", "make it a little quieter",
                  "resume", "keep playing", "stop playing", "mute it"],
        plain: ["calendar", "mail", "finder", "terminal", "calculator", "notes", "reminders", "messages", "photos", "maps", "dictionary", "app store", "system settings"])
}
