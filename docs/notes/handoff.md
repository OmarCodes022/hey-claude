# Handoff: where Claude Voice stands

Written on 23 December 2026. Read this first, then `docs/guide.md` and `voice/README.md`. `plan.md` holds the idea and what the tests taught.

## In one minute

- The old Python version was thrown out as a design. The new app is `voice/`, about 2,500 lines of Swift, and it is running.
- **Claude Code's own voice call does the talking, thinking and working.** Our app hears the name, starts the call in a hidden
  terminal, and decides when the call may listen.
- **On GitHub, private: `OmarCodes022/claude-voice`.** `main` is the current version. The old Python version was removed from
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

## Working on it

    voice/tests/run.sh          # 1 minute, no sound
    voice/build.sh              # signs with "Claude Voice Local Signing", so macOS keeps the permissions
    D="$HOME/Library/Application Support/Claude Voice"
    pkill -f "MacOS/ClaudeVoice"; open --stdout "$D/log.txt" --stderr "$D/log.txt" "build/new/Claude Voice.app"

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
- Voices: Claude's voice announces both kinds of permissions, our own ears take the yes or no. The Mac's voice speaks only when
  there is no call, or when the call started after the work did, because such a call never tells its result. While a call can
  tell something, the Mac stays silent, even if Claude is late. The user finds two voices in one conversation confusing.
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

- The name while Claude talks has a detector of its own, `claude-over.bin`, made in `state/training/talk/`. On recordings of the
  user it was not trained on, mixed with Claude's real voice from the Echo: 40 of 40 when as loud as Claude, 38 of 40 at half, and
  1 false stop in 349 seconds. Live, at the microphone: found at full volume and at a third, missed at an eighth. The log
  says "maybe its name" when it was close: read that first when the user could not interrupt.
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
4. The app: a guided setup and settings. The user marks what goes in on a page: https://claude.ai/artifact/HPxpxmPwc8ZZAsVp8N2FPd
5. A clean Mac, played by a second user account. Before or after the app.
6. Public: another name, because Anthropic does not allow its names in products, an Apple certificate, and a fresh repository
   without the personal traces in the history. The user checks Anthropic's rules.

The voice call of Claude Code is a requirement. Who does not have it cannot use the app.

Ask before every commit and push. Small, atomic commits, one branch per change, never squash.
