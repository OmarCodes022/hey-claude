# Handoff: where Hey Claude stands

Internal notes. The app was called Claude Voice until 26 December 2026. What changed since then, with numbers, is in [CHANGELOG.md](../../CHANGELOG.md), and that counts where the two differ.

Written on 23 December 2026. Read this first, then `docs/guide.md` and `voice/README.md`. `plan.md` holds the idea and what the tests taught.

## In one minute

- The old Python version was thrown out as a design. The new app is `voice/`, about 2,500 lines of Swift, and it is running.
- **Claude Code's own voice call does the talking, thinking and working.** Our app hears the name, starts the call in a hidden
  terminal, and decides when the call may listen.
- **On GitHub, private: `OmarCodes022/hey-claude`.** `main` is the current version. The old Python version was removed from
  it, and is in the history: the last commit that has all of it is `680f75b`.
- The diagram the user knows: `docs/notes/how-it-works.html`, private artifact https://claude.ai/artifact/LEcP8wJEB8hrjC6jWxvAPS
  (slug `9bc41bb8-2147-437e-9409-06dee5c12531`). Update both together. All pop-up states: `docs/images/every-state.png`.

## The behaviour that was agreed

1. **One rule:** it listens for 4 seconds after its name, and after its answer. While it works, only its name opens the ears. Any other time, say "Claude", also to interrupt it.
   While it talks nothing else stops it, on every speaker: the user found it annoying that any sound could. Every pause gets the full 4
   seconds again. No guessing what was a question, or whether somebody is still there. Predictable beats clever.
2. "Claude", then a loading pop-up at once, then the ding, then talk. What is said before the ding is lost. With a call open
   there is no wait.
3. Closing its ears is not hanging up. The call ends after 2 quiet minutes, and the session stays.
4. **Dismiss** = leave me alone, work goes on: "cancel", "never mind", "quiet", "shut up". **Stop** = end everything, also
   background agents: "stop", "stop everything". By voice, shortcut and click. They count only when they are all that is said.
5. Pop-up, as few screens as possible, because many short ones felt buggy: Go ahead, I hear you, Working until it tells the result,
   its answer, and a small "Still listening". Thinking only after a second, in the shape of Working. No countdown on Working, no
   Stop while listening. The orange edge means it hears you. A click on the pill is the same as "Claude". Hovering shows
   everything. **Draw a change for the user before building it, and change nothing they did not ask for.**
6. Permissions by voice are a must, grouped into one question. The user would rather have none.
7. Nothing for the Echo or any other device, and the app never changes the Mac's speaker. That is the audio router project.
8. Options belong in the settings, later in the real app, never in the pop-up.

## Settings

`~/Library/Application Support/Claude Voice/settings.json`. `listen_seconds` (4, `0` = always say the name) and `shortcuts`
(`talk`, `dismiss`, `stop`) work right away, the rest after a restart. `log.txt` next to it shows everything heard and done:
**read it first when something felt wrong.** `claude` points to `claude-shown.sh`, which shares the hidden session with the
Claude app as "Voice (hidden session)", because the user wants to watch it for now. Remove that key to hide it.

## Since 24 December

Built and tested on `feat/app-settings`:

- **The app has a window:** setup, settings, learning a voice, updates, a report, removing everything. The first page is a
  film. The burst stays in the pop-up and the menu bar. The logo (`Logo.swift`), the armchair, is in the setup and the icon.
- **Claude's own voice comes first, always.** `Relay` writes a note into the chat, the session answers it, and the voice of the call
  says it: 9 seconds in a call, 16 when it has to start one. The Mac's voice only follows after 30 seconds, or where a note cannot
  be typed: a list on Claude's screen, a permission without a call, and the two risky settings.
- **A covered call is not over.** While Claude uses the Mac, its status line can disappear. `Steady` keeps the call for as long as Claude
  Code has the microphone.
- **After an interruption, the next answer counts.** It stayed muted before, with open ears, and the call then talked with itself. That
  is also where text in other languages came from.
- **One language.** Claude Code's `language` does not change the call. The sentence in `Briefing.voice` does.
- **The name:** the small net asks less, and `Checker` has to agree. It is measured in `state/dev/wake`. Its layers are Google's speech
  embedding (Apache 2.0), taken from openWakeWord, whose own models are not for commercial use. Settle that before going public.
