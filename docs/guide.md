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

## Dismiss and Stop

| | Say, and nothing else | Key | Click |
|---|---|---|---|
| **Dismiss**: quiet, please. Work goes on, and you still hear the result | "cancel", "never mind", "quiet", "shut up" | `Escape` | Dismiss |
| **Stop**: ends everything, also work in the background | "stop", "stop everything" | `Control-C` | Stop |

The keys only work while there is something to end. In a terminal, `Control-C` stays what it is there. While it works or talks,
say its name first.

## Permissions

It asks once for everything that waits. Say yes or no, or use the buttons. Any "no" in your answer counts as a no.

- A yes also covers more of the same, until that work is done.
- Deleting, paying and pushing code are asked every time.
- Controlling a new Mac app has to be allowed on the screen. The window opens by itself.

## What else can happen

| Situation | What it does |
|---|---|
| A meeting, a recording or dictation starts | It lets go of the microphone, and comes back afterwards |
| Its name is said in a video | It ignores that |
| You talk before the sound | The pop-up says "Wait for the sound" |
| The microphone gives no sound, for example with the lid closed | It says so once |
| The call ended before the work did | The Mac's own voice reads the result |
| Your Mac is locked | It talks, but Claude Code does not start work by voice |

## The menu

Click the burst in the menu bar to talk. Right-click it for the menu:

- **Show Claude's screen:** the hidden Claude Code window, to see what it does
- **Start at login**
- **Full access, never ask:** no more questions before it changes, deletes or sends something
- **Work while the Mac is locked**

The last two are off until you turn them on, and tell you first what that means.

## Settings

In `~/Library/Application Support/Claude Voice/settings.json`:

| Name | Meaning | Without it |
|---|---|---|
| `folder` | Where Claude works. Claude Code has to trust it, and does not remember that for your home folder | your home folder. The installer sets `~/Claude Voice` |
| `model`, `effort` | Which Claude, and how long it thinks | `sonnet`, `low` |
| `permissions` | How much it asks: `auto`, `manual`, or `bypassPermissions` for never | `auto` |
| `while_locked` | `true`: also works while the Mac is locked | `false` |
| `wake` | `claude` or `hey-claude` | `claude` |
| `listen_seconds` | Seconds it listens after its name and its answer. `0`: always say the name | `4` |
| `shortcuts` | `talk`, `dismiss` and `stop`, such as `{"talk": "f6", "stop": "off"}` | `control+option+c`, `escape`, `control+c` |

A change of `shortcuts` or `listen_seconds` works right away, the others after a restart. A shortcut needs control, option or
command, except escape and the F keys.
