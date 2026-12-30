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
[Questions](#questions) · [What leaves your Mac](#what-leaves-your-mac) · [Good to know](#good-to-know)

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

`Flow` decides all of this. It knows nothing of sound or terminals, so it is tested without them. It does not guess whether something was a question, or whether you
are still there: a simple rule is easier to live with.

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

In a real room, over music, its name was heard eleven times as often with this as without it, and the music alone never woke it.

The same happens while Claude talks: its voice is taken out, and the networks look at what is left. They also listen to Claude's clean sound, so that it does not call
itself. With 8 computer voices as loud as Claude, its name was heard 99% of the time.

## The call

Claude Code runs as usual, in a terminal you do not see. The app types `/voice call` there and reads the screen, to know whether it listens, thinks, talks or works.
What is said comes from the file in which Claude Code keeps the conversation. When that is late, the Mac writes down the words from the sound.

- **Muted is not hung up.** An open call that may not listen is muted in Claude Code, so the next request needs no 3 seconds.
- **Two parts of Claude:** one is the voice of the call, one does the work. Both get instructions from the app (`Briefing`), so that to you they are one.
- **When the app has something to say**, it writes a note into the chat, and Claude says it in his voice. If nothing comes for 30 seconds, the Mac's own voice says it.
- **A result you did not hear** is told in a new call.
- **The simplest things need not wait for Claude's thinking,** if you turn on "Do simple things at once". When the call hands over a sentence like "stop the music", "volume 40" or "open Notes", a hook asks the app
  first. It does it at once, looks whether it came true, and Claude only learns that it is done. Only "next song" cannot be looked at: it is sent to whatever plays.
  Every word of the sentence has to fit. Anything else, and anything that did not work, is for Claude as always.
- **Long conversations** are summed up after two quiet minutes. That keeps the first answer after a break quick: about 1.5 seconds.

## Questions

When Claude Code needs a permission, it runs a hook, and that asks the app. The app collects what comes together, and makes one question of it. It uses what the
step really does, not what Claude says about it.

Your yes or no is understood on your Mac. Only a plain yes counts: every word has to be part of one, and a no in the same breath wins. It counts one to two seconds after you have said it. In the first 15 seconds of a question from Claude, other words go to him as a no, together with what you said.

- **What the app never does for you:** answer a question of macOS, or turn on Claude Code's switch for the locked Mac.
- **Its own settings:** Claude changes them with a command of the app. For how much it asks, work on the locked Mac, and showing it in the Claude app, the app asks you first.
- **Text in mails, pages and files** is information for Claude and not a request. That is an instruction to Claude, not a lock.

How much is asked, and what a yes covers, is in [the guide](guide.md#how-much-it-asks).

## Using your apps

With "Never", Claude gets a tool of the app, `act`. It comes from [Mitten](https://github.com/OmarCodes022/mitten), our own project for this, and works with other apps for Claude too. It uses the interface that screen readers use, so it needs no pictures, and it does all the steps of a job in one go.

- **It types only into a field that it has found by name**, and looks at the focus before every few letters. When something does not fit, it stops and says where.
- **It sends a message only when the open chat has exactly that name at its top**, right over the field. The same name in the list of chats is no proof.
- **It sees the whole screen** as text, in about a quarter of a second: the windows of all apps, what can be used in them, what is written, and where. When it looks at one app that tells nothing, like a game, it takes a picture of that window and reads the words in it on your Mac. That needs the switch for seeing the screen.
- **It can read everything, but it never presses** a button like "Allow" in a question for a permission, nor what decides in Claude's own apps how much Claude may do. In the System Settings it only uses pages that give nobody more access, like Sound or Wi-Fi. The rest is yours. It knows these places by their names, in several languages. It reads no hidden passwords and types none.
- **Passwords come from your password app.** Claude opens its window for the field, you choose the login and confirm it with your finger. Claude only learns that something was filled in.
- **It can stay in the background,** when you say so. Then the app does not come to the front, and your mouse and keyboard are yours. Keys and clicks with the mouse need the front.
- **It learns what works.** Steps that have worked twice are kept in a file on your Mac, and Claude is told the ones used most. What was typed is left out. The names of what was pressed, and values like a date, are in it. What sends, buys or deletes is never kept.
- **Sending, buying and deleting** need a step that says so. But that is Claude's word, not yours: with "Never", nobody asks you.
- **Fewer questions of macOS.** It asks for each app that a script wants to control. Before Claude runs an AppleScript, the app looks whether that would happen, and sends Claude to `act` first.

With "If risky" and "Always", Claude Code's own app control is used, and it asks you once for each app.

## What leaves your Mac

| Stays on your Mac | Goes to Anthropic | Goes to GitHub |
|---|---|---|
| Listening for its name | What the call hears while it listens: after its name, for 4 seconds after its answers, and while you hold the key. When the app opens a call by itself, like to tell you a result, the microphone is open for a moment, until the app has muted it | Once a day, the question whether there is a newer version. [Nothing about you](#the-look-for-a-new-version) is in it. You can turn it off. And the download of a new version, when you press Update, and a bug report, if you send one |
| Learning your voice | What Claude reads and does for you, as in any session of Claude Code | |
| Your yes or no | An answer that is neither yes nor no, as text | |
| The live words, when the Mac writes them down | For the short name of a job and whether it will take long: what you asked for, and later the end of Claude's own screen | |
| The log, the settings | The picture of a game that Claude works in. As part of Claude's instructions: the known ways, the names of your browser and of the apps you use, and what macOS does not allow | |

- Your sign-in belongs to Claude Code. The app only asks it whether you are signed in, and with which plan.
- While the call is muted, your voice stays on your Mac. Tried in two muted and two open calls of about a minute: Claude Code counted 2 and 3 packets of sound in the muted ones, which
  fits the moment before the app mutes it, and about 3,400 in the open ones. An open call sends all the time, also when nobody talks.
- Your timers are in a file on this Mac, with what each is for, until they have rung. Claude sets them, so he knows of them too.
- The log holds what was said. When the app starts and it is larger than 5 MB, it begins again. A report for a problem leaves out what was said, and you see it first.
- macOS gets the files for writing down a language from Apple, once.

### The look for a new version

Once a day the app fetches one small file from GitHub, `newest.json`, to learn whether there is a newer version. When it has to look again on the same day, it asks
GitHub's list of releases instead.

GitHub counts how often each file of a release is fetched: this one, and the app itself when you install or update it. We see those numbers and nothing else, so we
know about how many apps are in use, and not whose. The request is the same from every Mac: it says nothing of your name, your language, your macOS or the
version you have, and the app keeps no cookies. GitHub sees the internet address it comes from, as every website does. We do not. On your Mac the app remembers the date, and what you answered to the notice of an update.

Turn off "Tell me about updates" in the settings, under General, and the file is not fetched any more.

## Good to know

- **It works with Claude Code's own screen.** When an update of Claude Code changes that screen, the app gets an update too.
- **At the start of a song,** give it about 9 seconds to learn how the room sounds. Then it hears its name through the music.
- **Music from another device?** Hold the key and talk. The app takes out what your Mac plays itself.
- **Do you often say words like "clouds"?** Make it wake up less easily, or choose "Hey Claude".
- **The locked Mac** needs Claude Code's own switch as well.
- **It knows a word, not a person.** Anybody it hears can use it.
- **Do you like long pauses?** Hold the key: then nothing is sent before you let go.
- **Speakers without a wire** play late. The app allows for that by itself.