- **Claude knows what it is** (`Briefing.session`), takes the shortest way, and remembers it. Measured in `state/dev/how`: a job in an app
  takes half as long the second time. Do not name single apps there: everybody has others.
- **Quiet for notifiers:** `Notifiers` finds hooks that ping, and puts `if [ -z "$CLAUDE_VOICE" ]` in front of them in Claude Code's settings,
  for every user. Hooks that can decide something always run. Removing the app takes it out again, letter by letter.
- **The same for everybody.** Nothing is trained or edited by hand any more. `EarOver` replaced `claude-over.bin`: the usual net and the checker,
  with Claude's voice taken out. Measured in `state/dev/overcheck`: a new voice, learned from ten recordings, is found as often as the one of the
  user before.
- **What changed when, with numbers:** `CHANGELOG.md`. Read it before changing something that worked, and add to it with every change.
- **"Hey Claude"** uses the same net, and a checker that learned from ten recordings that the "Hey" has to be there: the app cuts "Claude" out of
  them, and teaches it as wrong. It also learns them with a short pause, as in "Hey, Claude". Measured with 36 computer voices, 25 of them with an
  accent, in `state/dev/review2/sound`: about as good as "Claude" for native voices, weaker for some strong accents, when said very fast, or
  over talk. No real person was measured with it yet.
- **How much a yes covers** follows "Ask for my permission": more of the same with "If risky", only that one with "Always" (`Step`).
- **While the Mac is locked**, a yes does not count, unless working while locked is on. Claude says so, and goes on after the unlocking.
- **Speed:** after a break of some minutes, the first answer took 19 seconds with a conversation of 200,000 tokens, because the server reads all of it
  again. A short one took 1.5. `Tidy` sums it up over 100,000 tokens, after a quiet minute; anything you want stops it.
- **Other sound:** `quieter` silences music and videos while one of you talks. Before, it heard a song after each answer, and answered it.
- **An open call makes the microphone 24 dB quieter for other apps**, even a muted one (`state/dev/duck.py`). So it hangs up for them, and calls
  back at once if there is still work.
- **While a question waits, the screen does not say that Claude works.** `isAtWork` remembers it, or the job would seem over.
- **Defaults:** everything useful is on, and the setup only asks for the language and how much Claude asks, which
  starts with never. Who used the app before keeps `auto`. Claude Code shows a warning once for never, and only the user may accept it.
- **An open, muted call** takes no tokens in the session and at most 1 percent of the 5-hour limit in 18 minutes (measured 2026-12-25, with other use in it).
  Claude Code ends a silent one itself after 10 minutes. In push to talk it is opened in advance (`checkCall`).
- **Letting go of the key:** cut off at the last word, the call answers after 3 to 6 seconds; with 0.8 seconds more, after about 1 (`state/dev/ptt/test_let_go.py`).
- **Claude Code records its instructions once per conversation.** `--system-prompt-snapshot off` makes new ones count in old conversations.
- **`promptSuggestionEnabled: false`** saves a request after almost every answer.
- **An empty plan:** a call starts all the same, and is cut off after about 7 seconds. So `limitNow` stops it before, and the Mac's voice says why.
- **Its name:** 70 percent sure by day, 85 at night when nobody is there. 85 all day missed too many real calls.
- **Twelve reviews** from 2026-12-25 with what is still open: `state/dev/experts/reports`.
- **"Stop asking me":** no list of words. Claude understands it and runs `--settings offer permissions never`, and the app asks the user. When it was told to change the
  setting itself, it refused in long conversations (0 of 3), and with the offer it did not (4 of 4). Once it has refused in a conversation, it tends to refuse again there (1 of 4 passed on).
- **An answer that is neither yes nor no** goes back through the hook as a no with the user's words in it (`HookServer.words`).
- **Speed:** each time Claude thinks costs about 3 seconds, the tools themselves mostly under 1. With known ways in its instructions (`Ways`), requests to stand-in apps took
  6 seconds instead of 14, all right. Shorter wording alone: 13. Haiku: 14, and 7 of 10 right. Bench: `state/dev/how`.
