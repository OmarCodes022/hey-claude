# Working on it

    ./build.sh && open "../build/new/Claude Voice.app"
    tests/run.sh

Needs macOS 26, Apple's command line tools, and no other packages. The tests make no sound and need no Claude.

`build.sh` signs with a certificate named "Claude Voice Local Signing" if you have one, so that macOS remembers its permissions
after a new build. `../install.sh` makes one. Without it, macOS asks again.

The setup learns a voice from ten recordings, with what is in `learning/`, and keeps the result in
`~/Library/Application Support/Claude Voice/claude.bin`. Next to it, `claude-checker.bin` is the part of
the checker that learned the same voice. Without it, the one for everybody in `learning/` is used. Choosing "Hey Claude" adds
`hey-claude-checker.bin`, learned in the same way. Nothing is trained by hand.

## Files

| File | Does |
|---|---|
| **Deciding** | |
| `Controller` and its extensions | Joins the parts |
| `Flow` | When the ears are open. Every situation is tested |
| `TalkKey`, `Controller+Hold` | A short press or a held key, and what can go wrong with it |
| `Job` | What you still wait for, from asking to its answer |
| `Command`, `Words`, `Sounds`, `Listener` | What counts as dismiss or stop, and as yes or no, in one language and in other letters |
| `Relay` | What the app has to say, in Claude's own voice |
| **Claude Code** | |
| `Session`, `Briefing` | One Claude in a hidden terminal, and what it has to know about being an app |
| `Terminal`, `Grid`, `Steady`, `Transcript`, `ClaudeFolder` | Typing there, reading its screen, and what is said |
| `Notifiers` | Keeps the pings of other tools out of this app, and gives them back |
| `Permissions`, `Step`, `HookServer`, `Access`, `Lock` | Many questions become one, and the two switches for more access |
| **Sound** | |
| `Microphone`, `WakeNet`, `Gain` | Hears the name |
| `Ear`, `EarOver`, `Checker` | Look again, and better, before the name counts: a sigh is not one. The second while Claude talks |
| `EchoRemover`, `EchoFilter`, `Spectrum` | Take Claude's own voice out of the sound, so that you can interrupt it quietly |
| `Recorder`, `Variations`, `Learner`, `Trainer`, `Teacher` | Learn a voice: ten recordings, many variations of them, and a few seconds of training |
| `Playback`, `OtherApps`, `Speaker` | What else plays or records, and on which kind of speaker |
| `Silencer`, `Chime` | Quiet without hanging up, and the sound |
| `Dictation`, `Captions`, `Overheard` | Write down speech: your yes or no, its words while it talks, and short commands the call got wrong |
| **What you see** | |
| `Popup`, `Pill`, `Wave`, `Burst`, `Hover` | The pop-up |
| `DoubleTap` | Two taps of Command, Option or Control as a shortcut |
| `MenuBar`, `ClaudeWindow`, `HotKeys`, `Shortcut`, `Login`, `Settings` | The menu, Claude's screen, keys and settings |
| `window/` | The setup, the settings, learning a voice, updates, and removing it all |
| `Tidy` | When to sum up a long conversation, so that answers come sooner |
| `ScreenQuestion` | Reads the questions that only stand on Claude's screen, so that a yes answers them |
| `MacAccess` | What macOS wants allowed once, on one page |
| `Pause` | How long it hears nothing, up to a day |
| `Option` | The same settings for Claude: `ClaudeVoice --settings` |
| `SystemQuestion` | Notices when macOS itself asks something |
| `Report`, `Updates`, `Main` | What a report shows, a look for new versions, and where it starts |
