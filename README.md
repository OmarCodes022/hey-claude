# Claude Voice

Say "Claude", talk normally, and finish with "send". An orange pop-up shows what it hears.
A small, always-running "brain" works out what you mean, and picks one of these:

    you speak -> ears -> clear music command? -> done at once, no AI
                      -> plain yes or no?     -> answers the permission it just read out
                      -> everything else      -> the brain

The brain is always free again within seconds. It answers quick things itself and gives the rest away as jobs. Each
result comes back to it, and then it decides what is next. There are no rules for single cases, only tools:

| Tool | What it is |
|---|---|
| `look`, `folders`, `sessions`, `read_session` | See files, projects and Claude sessions, without changing anything |
| `hands` | Any Mac app, by the names of its buttons |
| `mac_control` | The "Mac control" session, which sees the screen and uses websites |
| `ask_session` | Any session you have, and its answer |
| `helper` | A Claude with commands, files and the web, for one task |
| `start_session` | A session of its own for complex work, in `jobs/` or in a project |
| `music`, `open` | Done at once |

Helpers and new sessions get the same tools. With each answer the brain also says whether the conversation goes on. If
so, it keeps listening: just talk, without the name and without "send". Otherwise call it again.

## Talking to it

| Say or press | What happens |
|---|---|
| "Claude ..." | The pop-up opens and shows your words. Pause as long as you like |
| "send" at the end, then a short silence. Or Enter, or the Send button | Sends it. "Fix the send workflow" does not |
| "cancel" at the end, or Escape | Throws it away |
| "Yes", "okay", "allow", "no", "deny", or the buttons | Answers the permission it just read out. After a minute, say "Claude, yes" |
| "stop" while it talks, or the Stop button | Skips only that message. The work goes on, and later messages are still said |
| "stop everything", or Escape | Ends the work too, and drops the messages behind it |
| "Claude ..." while it talks | Stops it talking, and starts your next request |
| "Turn on dark mode", "write a note" | Done in the app by pressing its buttons. It asks before anything that sends, deletes or buys |
| Anything else: "will it rain?", "what did the Area session ask me?", "rename these files" | It picks its own tools for it |
| Anything that needs eyes, or work on websites | Goes to the "Mac control" session in the Claude app |
| "Claude, next song", "pause", "louder", "volume 40", "what's playing?", "play Hips Don't Lie", "play my liked songs", "video mode" | Happens right away, in any app, with no "send" |
| Control-Option-C, or a click on the menu bar burst | Starts listening without saying "Claude" |

Whatever other apps are playing goes down while you or Claude talk. Alerts and Claude's voice do not.

Put the mouse on the pop-up to see all the text. Escape and Enter work in any app, but only while the pop-up is open. Speech is turned into text on the Mac.

## Run

    python3 -m claude_voice           # listen
    python3 -m claude_voice --type    # type instead of speaking

Needs macOS 26+, Apple's command line tools, Python 3.12+ and Claude Code logged in.

- **Speaker:** `state/settings.json`, for example `{"speaker": "Kitchen"}`. It is read before every
  sentence and matches the start of the speaker's name. Without it, macOS uses its own output.
- **Models:** `"brain_model"` and `"helper_model"` in the same file. Both are Sonnet without it.
- **Wake word:** `"wake": "claude"` or `"hey claude"` in the same file. You can also ask for it out loud.
- **Names** that it should recognise: `"names": ["Sam", "Weekend plans"]` in the same file.
- **Mac control:** make a session with this name in the Claude app, or set `"mac_session"` to another name.
- **New sessions** run in `jobs/`. Claude Code has to trust this folder first.
- **Permissions and finished messages** need `hooks/voice_hook.py` set as a `PermissionRequest` hook
  (timeout 600) and a `Stop` hook in `~/.claude/settings.json`. When the assistant is off, the hook
  does nothing and Claude asks on screen as usual.

## Parts

| File | Job |
|---|---|
| `app/` | The Mac app: microphone (let go while another app records), speech to text, pop-up, Escape. It decides nothing |
| `ears.py`, `words.py` | Find "Claude", "send" and "cancel" in the live text, also when misheard |
| `conversation.py` | Keeps ears, brain, voice and pop-up in step |
| `learn.py` | Learns how you say "Claude", "send" and "cancel" from recordings |
| `brain.py` | The mind: talks with you, hands out jobs, and goes on when results come in |
| `app.py` | Brings your words and the results to the brain, and holds permissions |
| `media.py`, `music_app.py` | Control what is playing, and find songs in YouTube Music |
| `hands.py`, `hands-app/` | Read and press things in other apps. Needs the Accessibility switch once |
| `pilot.py` | Uses any app through the hands: Haiku reads the button names and picks |
| `consent.py` | Skips a question when you already asked for that step. Deleting and paying are always asked |
| `tools.py`, `toolbox.py`, `bin/tools` | The tools, for any Claude, and what each one does |
| `jobs.py`, `agent.py` | Work beside the conversation, and the helper |
| `bin/look` | Runs a command in a box where it can only look, so it needs no permission |
| `voice.py` | Speaks, one sentence at a time |
| `sessions.py`, `courier.py` | List, open, start and message sessions |
| `approvals.py`, `server.py` | Hold permission requests until you answer |
| `process.py` | Keeps a Claude process running |

## Test

    python3 -m unittest discover -t . tests
