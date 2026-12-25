# Guide

## When it listens

There is one rule: **it listens for 4 seconds after its name, and after its answer. Any other time, say "Claude", also to
interrupt it.** Once you talk, take the time you need. It goes on listening as long as no pause is longer than 4 seconds.

| Moment | Does it listen? |
|---|---|
| You say "Claude", or use the shortcut | Not yet. The dots fill up while the call starts, about 3 seconds. With a call open there is no wait |
| You hear the sound, and see "Go ahead" | Yes |
| It works | Only to its name. "I'll take care of that" does not count as an answer |
| It talks | Only to its name |
| It has answered | Yes, for 4 seconds. The small pop-up means that you can go on, but need not |
| Nothing happens for two minutes | The call ends by itself. Its name starts a new one |

The edge of the pop-up is orange exactly while it hears you, and drains while you say nothing. The wave is your voice, as loud
as the microphone hears it. A click on the pop-up is the same as saying its name. Hovering shows the whole text.

## Push to talk

For loud places. Choose it in the settings under Listening, "How you talk", or say "use push to talk".

| | Hands free, the usual | Push to talk |
|---|---|---|
| Start talking | Say its name, or press the key | Hold the key |
| Send | It notices when you stop | Let go of the key |
| Interrupt it | Say its name, or press the key | Hold the key |
| After its answer | Listens 4 more seconds | Does not listen. Hold the key again |
| "Claude" said in the room | Wakes it | Nothing |

- It is the key for talking, `Control-Option-C` unless you changed it. **Holding it also works in hands free**, for that one time. Less than 0.7
  seconds is a short press, and works as always.
- The first time, keep holding until the pop-up says "Listening". That takes about 3 seconds, and with a call open there is no wait. If you let go
  before, it closes and says so.
- A permission is still answered with a plain yes or no, without the key.
- A click on the pop-up or on the burst in the menu bar still opens its ears for 4 seconds.
- The microphone of the app is off while no call is open, except for your yes or no.

## Dismiss and Stop

| | Say, and nothing else | Key | Click |
|---|---|---|---|
| **Dismiss**: quiet, please. Work goes on, and you still hear the result | "cancel", "never mind", "quiet", "shut up" | `Escape` | Dismiss |
| **Stop**: ends everything, also work in the background | "stop", "stop everything" | `Control-C` | Stop |

The keys only work while there is something to end. In a terminal, `Control-C` stays what it is there. While it works or talks,
say its name first.

## Permissions

It asks once for everything that waits. Say yes or no, or use the buttons. Any "no" in your answer counts as a no.

How much it asks is up to you. Choose it in the settings, under Claude, or say it: "never ask me for permission again".

| | When it asks | What your yes covers |
|---|---|---|
| **Never**, the usual | Never. You say yes to that once, and it also answers the warning of Claude Code | |
| **If risky** | Only when Claude finds it risky | More of the same, until that job is done: the same program, the same tool, or other files |
| **Always** | Before every change | Only that. Not asked again: exactly the same, commands that only look, and files in the same folder |

- With the last two, deleting, paying, pushing and publishing are asked every time, and so are files that decide what other programs do.
- While the Mac is locked, a yes may not count, because anybody could say it. Then Claude tells you what it needs, and goes on once you unlock it.
  That is only so if you turned "Work while the Mac is locked" off. It is on from the beginning, and then you can answer as always.
- Claude Code asks for each app it wants to control, also with "Never", as far as is known. You answer that with a yes or no too. It then
  counts for up to 24 hours. It remembers which apps you allowed, and asks for all of them together the next time, so one yes a day is enough. The few other questions on its own screen need a click: the window opens and closes by itself.
- Under **Settings, General, Mac permissions** you can allow the big ones once: all your files, clicking, and seeing the screen. Then macOS
  asks much less.
- macOS asks some things itself, for example whether an app may see your contacts. Claude tells you what it asks. No app may
  answer that for you.

## What else can happen