- **"Never" and apps:** Claude Code still asks once per start for each app it wants to control (`request_access`), also with bypassPermissions (seen 2026-12-25).
- **An app in full screen on another desktop:** with `AppleSpacesSwitchOnActivate` on, AppleScript `activate` goes there at once, and `open -a` does not (2 of 2 apps, 2026-12-25).
- **Hands without a question:** Cua Driver (MIT, embedded, inherits the rights of the app) asks nothing per app. Tested 2026-12-25: right each time in YT Music, but 34 s against 23, and it once typed
  into the wrong field in WhatsApp. Not built in. Bench: `state/dev/az/cuaclaude.swift`. Research: Peekaboo, munim-computer-use and others are behind it.
- **macOS 27.3** renamed Accessibility to "System & App Protection Override", which covers files, apps, screen and keyboard (`MacAccess`). Not tried with a new user.
- **His voice and the chat** (2.1.358, measured 2026-12-26): what the app types into the chat, the voice tells as "the chat says" (0 of 10 clean, five wordings). Work that ends in the background it
  tells as "something came in that you did not start". So the hidden session runs with `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS=1`, questions of macOS are only shown (`checkSystemQuestion`), and
  `Controller+Later` holds the odd sentence back if it still happens. Results of spoken requests are told well.
- **Locked Mac:** Claude Code refuses spoken requests although `voiceRequestsWhileLocked` is passed with `--settings` (seen 2026-12-25). Most likely only its own switch in `/config` counts, "Voice requests while locked".
  The user has to turn that on. If our switch is off then, `false` may be ignored in the same way, so the app would have to hold back by itself. Report: `state/dev/locked`.
- **An empty plan** makes Claude Code show a list on its screen. It is closed with Escape (`closePlanList`), because nobody asked for it.
- **Loud tests** need a quiet room: `state/dev/az/askmac.sh` waits for 15 quiet seconds.
- macOS' own permission windows cannot be answered by the app, on purpose. Claude only tells you about them.
- **A yes is only a yes** when every word of it is one ("okay, let me think" is not), and it only covers what was asked aloud. What comes
  later gets a question of its own.
- **Claude's window for a question** has the look of the app, comes by itself, and closes 1.2 seconds after the last question.
- Three reviews of flow, sound and settings are in `state/dev/review`, with the tests that proved about 40 bugs. All of those are fixed.
- **Push to talk** (`talk_mode`), and holding the key in hands free. `Flow` keeps the ears open while it is held, and `TalkKey` knows a short press from
  a held one, a key that repeats, and an end that got lost. In push to talk the app lets go of the microphone while nothing needs it.
- **Double Command** as a shortcut (`DoubleTap`): it polls, and takes about 0.3 percent of a core, only while it is set.

## Working on it

    voice/tests/run.sh          # 1 minute, no sound
    voice/build.sh              # signs with "Claude Voice Local Signing", so macOS keeps the permissions
    D="$HOME/Library/Application Support/Claude Voice"
    pkill -f "MacOS/ClaudeVoice"; open --stdout "$D/log.txt" --stderr "$D/log.txt" "build/new/Hey Claude.app"

- **Look at the end of the log before a restart.** A restart once cut off a request of the user.
- Test tools are in `state/dev/` (local, ignored by Git): `build.sh` first, then for example `python3 test_pause.py`. A second
  speaker plays the user. The app must not be running. They put the sound output and `settings.json` back from
  `probe/settings.now`, so refresh that copy first. A test that is killed does not put anything back.
- Quiet test voices are missed: the volume of the second speaker was 69 when the tests worked, and 55 was too low.
- Sound for training the name is in `state/training/`, the result is `claude.bin` in the settings folder.
- Mute is Control-X M, hang up Control-X H, and stopping background agents is Control-X Control-K twice within a second.

## Not proven yet

- The last fixes, live: Dismiss closes at once under the mouse and silences a late reply, and the full 4 seconds after a pause
  (the pause was measured once in a test: exactly 4.0).
- Clicks, hovering, the ripple, and pressing the shortcuts. No tool here can do that.
- Voices: Claude's voice announces both kinds of permissions, our own ears take the yes or no. The Mac's voice is only the backup, see
  above. While a call can tell something, the Mac stays silent, even if Claude is late. The user finds two voices in one conversation confusing.
- The hidden screen is often read half drawn. Without `Steady` the app then believed that the call or the work was over.
- An answer from a video: 8 of 8 right with a real call open, with the test program in `state/dev/played/`. In the whole app only
  an earlier version was tested, which missed some. The last version still needs that test, with the Mac unlocked.
