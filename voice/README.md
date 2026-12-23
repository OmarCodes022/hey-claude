# Claude Voice

Claude, hands-free. Say "Claude" and talk. This small app starts Claude's own voice call, and decides when it listens.
Everything else is Claude: it talks, thinks, and works with your accounts, apps, files, browser and sessions.

## How it feels

| Moment | Does it listen? |
|---|---|
| You say "Claude", or press its shortcut | Not yet. The dots fill up while the call starts, about 3 seconds. With a call open there is no wait |
| You hear the sound, and it says "Go ahead" | Yes |
| It talks | No. Say "Claude" to interrupt. It listens for 4 seconds after, with a small pop-up, because you need not say anything |
| It works | No, only to its name. "I'll take care of that" does not count as an answer |
| It is done | It speaks up by itself, so the same |
| It needs a permission | Claude asks once, for everything that waits. Say yes or no, or use the buttons |
| Claude cannot tell you something, because the call ended before the work did | The Mac's own voice does. Never while Claude can |
| Your Mac is locked | Claude Code does not start work by voice then, and says so |
| Nothing happens for two minutes | The call ends by itself |
| Another app records, such as a meeting | It lets go of the microphone at once |
| The microphone is dead, such as with the lid closed | It tells you once, and the burst in the menu bar fades |

There are two ways out. They count only when they are all you say:

| | Say | Press | Click |
|---|---|---|---|
| **Dismiss**: ends the talking or listening. Work goes on | "cancel", "never mind", "quiet", "shut up" | Its shortcut | Dismiss |
| **Stop**: ends everything, background work too | "stop", "stop everything" | Its shortcut | Stop |

There is one rule: **it listens for 4 seconds after its name, and after its answer. Any other time, say "Claude", also to interrupt it.** The edge of the pop-up is
orange exactly while it hears you, and drains while you say nothing: that is the time you have left to start. The wave is your
voice, as loud as the microphone hears it. While it talks you see its words. Hovering shows all of them. A click on the pop-up is the same as saying "Claude".

## Run

    ./build.sh && open "../build/new/Claude Voice.app"
    tests/run.sh

Needs macOS 26, Apple's command line tools, and Claude Code with a Claude login.

Settings are in `~/Library/Application Support/Claude Voice/settings.json`:

| Name | Meaning | Without it |
|---|---|---|
| `folder` | Where Claude works. Claude Code has to trust it | your home folder |
| `model`, `effort` | Which Claude, and how long it thinks | `sonnet`, `low` |
| `permissions` | How much Claude asks: `auto`, `manual`, or `bypassPermissions` for never | `auto` |
| `while_locked` | `true`: also takes spoken requests while the Mac is locked | `false` |
| `wake` | `claude` or `hey-claude` | `claude` |
| `listen_seconds` | Seconds it listens after its name, and after it said something. `0`: always say the name | `4` |
| `shortcuts` | `talk`, `dismiss` and `stop`, such as `{"talk": "f6", "stop": "off"}` | `control+option+c`, `escape`, `control+c` |

"Start at login" is a switch in the menu, with a right-click on the burst. `permissions` and `while_locked` are there too: "Full access, never ask" and "Work while the Mac is locked". Both are off until you turn them on.

A change of `shortcuts` or `listen_seconds` works right away, the others after a restart. A shortcut needs control, option or
command, except escape and the F keys. Control with a letter is left to terminals while one is in front.

The trained sound of the name is `claude.bin` in the same folder. `claude-over.bin` is trained on the name under Claude's own voice,
and only used while it talks. Without it, you have to be louder than Claude to interrupt it.

## Parts

| File | Does |
|---|---|
| `Job` | What you still wait for, from asking to its answer. One calm screen until then |
| `Flow` | Decides when the ears are open. Every situation is tested in `tests/` |
| `Controller` | Joins the parts |
| `Session`, `Terminal`, `Grid`, `Steady`, `Transcript` | An ordinary Claude in a hidden terminal: typing, and reading its screen and what is said |
| `Microphone`, `WakeNet`, `Playback` | Hears the name, on this Mac only, and ignores it in videos |
| `Listener` | Hears your yes or no: any "no" wins, and one from a video does not count. Speaks with the Mac's voice when there is no call that could. Also on this Mac only |
| `Captions`, `Dictation` | Its words while it talks, when their text is not there yet. Written down on this Mac |
| `Command`, `Silencer` | What counts as dismiss or stop, and silence without hanging up |
| `Briefing` | Tells Claude what it is: the session by its instructions, its voice by a message in the chat |
| `Login` | The switch to start with the Mac |
| `Access` | The two switches for how much Claude may do without you |
| `Permissions`, `HookServer` | Turns many permission questions into one |
| `Speaker` | Whether the speaker in use plays late. It never changes the speaker |
| `Popup`, `Pill`, `Wave`, `Burst`, `MenuBar`, `ClaudeWindow`, `HotKeys`, `Chime` | What you see and press |

## Good to know

- The call sends your voice to Anthropic, but only while its ears are open. Hearing the name never leaves the Mac.
- Claude refuses new work by voice while the Mac is locked. That is its own protection.
- Its card for controlling a new Mac app has to be answered on the screen. The window then opens by itself.