| Situation | What it does |
|---|---|
| A meeting, a recording or dictation starts | It lets go of the microphone, and comes back afterwards. Work goes on, and you still hear the result |
| It is night, and nobody used the Mac for ten minutes | The sound is much softer |
| Music or a video plays | It is silent while one of you talks, and goes on right after |
| You talked a lot with Claude | After a quiet minute it sums up the conversation, because a long one makes the first answer after a break slow. Details can get lost |
| Its name is said in a video | It ignores that |
| You talk before the sound | The pop-up says "Wait for the sound" |
| The microphone gives no sound, for example with the lid closed | It says so once |
| There is something to tell you, but no call | It starts one, and Claude tells you |
| Claude's voice says nothing for 30 seconds, or cannot | The Mac's own voice says it. That is only the backup |
| Another tool pings when Claude Code is done | It stays quiet here, and goes on everywhere else. The app puts a condition in front of that hook in Claude Code's settings, only when the hook does nothing but ping. Removing the app in its settings or with `install.sh --remove` takes it out. Left behind, it changes nothing |
| Sighs, snoring, coughs or doors | A second, better detector looks again before anything happens |
| Your Mac is locked | It works as always, unless you turned that off. Then it talks, but starts no work by voice |

## The menu

Click the burst in the menu bar to talk. Right-click it for the menu:

- **Settings:** a window with all of them
- **Pause for an hour:** it hears nothing, not even its name. In the settings, you can also choose 4 hours, a day, or a time like 8:00
- **Show Claude's screen:** the hidden Claude Code window, to see what it does
- **Start at login**
- **Full access, never ask:** no more questions before it changes, deletes or sends something
- **Work while the Mac is locked**

"Full access" is the same as "Never" for permissions. It is on unless you chose something else in the setup. The other two are on from the beginning. While the Mac is
locked, anyone near it can then give Claude work, so turn that off if others are around.

## Settings

All of them are in the settings window. You can also ask Claude: "listen for six seconds". It changes one only when you clearly ask
for that. If you just complain, it asks first. What gives it more freedom, such as "never ask me" or "work while the Mac is locked", needs your spoken yes.

They are kept in `~/Library/Application Support/Claude Voice/settings.json`. The ones you may want to write by hand:

| Name | Meaning | Without it |
|---|---|---|
| `folder` | Where Claude works. Claude Code has to trust it, and does not remember that for your home folder | your home folder. The installer sets `~/Claude Voice` |
| `model`, `effort` | Which Claude, and how long it thinks | `sonnet`, `low` |
| `permissions` | How much it asks: `auto`, `manual`, or `bypassPermissions` for never | `bypassPermissions` |
| `while_locked` | `true`: also works while the Mac is locked | `true` |
| `wake` | `claude` or `hey-claude`. The longer one is learned first: choose it in the settings, and say it ten times | `claude` |
| `language` | The one language you and Claude speak: `en` or `fr` | `en` |
| `quiet_others` | Hooks of other tools that ping when Claude Code is done stay quiet in this app | `true` |
| `talk_mode` | `hands_free` or `push_to_talk` | `hands_free` |
| `wakes_easily` | How easily its name wakes it, from `0` to `1` | `0.5` |
| `listen_seconds` | Seconds it listens after its name and its answer. `0`: always say the name | `4` |
| `shortcuts` | `talk`, `dismiss` and `stop`, such as `{"talk": "f6", "stop": "off"}` | `control+option+c`, `escape`, `control+c` |

What Claude itself needs to know (`folder`, `model`, `effort`, `permissions`, `while_locked`, `language`, `wake`, `talk_mode`, `quiet_others`) counts after a restart, the
rest right away. In the window and by voice, the app does that restart for you. A shortcut needs control, option or
command, except escape and the F keys. Or tap Command, Option or Control twice: `double command`. The second tap can be held to talk.
macOS can use the same for itself: Command twice for Siri, Control twice for dictation. Turn that off in System Settings first, or both come.