- Start at login was never switched on in a test. A dead microphone was tested by turning its volume to 0, not with a closed lid.
- Briefing: the voice of a call sees no system prompt and no hook text, only the chat (tested with code words). So `Session` types
  `Briefing.voice` into the chat at the start, and again after 20 things said. It shortens how he talks. That approvals happen
  "in the app" is a fixed rule of his: three wordings did not change it.
- Switches in the menu, both off: full access (`bypassPermissions`) and working while locked (`voiceRequestsWhileLocked`). The
  user asked for both on, and turns them on by hand. Never tested switched on: the accept screen of Claude Code, and what happens on no.
- System audio permission: macOS may ask once more after the signing. The microphone was proven to stay allowed.
- Mac control inside a call. It worked in a hidden terminal without one, and each new app needs a click by the user.
- `listen_seconds: 0` on the real app, long work, and what calls take from the usage limits.

## Known weak spots

- A name at a tenth of the volume, while Claude talks, is at the limit: live it was found in some tries and missed in others. Coughs still stop
  Claude now and then, about 3 times in 16 minutes full of them.
- The call itself answers 0.6 seconds after a sentence that sounds complete, and about 3 seconds in the middle of one. A briefing
  does not change that (measured with `state/dev/test_pauses.py`). The user feels rushed by it.
- The text of what it says comes about 2 seconds after it starts. But when the voice looks something up itself, Claude Code gives no
  text until it is done, not even on the hidden screen. Then `Captions` writes it down from the sound, with small mistakes.
- He once refused to pass a message on, because his own session had the name of the app too. It is now "Voice assistant", and the
  briefing explains it. To start him fresh, remove `session` from the settings and start the app again. The old chat is kept.
- Names are misheard, and the call takes no list of names. Very short sounds can come out in another language.
- Claude decides itself when a sentence is over, and may answer in a long pause.
- The rule in the user's global CLAUDE.md to start every answer with "labubu" also reaches the voice.

## Next, in this order

The user decided this on 23 December 2026. Decide first, then draw, then build. Going public comes last.

1. Clean up the repository. Done.
2. An install script that checks, builds, installs, and brings up each permission. `install.sh`, tested in a separate folder with
   stand-ins: nothing installed, not signed in, an API key, an old version, install, update, remove. Not tested on a clean Mac.
3. A detector for the name that knows everybody. In the app, people then add their own voice with about ten recordings.
4. The app: a guided setup and settings. Built, not merged yet.
5. A clean Mac, played by a second user account. Before or after the app.
6. Public: the user decided on the name Hey Claude, see below. An Apple certificate, and a fresh repository
   without the personal traces in the history. The user checks Anthropic's rules.

The voice call of Claude Code is a requirement. Who does not have it cannot use the app.

Ask before every commit and push. Small, atomic commits, one branch per change, never squash.
- **Starting from zero:** `voice/image.sh` makes `build/Hey Claude.dmg`; `state/dev/zero.sh` shows, `--do` does and `--back` undoes a total reset (tried on a pretend folder).
- **Cua Driver, why it was slow and unsafe:** elements in a WKWebView are refused because the window cannot be proven (`exact_target.rs:53`), and typing at a point goes to whatever has the
  focus when that is not confirmed (`tools/mod.rs:1092`). Plan: one tool of our own, `act(app, steps, done_when)`, that types only into an element, never a Return in text.

## Before it goes public: names and logos

Checked on 26 December 2026 in [Claude Code's legal page](https://code.claude.com/docs/en/legal-and-compliance). Not legal advice. The name and the burst are the user's decision and stay.

- **The name.** The names and logos of Claude Code and Anthropic may not be part of a product name or logo, or suggest that Anthropic made or endorses it. The page does not name the word "Claude" alone there. All other use of
  Anthropic's names and logos needs written permission, by its [trademark guidelines](https://www.anthropic.com/legal/trademark-guidelines). "Hey Claude" contains "Claude".
- **The burst** in the pop-up, the menu bar and on the learning page looks like Claude's logo. The armchair is our own.
- **Signing in.** Developers may not route requests through the Claude plan of their users. A user may sign in to an unmodified Claude Code, which is what happens here. Whether that covers an app that types into it is not said.
- Plain text such as "it runs Claude Code" is allowed, and the readme says that Anthropic did not make or endorse the app.

One mail to Anthropic can ask all of it: the name, the burst, the word that calls it, and the sign-in.
