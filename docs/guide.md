# Guide

How to use Hey Claude. That is the name of the app. What you say to call it is "Claude", unless you [choose the longer name](#claude-or-hey-claude).

[The setup](#the-setup) · [Talking](#talking) · [The pop-up](#the-pop-up) · [Dismiss and Stop](#dismiss-and-stop) · [Timers](#timers-and-reminders) · [Push to talk](#push-to-talk) ·
[How much it asks](#how-much-it-asks) · [Apps and browser](#apps-and-browser) · [The locked Mac](#while-the-mac-is-locked) ·
[Music, meetings and the night](#music-meetings-and-the-night) · [Settings](#settings) · [Shortcuts](#shortcuts) · [The menu](#the-menu) ·
[When something does not work](#when-something-does-not-work) · [Updating](#updating) · [Removing](#removing)

## The setup

It opens by itself the first time, and takes a few minutes. When macOS wants to open the app again in between, it goes on where it was.

| Page | What happens |
|---|---|
| Just talk | What it is |
| Checking your Mac | Looks for Claude Code, your sign-in and the voice call. You choose the language |
| Let Claude work on your Mac | Three switches in System Settings: your apps, all your files, seeing the screen. From here on Claude [does not ask](#how-much-it-asks) before it does something. You can change that in the settings |
| A few things to allow | The microphone, the sound of other apps, and the Claude extension, if your usual browser is one that it exists for. The folder in which Claude works comes by itself: `Hey Claude` in your home folder. Optional: contacts, calendar, photos and more, asked now instead of later. [Your browser and other desktops](#apps-and-browser) are on after this page |
| Say "Claude" | Ten times. It learns your voice on your Mac, in about half a minute. The recordings are not kept. When it is hard to hear you, you can hold a key to talk instead |
| Now for real | One real request |
| It is ready | How to interrupt it and how to stop it. It starts when you log in, which you can turn off in the settings |

"Check everything again" in the settings, under Help, runs it once more.

## Talking

There is one rule: **it listens for 4 seconds after its name, and for 4 seconds after its answer. At any other time, say its name first.**
**Say what you want in one go:** when you pause, it begins to answer. If you like to think while you talk, [hold the key](#push-to-talk). You can change the 4 seconds in the settings.

| Moment | Does it listen? |
|---|---|
| You say "Claude", press the shortcut, or click the pop-up or the burst in the menu bar | After the sound. When no call is open yet, it takes about 3 seconds to start one |
| It works | Only to its name. You can ask for more |
| It talks | Only to its name, which interrupts it |
| It has answered | Yes, for 4 seconds. You can go on, but need not. Not while music plays: say its name then |
| It has done a simple thing, with "Do simple things at once" on | Say its name first. Now and then it still listens for a few seconds: then the edge glows orange. The pop-up shows that it is done |
| Nobody says anything for ten minutes | The call ends. Its name starts a new one |

Claude remembers earlier talks. When they get long, it sums them up in a quiet moment, so that answers stay quick.
"Start fresh" makes it forget them.

### "Claude" or "Hey Claude"

"Claude" is the usual one. "Hey Claude" is safer when people around you talk about Claude: "Claude" alone then does nothing. Choose it in the
settings, under Listening, "Its name". You say it ten times, and "Claude" has to be learned first.

### Languages

English and French, one at a time, for you, for Claude, and for what the app shows: the pop-up, the settings and the setup. The short English commands work in both. Names of macOS itself, like Full Disk Access, are shown in the language of your Mac, and Claude's own screen and the log stay English.

## The pop-up

![Every state of the pop-up](images/every-state.png)

- **The orange edge** is there while it hears you. It gets shorter while you say nothing.
- **The wave** is your voice, as loud as the microphone hears it.
- **While it works,** it says what it is busy with, like "In Notes" or "Reading a page".
- **With the mouse on it** you see the whole text and the keys. A click on it is the same as its name.

Notes appear here too, for example when macOS asks something. "Show" opens Claude's own screen, when that says more.

## Several things at once

Ask for something else while Claude still works: say its name, and ask. Both run, and you hear both answers. You can also ask for several things in one sentence.

- **Each job has its own bubble.** The newest one is in the middle. A long job, or one that you leave for something new, closes to a small bubble, moves to
  the edge of the screen and keeps turning there.
- **Claude judges what is long,** from your words at first, and again after half a minute.
- **Point at a small one** to see what it is, since when it runs, and a Stop. You can drag it to any place along the edge of the screen.
- **When it is done,** it gets a bright ring, comes back to the middle, and Claude tells you the result. If you are talking, it waits.
- Up to three jobs go on this way. "What are you working on?" tells you which.

For the name and the judgement, Claude gets one or more small questions beside your talk, with your request and later the end of its own screen. They go through your own
Claude Code, on your own plan.

## Dismiss, take back and Stop

| | Say, and nothing else | Key | What happens |
|---|---|---|---|
| **Dismiss** | "dismiss", "quiet", "shut up", "that's all" | `Escape` | It is quiet until you call it again. Work goes on, and you still hear its result, a question for a permission, and a timer |
| **Take back** | "never mind", "cancel", "forget it" | | Your newest request is dropped. Older ones go on |
| **Stop** | "stop" | `Control-C` | Ends what it does now, or the one job behind. "Stop everything" ends all |

They only count when they are all you say: "stop the music" goes to Claude. While it works or talks, say its name first. In a terminal,
`Control-C` keeps its own meaning.

## Timers and reminders

"Set a timer for five minutes", "remind me at six to call mum", "what timers do I have", "cancel the pasta timer". Several at once are fine. They ring once: there is no "every day".

- **The app keeps them,** so they ring also when no call is open, and after a restart, as soon as the app is open again. They are kept in a small file on this Mac.
- When the time is up, it rings, the pop-up says what it was for, and Claude tells you. While another app uses the microphone, he waits with that.
- A Mac that sleeps cannot ring. It rings when it wakes, and says that it is late. In the last half hour before a timer the Mac does not fall asleep by
  itself, but closing the lid still sends it to sleep.
- A timer is as loud at night as by day, unless the Mac is muted, and also rings softly when the sound of the app is off.

## Push to talk

For loud places. Choose it in the settings, under Listening, or say "use push to talk".

| | Hands-free, the usual way | Push to talk |
|---|---|---|
| Start | Say its name, or press the key, `Option-C` | Hold the key, `Option-C` |
| Send | It notices when you stop | Let go of the key |
| Interrupt | Its name, or the key | Hold the key |
| After its answer | Listens for 4 seconds | Does not listen |
| Its name in the room | Wakes it | Does nothing |

- **Holding the key also works in hands-free**, for that one time. Less than 0.7 seconds counts as a short press.
- Keep holding until it says "Listening". If you let go before, it tells you.
- You answer permission questions with a plain yes or no, without the key.
- While you use your Mac, a muted call stays open, so that the key works at once. macOS then shows the microphone as in use.

## How much it asks

In the settings, under Claude, "Ask for my permission". Or say it: "never ask me again". When Claude changes it for you, the app asks for your yes first.

| | When Claude asks | What a yes covers |
|---|---|---|
| **Never** | It does not. This is on from the setup | |
| **If risky** | When it thinks that something is risky | More of the same until that job is done: the same program, the same tool, or other files. A yes to deleting, paying, pushing or publishing counts only for that one time |
| **Always** | Before every change | Only that. Not asked twice: exactly the same, commands that only look, and files in the same folder |

**How to answer.** Questions that come together are asked as one. You have a minute to say yes or no. Or use the buttons, or `Control-Option-Y` and
`Control-Option-N`. After that minute, say its name first. A yes counts one to two seconds after you have said it, so a "no" has to come in the same breath: "yes, actually, no" is a no.
Later, say its name, and then "stop". In the first 15 seconds of a question from Claude you can also say something else, like "only the first one". Claude gets your words, and they do not count as a yes.

**Good to know**

- With "If risky", Claude decides what is risky. To be asked before every change, choose "Always".
- The simplest things your Mac can do by itself, at once and without a question: pause, play, the next song, the volume, the sound on and off, and opening an app. This is new and off at
  first. Turn it on in the settings, under Claude, "Do simple things at once". What does not work that way, Claude does, and with "Always" or on a locked Mac he does all of them.
- It learned your voice to hear you better, not to keep others out. Anybody it hears can use it.
- With "If risky" and "Always", Claude Code also asks once for each app that Claude wants to see or click in. The app remembers those apps, and asks for
  all of them together the next time. With "Never", Claude uses [the app's own tool](how-it-works.md#using-your-apps), which asks for nothing.
- macOS asks some things itself. The pop-up shows what it asks, but only you can answer, on the screen.

## Apps and browser

- **Apps on another desktop.** Without this, Claude cannot reach an app while another one is in full screen. It is a setting of macOS, so it
  counts for everything you do.
- **Your browser.** Claude can use pages where you are signed in. In Chrome, Arc, Brave, Edge and Vivaldi it does so with the Claude extension of Anthropic. Safari and others it uses like any other app.
- **Mac permissions**, in the settings under General, shows [what macOS allows](#what-macos-allows).
- **The next three need "Never"** under [how much it asks](#how-much-it-asks), because they belong to the app's own tool.
- **In the background.** Say "do it in the background", and go on working. Claude says so when something needs the app in front.
- **Passwords.** When Claude needs a login, it opens your password app, and you confirm with your finger. It has to be turned on in System Settings, General, AutoFill & Passwords.
- **Quicker the second time.** What worked twice in an app is kept on your Mac. Ask "what ways do you know?", or say "forget the way for Notes".

## What macOS allows

| | Needed? | Without it |
|---|---|---|
| Microphone | Yes | It hears nothing |
| Sound of other apps | Yes | A video or its own voice could call it |
| System & App Protection Override (Accessibility before macOS 27.3) | Yes | Claude cannot use your apps |
| Full Disk Access | Yes | Some files stay closed, and macOS can stop the work with a question |
| Screen & System Audio Recording | Yes | No pictures of the screen, for games and drawings |
| Contacts, calendar, reminders, photos, camera, location, Bluetooth | Optional | Only that one thing |

The setup only ends when the needed ones are on. **To turn one on later:** in the settings, General, Mac permissions. Or just say it: "give yourself access to my files". Claude also asks you when a request needs
one that is off, and tells you what is off when you want to know. It opens the right place, and you turn it on there: macOS lets no app do that by itself.
When the sound of other apps or the use of your apps is turned off later, the app says so.

## While the Mac is locked

"Work while the Mac is locked" is on from the start. Claude Code has a switch of its own for it, "Voice requests while locked", which only you can turn on. The
last page of the setup and the settings open it for you. **Both have to be on.** Anybody near your locked Mac can then give Claude work, without your password.

With ours off, it does not take requests while the Mac is locked, and a yes does not count. If Claude needs one, it tells you, and goes on after you unlock.
The Mac has to be awake for it.

## Music, meetings and the night

| When | What it does |
|---|---|
| The Mac plays music or a video | It hears its name through the sound, once it has listened to it for about 9 seconds. The music is silent while one of you talks |
| Another device plays music | Hold the key and talk. Then it does not have to hear its name |
| Its name comes out of a video | It ignores that. So right after something has begun to play, wait two seconds before you call it |
| Another app uses the microphone, like a meeting, a recording or dictation | It hears only its name then. Call it, and the pop-up says that another app is using the microphone. No call opens, and nothing else you say there counts. Timers and work go on. What is done shows in the pop-up, with a sound, and is told afterwards |
| It is between 23:00 and 7:00, and nobody has used the Mac for ten minutes | The sound it makes is much softer |
| You asked it to watch for something | It speaks when there is news, and stays quiet until then |
| The Mac runs on battery | The Mac may fall asleep as always. On the charger, listening keeps it awake |
| Your Claude plan is used up | The Mac's own voice says so, when you want something |

**Pause** makes it hear nothing at all: for 1 hour, 4 hours, a day, or until a time you choose, in the settings under General. The menu has the hour. By voice:
"pause until eight". Only a click ends it earlier.

## Settings

Right-click the burst in the menu bar. Or say what you want: "listen for six seconds", "turn the sound down". Claude only changes a setting when you
clearly ask for it. If you just complain, it asks first.

The last column is what Claude calls it. Most have the same name in the file.

| Setting | Values | Usual | Name |
|---|---|---|---|
| **General** | | | |
| Start at login | on, off | on after the setup | `start_at_login` |
| Tell me about updates | on, off | on | `tells_updates` |
| Talk, Dismiss, Stop | [a shortcut](#shortcuts), or off | `Option-C`, `Escape`, `Control-C` | `shortcut_talk`, `shortcut_dismiss`, `shortcut_stop` |
| Pause | 1 minute to a day, or until a time | off | `pause` |
| Apps on another desktop | on, off | on | `switch_desktops` |
| Your browser | on, off | on after the setup, if you have one of the browsers | `browser` |
| **Listening** | | | |
| How you talk | Hands-free, Push to talk | Hands-free | `talk_mode` |
| Microphone | any, for the whole Mac | the one your Mac uses | `microphone` |
| Its name | Claude, Hey Claude | Claude | `wake` |
| How easily it wakes up | 0 to 1. Lower it if it wakes up when nobody called | 0.5 | `wakes_easily` |
| Listens for | 0 to 60 seconds. 0: only after its name | 4 | `listen_seconds` |
| **Sound and language** | | | |
| Sound when it listens | off, or how loud from 0 to 1 | 1 | `sound` |
| Language | English, French | the one of your Mac if it is there, else English. The screen changes at once | `language` |
| **Pop-up** | | | |
| Place | bottom, top | bottom | `popup_at_top` |
| Screen | one of yours, or where the mouse is | where the mouse is | `popup_screen` |
| Live words, while Claude talks | on, off | on | `live_words` |
| **Claude** | | | |
| Ask for my permission | Never, If risky, Always | [Never](#how-much-it-asks) | `permissions`: `never`, `auto`, `manual` |
| Your usual apps | up to 12 that are asked for together | none | `apps` |
| Work while the Mac is locked | on, off | on | `while_locked` |
| Which Claude | Sonnet, Opus, Haiku | Sonnet | `model` |
| How long it thinks | Short, Medium, Long | Short | `effort`: `low`, `medium`, `high` |
| Works in | a folder that Claude Code trusts | `Hey Claude` in your home folder | `folder` |
| Keep other pings quiet | on, off | on | `quiet_others` |
| Show in the Claude app | on, off. Whoever is signed in there with your account can follow and steer it | off | `show_in_app` |
| Do simple things at once | on, off. Off with "Always" | off | `acts_itself` |
| Start fresh | forgets all earlier talks | | `start_fresh` |

- Giving Claude more freedom, with `permissions`, `while_locked` or `show_in_app`, needs your own yes.
- **Keep other pings quiet:** some people have a hook that pings when Claude Code is done. Here it would only be in the way. So the app puts a condition in
  front of such hooks in Claude Code's settings. Everywhere else they go on, and hooks that do more than ping are not touched. A copy of those settings as they were
  stays in the folder of the app, and only you can read it.
- A new language, name, way of talking or browser setting, and what is under Claude, counts once the work that is running is done. Claude starts again for it.
- **The file** is `~/Library/Application Support/Claude Voice/settings.json`, in a folder with the old name of the app. There, the shortcuts are one entry, like
  `"shortcuts": {"talk": "f6", "stop": "off"}`, and "never" is `bypassPermissions`. What Claude has to know counts after you start the app again.

## Shortcuts

**`Option-C` is for talking.** Press it: the same as saying the name. Hold it, talk, and let go: that is sent at once.

To change a shortcut, click it in the settings, under General, and press the new one. Delete turns it off.

- It needs Control, Option or Command, except for Escape and the F keys. Command with just a letter does not work, because it belongs to every app.
- **Command, Option or Control twice** works too. Hold the second tap to talk. macOS may use the same for Siri or dictation. Turn that off there first.
- Dismiss and Stop only work while there is something to end. The keys for yes and no cannot be changed.

## The menu

Click the burst in the menu bar to talk. Right-click it for the settings, a pause of an hour, and the switches for Start at login, Never ask for permission,
and Work while the Mac is locked. "Show Claude's screen" opens the hidden Claude Code window it works in. That one also opens by itself for the few questions that need a key there.

## When something does not work

| What you see | What to do |
|---|---|
| It does not hear its name | Is the burst in the menu bar pale? Then it is paused, no sound comes in, or another app has the microphone: then it hears its name, but only the pop-up answers. If not, open the settings, Listening, and say its name: green has to pass the dot. Move the dot to the left, or learn your voice again |
| It wakes up when nobody called | Move that dot to the right, or choose "Hey Claude" |
| "Wait for the sound" | You talked too early. What you said before the sound is lost |
| "No sound comes from ..." | The lid is closed, or the microphone is muted. You can choose another one in the settings |
| "Claude Code is not signed in with your Claude plan" | Press **Sign in**. Anthropic's page opens in your browser. It works again when you are done there |
| "Claude does not get ready" | Press Show. Claude's screen says why |
| It stopped working after an update of Claude Code | The app reads the screen of Claude Code. When that changes, the app needs an update too. [Look for one](#updating) |
| It cannot do something in an app | Settings, General, Mac permissions: is something missing there? |
| It does nothing on a locked Mac | [Both switches](#while-the-mac-is-locked) have to be on, and the Mac must not sleep |
| The first answer after a break is slow | That comes with a long conversation. "Start fresh" helps |
| Something else | Settings, Help, **Report a bug** opens a page on GitHub that is already filled in. You need an account there, and nothing is sent before you press Submit. "Something went wrong?" collects what is needed to find it, without what you said. You see all of it before you copy it |

What it heard and did is in `~/Library/Application Support/Claude Voice/log.txt`, on your Mac only.

## Updating

When a new version is there, a pop-up tells you, once you are at the Mac and nothing else goes on. **Update** installs it, **Remind me later** asks again tomorrow, and
**Skip this version** keeps quiet until the one after it. Saying it works too: "update yourself", "remind me tomorrow", "skip this version". **Update** is also in the settings, under Help. It downloads the new version,
checks that it is a real one, waits until Claude is done, and opens again. The version before goes to the Trash. Your settings, your voice and what you allowed
in macOS stay. If the new version needs something new, it shows you only that.

To know about a new version, the app fetches one small file from GitHub once a day. GitHub counts how often that file is fetched, and we see that number and nothing
else. Turn off "Tell me about updates" in the settings, under General, and it stops. "Look for updates" under Help still works when you press it.

**Versions before 1.7.1 have no such button.** Paste the same line as for installing, once:

```bash
curl -fsSL https://omarcodes022.github.io/hey-claude/install.sh | bash
```

**If you built it yourself:** open the folder of the project in Terminal, and run:

```bash
git pull && ./install.sh
```

**If you use the DMG:** quit Hey Claude, open the new DMG, and drag the armchair onto Applications again. macOS may want "Open Anyway" once more.

The app never installs a new version by itself. The old address of the project leads to the new one.

**From Claude Voice.** That was the name of the app until 26 December 2026. The first update brings `Hey Claude.app`, and puts `Claude Voice.app` in the Trash. If you
install from a disk image, quit the old app first. Your settings, your voice, your talks and what you allowed in macOS are meant to stay. For that, the settings folder, the
certificate and your folder `Claude Voice` keep their old name. Start at login stays on if the old app was running. Have a look at it afterwards.

## Removing

Settings, Help, "Remove everything". Or, if you have the folder with the code, run `./install.sh --remove`, which asks about your settings and voice, and about the certificate. Both use the Trash, and take
the condition out of your hooks again.

What stays, and you can delete yourself: the folder in which Claude worked, the chats of Claude Code, the certificate "Claude Voice Local Signing" if you did not let the script
remove it, and the entries under Privacy & Security in System Settings.
