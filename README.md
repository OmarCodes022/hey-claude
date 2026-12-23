# Claude Voice

Say "Claude", talk normally, and finish with "Claude, send". An orange pop-up shows what it hears.
A small, always-running "brain" works out what you mean, then answers out loud, sends it to the right
Claude session, starts a new one, or answers a permission request for you.

## Talking to it

| Say or press | What happens |
|---|---|
| "Claude ..." | The pop-up opens and shows your words. Pause as long as you like |
| "send" or "Claude, send" at the end, Enter, or the Send button | Sends it |
| "cancel" or "Claude, cancel" at the end, or Escape | Throws it away |
| "Claude, yes" or "Claude, no", or the buttons | Answers a waiting permission request, with no "send" |
| "Claude, stop", or Escape | Stops it talking |
| "Claude, next song", "pause", "louder", "volume 40", "what's playing?" | Happens right away, in any app, with no "send" |
| Control-Option-C, or a click on the menu bar burst | Starts listening without saying "Claude" |

Whatever other apps are playing goes down while you or Claude talk. Alerts and Claude's voice do not.

Put the mouse on the pop-up to see all the text. Escape and Enter work in any app, but only while the pop-up is open. Speech is turned into text on the Mac.

## Run

    python3 -m claude_voice           # listen
    python3 -m claude_voice --type    # type instead of speaking

Needs macOS 26+, Apple's command line tools, Python 3.12+ and Claude Code logged in.

- **Speaker:** `state/settings.json`, for example `{"speaker": "Kitchen"}`. It is read before every
  sentence and matches the start of the speaker's name. Without it, macOS uses its own output.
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
| `brain.py` | Decides what you mean, always as JSON |
| `app.py` | Carries out the decision |
| `media.py` | Controls and names what is playing |
| `voice.py` | Speaks, one sentence at a time |
| `sessions.py`, `courier.py` | List, open, start and message sessions |
| `approvals.py`, `server.py` | Hold permission requests until you answer |
| `process.py` | Keeps a Claude process running |

## Test

    python3 -m unittest discover -t . tests
