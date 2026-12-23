# Working on it

    ./build.sh && open "../build/new/Claude Voice.app"
    tests/run.sh

Needs macOS 26, Apple's command line tools, and no other packages. The tests make no sound and need no Claude.

`build.sh` signs with a certificate named "Claude Voice Local Signing" if you have one, so that macOS remembers its permissions
after a new build. `../install.sh` makes one. Without it, macOS asks again.

The trained sounds are not here. They belong in `~/Library/Application Support/Claude Voice/`: `claude.bin` for the name, and
`claude-over.bin` for the name while Claude talks. Without the second, you have to be louder than Claude to interrupt it.

## Files

| File | Does |
|---|---|
| **Deciding** | |
| `Controller` and its extensions | Joins the parts |
| `Flow` | When the ears are open. Every situation is tested |
| `Job` | What you still wait for, from asking to its answer |
| `Command`, `Listener` | What counts as dismiss or stop, and as yes or no |
| **Claude Code** | |
| `Session`, `Briefing` | One Claude in a hidden terminal, and what it has to know about being an app |
| `Terminal`, `Grid`, `Steady`, `Transcript` | Typing there, reading its screen, and what is said |
| `Permissions`, `HookServer`, `Access` | Many questions become one, and the two switches for more access |
| **Sound** | |
| `Microphone`, `WakeNet`, `Gain` | Hears the name |
| `Playback`, `OtherApps`, `Speaker` | What else plays or records, and on which kind of speaker |
| `Silencer`, `Chime` | Quiet without hanging up, and the sound |
| `Dictation`, `Captions` | Writes down speech: your yes or no, and its words while it talks |
| **What you see** | |
| `Popup`, `Pill`, `Wave`, `Burst`, `Hover` | The pop-up |
| `MenuBar`, `ClaudeWindow`, `HotKeys`, `Shortcut`, `Login`, `Settings` | The menu, Claude's screen, keys and settings |
