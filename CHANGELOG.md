# Changelog

What changed, why, in which files, and with which numbers. Newest first. When something breaks, look here for the last entry in which it was fine.

Each entry says what it does for the user, the change in the code, the numbers before and after, how it was tested, and what is not proven.
Everything from 25 December, evening, to 26 December was committed together, on 26 December. "Copy" is a saved version in `state/good` (local, not on GitHub). Numbers from computer voices are marked, because real people can differ.

## How sure it has to be of its name, over time

This rule was changed several times, so here it is in one place. `certain` in `WakeNet.Shape`, used in `Microphone.hear`.

| Since | Detector | By day | At night | While Claude talks |
|---|---|---|---|---|
| 24 Dec | learned by hand for one voice (small net) | 70% | 85% | 85% |
| 24 Dec | learned in the setup (big net), for everybody | 95% | 95% | 97% |

- An installation moves from the first row to the second when a voice is learned again in the setup. That happened on the test Mac with the
  reset on 25 Dec, 22:57. Nobody noticed that the rule became stricter with it.
- 85% all day was tried with the small net on 25 Dec, and missed too many real calls.

## 26 December, 17:40: "Open the switch" no longer says that Claude is busy (installed after it was built)

- After a request, the call stays open and silent for up to ten minutes. `Model.openLockedSwitch` took that for work and refused (three times in a real setup, 17:24). Now it ends the open call and opens the list. While Claude
  really works, it says "It opens as soon as Claude is done", and does so, for up to 90 seconds.
- Once the switch is turned on, the window says "It is on" and closes after 1.4 seconds (`ClaudeWindow.isDone`). It stays open when the switch was on already, so that one can turn it off. Test: `closes.swift`, 10 of 10.
- Turned on for real by a person, 17:32: the app reads "on", and Claude Code keeps it in `~/.claude.json`. Work on a locked Mac is still to be tried.
- Tested with a pretended Claude (`state/dev/az/busyswitch.swift`, 7 of 7). The list itself was tested with the real Claude Code before, but not right after a real call.

## 26 December, 17:30: ten tries are enough for ten (installed with the one above)

**For the user:** the page where one says the name ten times took about 30 tries for 10 in a real setup. Now a name counts also while a video, music or somebody else talks in the room.

**In the code:** `Recorder` waited for something loud that ends with 0.3 seconds of near silence, and took 1.1 seconds at most. In a room where something goes on, that never came. Now it listens for the name itself, with the
net and the checker for everybody (0.2 and 0.1, only both together), and cuts the word out around its loudest moment. The old way is only left to say what was wrong (`Recorder.Talk`). New text: "I heard more than “Claude”. Say only that, then wait a moment".

**Measured** in 13 made rooms with 17 real names of one person (how many were taken):

| | Before | Now |
|---|---|---|
| Somebody talks | 29% | 100% |
| A softer video | 29% | 100% |
| Music, softer / as loud | 64% / 64% | 88% / 100% |
| Quiet room, normal room, fan | 100% | 100% |
| Loud fan, quiet voice | 100%, 100% | 94%, 94% |
| Echo / far with echo | 88% / 88% | 94% / 82% |
| Taken by mistake, 1 minute of noise and 2 of talking | 23 | 3 |

"Hey Claude", computer voices: with somebody talking 25% -> 100%, music 66 to 70% -> 100%, quiet room 95% -> 100%, one name a second 33% -> 62%, far with echo 70% -> 70%.

**What it learns from them:** taught with 11 of these cut names and tested with 7 others, once each: plain 82 to 96% heard, against 71% with the old cut (which only kept 7 names of that recording).
False wake-ups were about the same. A more generous cut made no difference.

**Not proven:** the page in the real room with a real person. The test for it is ready (`state/dev/az/tenloud.sh`), but needs the installed app closed.

## 26 December, 16:32: one setup page less

- **The page "So that nothing stops Claude" is gone from the setup.** The browser and apps on other desktops are on for everybody without a question (`Model.applyReach`), and one line says so. Whoever runs the setup
  once more keeps what they turned off. The question for contacts, calendar and photos is on "A few things to allow". The page stays in the settings.
