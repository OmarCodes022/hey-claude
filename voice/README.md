# Working on it

The map of the code. What the app does is in [the guide](../docs/guide.md), and the ideas behind it in [how it works](../docs/how-it-works.md).

| | |
|---|---|
| `./build.sh` | Builds `../build/new/Hey Claude.app`. Another folder: `./build.sh <folder>` |
| `tests/run.sh` | All tests, about a minute. They make no sound, show nothing and need no Claude |
| `./image.sh` | Builds `../build/Hey Claude.dmg`, to install by dragging |
| `../install.sh` | Builds, installs and updates, also from the old name |
| `../docs/install.sh` | The one line for everybody: installs the finished app of the newest release |

Needs macOS 26, Apple's command line tools, and no other packages. Only one copy of the app can run, so quit yours before you open a new build.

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

The app is in `app/`, one folder for each part. Its tool for other apps is a small program of its own, in `hands/`, and also a project of its own, Mitten.

| Folder in `app/` | What it does | In it |
|---|---|---|
| `start/` | Starting, moving into the applications, updates, settings | `Settings`, and `Option`: the same settings for Claude, `ClaudeVoice --settings`. `Moving` takes the place of the app with the old name |
| `deciding/` | **The middle of it all** | `Controller` and its extensions join the parts. `Flow` says when the ears are open, and every situation is tested. `Job` is what you still wait for, `Relay` what the app has to say in Claude's own voice, `Tidy` when a long conversation is summed up |
| `claude/` | One Claude Code in a hidden terminal | `Session` runs it, `Briefing` is what it has to know, `Terminal`, `Grid` and `Steady` read its screen, `Transcript` what is said. `Hands`, `Ways`, `Used` and `Reach`: how it gets to the apps. `Notifiers` keeps the pings of other tools out |
| `permissions/` | Many questions become one | `Permissions`, `Step`, `HookServer`, `Access`. `ScreenQuestion` reads the questions on Claude's screen, `SystemQuestion` notices those of macOS. `Lock` and `LockedSwitch` for a locked Mac |
| `listening/` | Hears the name | `Microphone`, `WakeNet`, `Gain`. `Ear`, `EarOver`, `Under` and `Checker` look again before it counts: a sigh is not one. `EchoRemover`, `EchoFilter` and `Spectrum` take Claude's voice or music out |
| `teaching/` | Learns a voice | `Recorder` for ten recordings, `Variations` of them, and a few seconds of training: `Learner`, `Trainer`, `Teacher` |
| `words/` | What you said | `Command`, `Words` and its languages, `Sounds`, `Listener`: dismiss, stop, yes and no. `Dictation`, `Captions` and `Overheard` write speech down |
| `sound/` | What else plays | `Playback`, `OtherApps`, `Speaker`, `Silencer`, and the `Chime` |
| `popup/` | What you see | `Popup`, `Pill`, `Wave`, `Burst`, `MenuBar`, and the armchair: `Logo` |
| `keys/` | Shortcuts | `HotKeys`, `Shortcut`, `DoubleTap`, and `TalkKey` for a held key |
| `window/` | The setup and the settings | `AppWindow`, `Model`, `Controls`. `SetupView` page by page, with `Welcome`, `Film` and `RequestView` as the first one, and `LearnView` for the name. `SettingsView`, `MacAccess`, `Removal` |

| Next to it | |
|---|---|
| `hands/` | `core/` is the logic and knows no Mac, `mac/` is the real one, `tests/` a pretended one. `hands/test.sh` runs them |
| `learning/` | The networks for the name, and the sounds they were trained with |
| `tests/` | The tests of the app |
