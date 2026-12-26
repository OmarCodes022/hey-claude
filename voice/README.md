# Working on it

The map of the code. What the app does is in [the guide](../docs/guide.md), and the ideas behind it in [how it works](../docs/how-it-works.md).

| | |
|---|---|
| `./build.sh` | Builds `../build/new/Hey Claude.app`. Another folder: `./build.sh <folder>` |
| `tests/run.sh` | All tests, about a minute. They make no sound, show nothing and need no Claude |
| `./image.sh` | Builds `../build/Hey Claude.dmg`, to install by dragging |
| `./pictures.sh` | Draws the icon and the pictures in `docs/images` from the real views, without a window |
| `../install.sh` | Builds, installs and updates, also from the old name |

Needs macOS 26, Apple's command line tools, and no other packages. Only one copy of the app can run, so quit yours before you open a new build. Add what you changed, and how
you measured it, to [the changelog](../CHANGELOG.md).

## What keeps the old name

The app was called Claude Voice until 26 December 2026. These still say so, on purpose. With new names, macOS would ask for every permission again, and settings, the learned voice and changed hooks would be lost:
the id `local.claude-voice`, the program `ClaudeVoice` in the app, the folder `~/Library/Application Support/Claude Voice`, the certificate "Claude Voice Local Signing", `CLAUDE_VOICE` in hooks and in
`install.sh`, and an existing work folder `~/Claude Voice`. `Moving` and `install.sh` replace the old app.

## Signing and learned voices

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
| `Reach` | Going to the desktop of an app, and the browser with its extension |
| `Ways` | The shortest way that worked in each app, told to Claude from the start |
| `Command`, `Words` and its languages, `Sounds`, `Listener` | What counts as dismiss or stop, and as yes or no, in one language and in other letters |
| `Relay` | What the app has to say, in Claude's own voice |
| **Claude Code** | |
| `Session`, `Briefing` | One Claude in a hidden terminal, and what it has to know about being an app |
| `Terminal`, `Grid`, `Steady`, `Transcript`, `ClaudeFolder` | Typing there, reading its screen, and what is said |
| `Notifiers` | Keeps the pings of other tools out of this app, and gives them back |
| `Permissions`, `Step`, `HookServer`, `Access` | Many questions become one, and the two switches for more access |
| `Lock`, `LockedSwitch` | Whether the Mac is locked, and Claude Code's own switch for that |
| `Hands`, `hands/` | The tool with which Claude uses apps without asking, a small program of its own. `hands/test.sh` tests it with a pretended Mac |
| **Sound** | |
| `Microphone`, `WakeNet`, `Gain` | Hears the name |
| `Ear`, `EarOver`, `Under`, `Checker` | Look again, and better, before the name counts: a sigh is not one. `EarOver` while Claude talks, `Under` while music plays |
| `EchoRemover`, `EchoFilter`, `Spectrum` | Take Claude's own voice, or music, out of the sound, so that your name for it is not buried |
| `Recorder`, `Variations`, `Learner`, `Trainer`, `Teacher` | Learn a voice: ten recordings, many variations of them, and a few seconds of training |
| `Playback`, `OtherApps`, `Speaker` | What else plays or records, and on which kind of speaker |
| `Silencer`, `Chime` | Quiet without hanging up, and the sound |
| `Dictation`, `Captions`, `Overheard` | Write down speech: your yes or no, its words while it talks, and short commands the call got wrong |
| **What you see** | |
| `Popup`, `Pill`, `Wave`, `Burst`, `Hover` | The pop-up. The burst is also in the menu bar |
| `Logo` | The armchair: the logo of the app, in the setup, the icon and the documentation |
| `DoubleTap` | Two taps of Command, Option or Control as a shortcut |
| `MenuBar`, `ClaudeWindow`, `HotKeys`, `Shortcut`, `Login`, `Settings` | The menu, Claude's screen, keys and settings |
| `window/AppWindow`, `Model`, `Controls` | The one window, what it shows and changes, and its buttons and switches |
| `window/SetupView`, `ChoicesView`, `Checks` | The setup, page by page |
| `window/Welcome`, `Film`, `RequestView` | Its first page: the room, the move in to the computer, and six requests |
| `window/LearnView`, `BigBurst` | Saying the name ten times, and the large burst that listens |
| `window/SettingsView`, `PauseCard`, `Removal` | The settings, and removing it all |
| `Tidy` | When to sum up a long conversation, so that answers come sooner |
| `ScreenQuestion` | Reads the questions that only stand on Claude's screen, so that a yes answers them |
| `window/MacAccess` | What macOS wants allowed once, on one page |
| `Pause` | How long it hears nothing, up to a day |
| `Option` | The same settings for Claude: `ClaudeVoice --settings` |
| `SystemQuestion` | Notices when macOS itself asks something |
| `Moving` | The app puts itself into the applications, and takes the place of the one with the old name |
| `Power` | On battery the Mac may sleep |
| `Report`, `Updates`, `Main` | What a report shows, a look for new versions, and where it starts |