- The line about pings of other tools is gone from the setup too, because there is nothing to do there. It is in the settings.
- The setup has 7 pages (8 before). When the app is opened again on "A few things to allow", it knows the folder that was trusted already.
- The setup no longer offers the Claude extension for the browser. Claude offers it when somebody needs it, and the settings have it.
- Tested silently: setup 38, the switches 8, learning a voice 20, unit tests. Not proven: a browser without the extension, with somebody new.

## 26 December, 16:30: the switches turn green, and a clearer second page

- **Fixed: a switch that was turned on in System Settings stayed grey in the setup.** The app knew it within half a second (macOS' log, 16:08:40), but the page did not draw it. It was drawn anew each second and asked
  macOS while drawing, and SwiftUI on macOS 27 skips parts whose own values are the same. The earlier fixes (`--allowed`, other guarded files) were about the asking, and that already worked. Now
  `window/AccessState` holds what macOS allows as values, and `AccessView`, `AccessRows`, `MacAccessView` and `ReachCard` are drawn from them.
- **Test:** `state/dev/az/green.swift` turns the switches on while the page is open and counts green pixels in the picture of the window. 0 of 8 before, 8 of 8 after. Tests before only looked at what the app knew.
- **Second page:** three short promises (no interruptions, your data, open source with a link), then the switches, and the long text small at the end. It still says what the access means.
- **First page:** the text stands 28 points lower, away from the picture.
- The link to the code only works for others once the repository is public.

## 26 December, afternoon: Claude uses apps without asking, and the switch for the locked Mac (copy `2026-12-26/hey-claude.tar`, installed 15:27)

**For the user:** with "Never", nothing asks any more, also not for apps. Playing an artist takes about 10 seconds. The last page of the setup, and the settings, open Claude Code's own switch for a locked Mac.

**In the code**
- `voice/hands` (new, a program of its own in the app) and `Hands.swift`: the tool `act`, given to Claude Code with `--mcp-config`, only with "Never". `Briefing.hands` tells Claude how to use it.
- To send, the exact name has to stand at the top of the open chat, over the message field (`Seen.isTitled`). Before, the name in WhatsApp's list of chats was enough, with another chat
  open. Found in the test before anything was typed.
- `LockedSwitch` (new): opens Claude Code's list with only that switch in it, reads whether it is on, and never presses it. What the app passes with `--settings` does not count there: the list says "off".
- `Controller.isShutOut`: with our own switch off, the app does not listen while the Mac is locked, whatever Claude Code allows.

**Three ways compared**, the real Claude, two rounds, each with the known way for the app:

| | Play an artist | Pause | Asks |
|---|---|---|---|
| Commands and the menu bar, as before | 1 of 2 right, 45 s | 1 of 2 right, 8 s | no |
| Cua Driver | 2 of 2 right, 29 s | 2 of 2 right, 13 s | no |
| **Our `act`** | **2 of 2 right, 9.6 s** | 2 of 2 right, 12 s | no |

Without a known way, as for somebody new, all three were slow and often wrong (24 to 50 s): Claude took the website instead of the app.

**In the whole app**, typed requests, nothing asked: artist 22 s, pause 6 s, a message to the own chat in WhatsApp 11 s and in Slack 48 s, all right (one run). `act` has 141 tests with pretended apps.

**The name, one person:** 17 real recordings, none of them taught to the detector of the setup, and harder versions made by calculation. How often it is heard, and false wake-ups per hour, by how sure it has to be:

| Sure | Plain | Far in the room | Slow | Sleepy | Mumbling | Reading aloud | Coughs, sighs |
|---|---|---|---|---|---|---|---|
| **95% (now)** | 97% | 59% | 53% | 50% | 24 | 5.3 | 1.4 |
| 90% | 100% | 72% | 63% | 59% | 47 | 6.6 | 2.5 |
| 85% | 100% | 81% | 68% | 60% | 63 | 11.9 | 3.6 |

So it stays at 95%: mumbling would wake it twice as often. Teaching with slower and farther versions (two ways) did not help and was left out. In the log before the reset: 186 calls heard, about 9 refused.

**Out loud, the finished app with the real Claude:** 6 of 6 spoken requests right, each told once and as himself, nothing asked: counting apps 16 s, disk space 9 s, a 20 second command 27 s,
music on 21 s, music off 10 s, a WhatsApp message to the own chat 14 s. The name was heard over the music at the first try. One name was missed twice, with a very quiet recording.
All silent tests pass, 28 with the unit tests and `act`. Some of them had to learn the new name, and `bubble` and `warm` now ignore a real question of macOS that happens to be open.

**Not proven:** real work on a locked Mac with Claude Code's switch on. `act` in Chrome, in full screen on another desktop, and in other apps. Slack is slow.

## 26 December: a new name, "Hey Claude", a new first page and a new logo (installed 15:27)

**For the user:** the app is called Hey Claude. One still says "Claude" to call it, or "Hey Claude" by choice. The setup begins with a short film: somebody asks from an armchair, and the
computer across the room does it. On the page where one says the name ten times, a large burst breathes, follows the voice, and shows each good try. The entries below keep the old name.

**In the code**
- `Logo` is the armchair now, also in the icon, which `pictures.sh` draws. `VoiceMark` and the speech bubble are gone. `Burst` in the pop-up and the menu bar is as before.
- `window/Film`, `RequestView`: the first page, drawn from the time alone. `window/BigBurst`: twelve rays, measured on the real mark.
- What keeps the old name, and why: `voice/README.md`.
- **Update from the old name:** `Moving.replaceOld` ends the old app, moves it to the Trash, and keeps start at login. `install.sh` does the same. `Moving.toApplications` ends the running copy before it replaces it. Done once on a real Mac, with the old app running: settings, start at login and permissions stayed.
- `Updates` asks at the new address of the repository. Old versions ask at the old one, and GitHub sends them on.
- The guide, how it works and the readme are written anew, and checked against the code.

**Tested:** unit tests, a build, a disk image, all new pages as pictures at many moments.
**Not proven:** the update from the old name, also the new part of `install.sh`, which was only read: what macOS remembers of the permissions, start at login, and a disk image opened while the old app runs. The film and the burst on a real screen.

## 26 December: its name over music, and "Hey Claude" (copy `2026-12-26/music.tar`, installed 13:14)

**For the user:** it hears "Claude" and "Hey Claude" while music or a video plays on the Mac, on every speaker. Only its name interrupts it, as before, and other words do so more seldom.

**In the code**
- `Under.swift` (new): listens for the name in the sound without the music, with the same rules as `Ear`. It ignores the name when the song itself said it (`Playback.says`).
- `Microphone.music`: follows music and videos (`OtherApps.media`) and takes them out with `EchoRemover`. Used from two seconds after it has learned the room (`isSettled`),
  because before that it adds more than it takes away. It rests while the app keeps the music silent (`isResting`).
- `Playback.take`: mixes left and right. Before, only the left side was looked at, also to tell a video from a person. `EchoRemover.wide` learns how the two sides differ.
- `Checker.certainLongUnder` 0.7 and `certainLongOver` 0.65: "Hey Claude" may be less sure under music and while Claude talks. In a quiet room it stays at 0.8.
- `EarOver.looks`: 3 looks in a row instead of 2, while Claude talks.

**Heard in the real room**, 5 tries each, a song with a voice in it, the name from recordings (the first voice is a person, recorded partly very quietly; the other one a computer voice):

| | "Claude", a person | "Claude", computer voice | "Hey Claude", the same voice |
|---|---|---|---|
| No music | 3 -> 3 | 5 -> 5 | 5 -> 5 |
| MacBook, name 8 dB louder | 1 -> 1 | 1 -> 5 | 1 -> 5 |
| MacBook, equally loud | 0 -> 1 | 0 -> 3 | 0 -> 4 |
| Echo, equally loud | 0 -> 4 | 0 -> 5 | 0 -> 5 |

Together over music: 3 of 45 before, 33 of 45 now. Music alone woke it 0 times.

**Measured silently**, 4 computer voices, music recorded in the room, 12 tries per voice, equally loud: "Claude" 52% -> 91% on the MacBook and 89% -> 100% on the Echo.
"Hey Claude" 25% -> 77% and 64% -> 89%. With 5 dB less than the music: 22% -> 70%, and 10% -> 54%. "Claude" alone is taken for "Hey Claude" 5% of the time over music (1% before).

**While Claude talks**, 8 computer voices, no other sound: "Claude" 99%, 93%, 87% and 75% at 0, 6, 12 and 18 dB below his voice (99, 95, 88, 78 with two looks). His own words stopped him 4 times in 18 minutes (6 before).
"Hey Claude" 97, 92, 83 and 62% (95, 89, 81, 61 before).

**What the filter takes away:** 6 to 9 dB on the MacBook, 8 to 16 on the Echo. With the left side only it was 2 to 6 and 6 to 15.
**Cost:** 7 to 8% of one core, only while music plays. Nothing without it.

**Out loud, while the real Claude talks** (after the change to three looks): 9 of 9 ordinary sentences did not stop him, also "I like the clouds" and "The clock is on the wall". Before it, 1 of 8 did.
The name stopped him: "Claude" 2 of 2, "Hey Claude" 4 of 4 (computer voice), a person's quiet recordings 2 of 3. After spoken requests he told each result once and as himself (5 of 5, 10:44, the version before).

**Silent tests:** all pass. Two were out of date and were corrected: `again` looked at two things in the same instant, and `heard` did not know that "yes, actually no" goes to Claude in words since 25 Dec.
`heard` still misses one of 21 recordings now and then, a different one each time, because the dictation of macOS hears nothing. `learn` needs more time than it allows (`learnslow` passes).

**Also changed:** the settings and the guide say that Claude Code has its own switch for work on a locked Mac. Ours alone does not do it.

**Tried and left out:** teaching "Hey Claude" with more and louder examples (three versions: no difference, and about three times as long). Less strict rules alone (they let "Claude" wake it when it should wait for "Hey Claude").

**Not proven:** real people saying "Hey Claude". Music from another device cannot be taken out. The first 9 seconds of a song are as before. Words that sound alike ("clouds", "clock") can still
stop him now and then.

**The tests themselves:** the out-loud tests built the app unoptimized, which made the filter far too slow for the microphone, and used an old detector. Both are fixed (`state/dev/az/go.sh`,
`goloud.sh`). The numbers of the out-loud tests before 26 Dec, 12:00 are too low for that reason. New: `names.sh`, `cutin.sh`, `spoken.sh`, and the silent bench in `state/dev/names`.

## 26 December: a tool of our own for apps (not in the app, `state/dev/act`)

One tool, `act(app, steps, done_when)`, on macOS' own Accessibility interface, without Cua. All steps of a job go in one call. It asks for no permission per app, and refuses permission windows, terminals, Claude's
apps and passwords. It only sends, buys or deletes when the step says so.

- **Real Mac, real Claude:** "Play Daft Punk in YT Music" 13.6 s and "Play some Coldplay" 9.5 s, one call each, right 2 of 2. Before: about 23 s with Claude Code's own control, 34 s with Cua. Pausing: 6.6 and 10.3 s.
- **Rights:** it gets those of Claude Voice, also when Claude Code starts it. No question came up.
- **TextEdit:** 19 and 760 letters with accents and emoji arrived exactly, in 0.1 to 0.2 s.
- **Fixed on the way:** it did not see apps that were opened after it (`RealMac.running` asks process by process now), and web pages took no focus while their app was behind (`Typing`, comes to the front first).
- 133 of 133 tests with pretended apps. Not proven: chat apps, Chrome, other apps, a full screen on another desktop, and saying "stop" in the middle. So it is not built in yet.

## 25 December, night: problems found by the first full setup (copy `2026-12-25/night.tar`)

- **Claude is quiet during the setup.** `checkSystemQuestion` only shows a question of macOS and plays a sound, and does nothing while the setup or the
  settings are open. Before, it typed a note into the chat, and Claude read it out.
- **No more "something came in that you did not start".** The hidden session runs with `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS=1` (`Terminal.environment`), so
  work stays in one turn. The price: a new request waits until the work is done. `Controller+Later.swift` holds the odd sentence back if it still happens.
- **A result is told once.** `Session.answersNote`: the first text after a note of the app is never a result. `Relay.losses`: told at most twice, then only shown.
- **The app moves itself to Applications** (`Moving.swift`), and the check of the files permission looks at paths that exist (`MacAccess.guarded`).
- **A new logo, only in the setup and the icon** (`Logo.swift`). The pop-up and the menu bar keep the burst.
- Measured: text that the app types into the chat was told as "the chat says" 10 of 10 times, with five wordings. After spoken requests it was told normally 5 of 5 times
  (26 Dec, 10:44, one run, real call).
- Tested: 15 silent tests, 3 typed jobs with the real Claude. Not proven: work while the Mac is locked. Claude Code refuses spoken requests then.

## 25 December, evening (copies `ways.tar`, `spaces.tar`, `reach.tar`, `access.tar`)

- **Faster in apps:** `Ways` keeps the shortest steps per app and gives them to Claude from the start. 14 s before, 6 s after, with stand-in apps, all right.
  Shorter wording alone: 13 s. Haiku: 14 s, and only 7 of 10 right. Each time Claude thinks costs about 3 s.
- **Claude's own voice asks the questions of the app** (`offer` in `Option.swift`). "Stop asking me" is understood by Claude and not by a list of words: 0 of 3 before, 4 of 4 after.
- **Apps in full screen on another desktop:** `activate` instead of `open -a`, 2 of 2 apps.
- **"Never" takes commands first**, because Claude Code's own app control still asks once per app and start.
- **Fixed: Claude could not be heard.** `OtherApps.media` left out the call itself, which `Silencer` had made silent together with the music.
- Tried and not built in: Cua Driver. 34 s against 23, and it once typed into the wrong field.

## 25 December, morning (pull requests 47 to 58, `main` at `9ebc7d7`)

- **Push to talk and double Command** (`TalkKey`, `DoubleTap`, `Flow.hold`). After letting go, the call listens for 0.8 s more: the answer comes after about 1 s, and after 3 to 6 without it.
  Double Command costs about 0.3% of a core while it is set.
- **Music is silent while the two talk** (`Silencer`), and a song opens no ears any more (`Flow.update`, `isPlaying`).
- **Long conversations are summed up** in a quiet minute over 100,000 tokens (`Tidy`). First answer after a break: 19 s with 200,000 tokens, 1.5 s with a short conversation.
- **Half the power** while nobody talks. "Never" is the default for permissions. The call stays open for 10 minutes instead of 2.

## 24 December (pull requests 35 to 46, copy `2026-12-24`)

- **Two detectors have to agree on the name** (`Checker`, `Ear`), so sighs and snoring wake nobody. It is learned from ten recordings in the setup, for everybody the same way (`Learner`, `Teacher`).
- **Claude's own voice is taken out of the microphone** (`EchoRemover`, `EchoFilter`), so that its name is heard under it (`EarOver`). Coughs and sighs stopped it 26 times in 16 minutes before, and 3 times after.
- **"Hey Claude"** can be learned. Measured with 8 computer voices: 100% in a quiet room like "Claude", but 74% against 92% over other voices.
- **Setup, settings and learning** in one window. One language per conversation. Notes of the app are told in Claude's voice (`Relay`): 9 s in a call, 16 s when it has to start one.

## 23 December (pull requests 1 to 34, copy `2026-12-23`)

- **Rebuilt from zero** in Swift around Claude Code's own voice call. The old Python version is in the history up to `680f75b`.
- **Only its name interrupts it** (pull request 23). Before, any sound could. While it talks the call is muted (`Flow`, `keepEars`).
- **The name counts over other sound** (pull request 22). It listens for 4 seconds after its name and after each answer. Live words, dead microphone, install script.
