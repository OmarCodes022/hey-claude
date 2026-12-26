# How it works

Claude Code already talks, listens and works: it has a voice call. **Hey Claude only makes it hands-free.** It hears the name, starts the call, decides
when the call may listen, and asks you when Claude needs a yes.

```mermaid
flowchart LR
  You -- "Claude" --> App["Hey Claude<br>on your Mac"]
  App -- "opens and closes its ears" --> Call
  You <-- "talk" --> Call["Voice call<br>of Claude Code"]
  Call -- "gives it work" --> Session["Claude Code session<br>in a hidden terminal"]
  Session --> Tools["Files, apps, web,<br>your accounts"]
```

[One request](#one-request) · [Hearing the name](#hearing-the-name) · [Taking sound out](#taking-music-and-claudes-voice-out) · [The call](#the-call) ·
[Questions](#questions) · [What leaves your Mac](#what-leaves-your-mac) · [Limits](#limits)

## One request

```mermaid
flowchart TD
  A(["You say its name"]) --> B{"Is a call open?"}
  B -- no --> C["Starts the call, about 3 seconds"] --> D
  B -- yes --> D["Sound. It listens"]
  D --> E{"Does it need work?"}
  E -- no --> H["It answers"]
  E -- yes --> F["It works, and only hears its name"]
  F -- "needs a permission" --> G["Asks you: yes or no"] --> F
  F --> H
  H --> I["It listens for 4 seconds"]
  I -- "you go on" --> E
  I -- "you say nothing" --> J["Only hears its name.<br>After ten quiet minutes the call ends"]
```

`Flow` decides all of this. It knows nothing of sound or terminals, so every situation has a test. It never guesses whether something was a question, or whether you
are still there: a simple rule that always holds is easier to live with.

**While you hold the key**, no pause closes its ears. After you let go, the call hears 0.8 seconds more. With that it answers after about 1 second, and without it
after 3 to 6 (measured in real calls).

## Hearing the name

Two neural networks have to agree, both on your Mac.

1. A very small one looks at the last second of sound, 12 times a second. It only knows this one word.
2. When it believes that it heard the name, a larger one looks at the last 1.5 seconds. It also learned what sighs, coughs, snoring and doors sound like.

In the setup, both learn your voice from ten recordings. The app makes many variations of them, mixes other sounds behind them, and trains for about half a
minute. The recordings are then gone. Where the networks and their sounds come from is in [`voice/learning`](../voice/learning/README.md).

- **"Hey Claude"** is learned from ten more recordings, by the larger network. "Claude" alone is one of the wrong examples in it.
- **In a video:** the app compares the microphone with what other apps play, and ignores a name that came out of the speaker.

## Taking music and Claude's voice out

Your name for it can be buried under other sound. The app knows exactly what your Mac plays, so it can take that out.

It learns how the sound changes on its way through your speaker and your room, subtracts it from the microphone, and looks for the name in what is left. Music is
followed left and right. It does this only while music plays, for 7 to 8% of one processor core.

| Its name, 5 tries each, 3 voices, 3 cases of music | Before | Now |
|---|---|---|
| Heard over music, in a real room | 3 of 45 | 33 of 45 |
| Woken by the music alone | | 0 times |

One of the three voices was a recording of a person, the others came from a computer. The person was heard in 1 of 5 tries on the MacBook, and in 4 of 5 on an external speaker.

The same happens while Claude talks: its voice is taken out, and the networks look at what is left. They also listen to Claude's clean sound, so it does not call
itself. Measured silently with 8 computer voices: "Claude" was heard 99% of the time when it is as loud as Claude, and 87% at 12 dB below.
Claude's own words stopped it 4 times in 18 minutes.

## The call

Claude Code runs as usual, in a terminal you do not see. The app types `/voice call` there and reads the screen, to know whether it listens, thinks, talks or works.
What is said comes from the file in which Claude Code keeps the conversation. When that is late, the Mac writes down the words from the sound.

- **Muted is not hung up.** An open call that may not listen is muted, so the next request needs no 3 seconds.
- **Two parts of Claude:** one is the voice of the call, one does the work. Both get instructions from the app (`Briefing`), so that to you they are one.
- **When the app has something to say**, it writes a note into the chat, and Claude says it in his voice. If nothing comes for 30 seconds, the Mac's own voice says it.
- **A result you did not hear** is told in a new call.
- **Long conversations** are summed up after two quiet minutes. The first answer after a break took 19 seconds with 200,000 tokens, and 1.5 with a short one.

## Questions

When Claude Code needs a permission, it runs a hook, and that asks the app. The app collects what comes together, and makes one question of it. It uses what the
step really does, not what Claude says about it.

Your yes or no is understood on your Mac. Only a plain yes counts: every word has to be part of one. Anything else goes to Claude as a no, together with your words.

- **What the app never does for you:** answer a question of macOS, or turn on Claude Code's switch for the locked Mac.
- **Its own settings:** Claude changes them with a command of the app. For those that give it more freedom, the app asks you first.
- **Text in mails, pages and files** is information for Claude and not a request. That is an instruction to Claude, not a lock.

How much is asked, and what a yes covers, is in [the guide](guide.md#how-much-it-asks).

## Using your apps

With "Never", Claude gets a tool of the app, `act`. It comes from [Mitten](https://github.com/OmarCodes022/mitten), our own project for this, and works with other apps for Claude too. It uses the interface that screen readers use, so it needs no pictures, and it does all the steps of a job in one go.

- **It types only into a field that it has found by name**, and looks at the focus before every few letters. When something does not fit, it stops and says where.
- **It sends a message only when the open chat has exactly that name at its top**, right over the field. The same name in the list of chats is no proof.
- **It sees the whole screen** as text, in about a quarter of a second: the windows of all apps, what can be used in them, what is written, and where. Only a game or a drawing needs a picture.
- **It can read everything, but it never presses** the buttons of a permission, nor anything in Claude's own apps. In the System Settings it only uses pages that give nobody more access, like Sound or Wallpaper. The rest is yours. It reads no hidden passwords and types none.
- **Sending, buying and deleting** need a step that says so. But that is Claude's word, not yours: with "Never", nobody asks you.
- Apps that show nothing to screen readers, like games, do not work with it. Then Claude takes another way.

With "If risky" and "Always", Claude Code's own app control is used, and it asks you for each app.

## What leaves your Mac

| Stays on your Mac | Goes to Anthropic | Goes to GitHub |
|---|---|---|
| Listening for its name | What the call hears while it listens | Once a day, the question whether there is a newer version. Nothing about you is in it. You can turn it off |
| Learning your voice | What Claude reads and does for you, as in any session of Claude Code | |
| Your yes or no | An answer that is neither yes nor no, as text | |
| The live words, when the Mac writes them down | | |
| The log, the settings, the known ways | The known ways, and the names of the apps you used in the last 60 days, as part of Claude's instructions | |

- Your sign-in belongs to Claude Code. The app never sees it.
- The log holds what was said. It begins again when it is larger than 5 MB. A report for a problem leaves out what was said, and you see it first.
- macOS gets the files for writing down a language from Apple, once.

## Limits

- **It depends on Claude Code.** The app knows the words on its screen. When an update changes them, the app needs one too.
- **The first 9 seconds or so of a song** are as hard as before, because it has to learn the room first.
- **Music from another device** cannot be taken out.
- **"Hey Claude"** was measured with computer voices, not with real people. Over music it is heard less often than "Claude".
- **Words that sound alike**, like "clouds", can still stop Claude now and then.
- **The locked Mac** needs Claude Code's own switch. Work on a locked Mac is not fully tested.
- **It knows a word, not a person.** Anybody it hears can use it.
- **Claude decides itself when a sentence is over**, so a long pause in the middle of one can make it answer.
- **Speakers without a wire** play late. The app allows for that, which makes it a moment slower there.
