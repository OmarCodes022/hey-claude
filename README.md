# Claude Voice

Talk to Claude on your Mac. A small, always-running "brain" works out what you mean, then answers,
sends it to the right Claude session, starts a new one, or answers a permission request for you.

This is step 1: you type what you would say. Speaking, listening, music and alarms come next.

## Run

    python3 -m claude_voice

Needs macOS, Python 3.12+ and Claude Code logged in. There is nothing to install.

- **New sessions** run in `jobs/`. Run `claude` once in this folder and trust it first.
- **Permissions and finished messages** need `hooks/voice_hook.py` set as a `PermissionRequest` hook
  (timeout 600) and a `Stop` hook in `~/.claude/settings.json`. When the assistant is off, the hook
  does nothing and Claude asks on screen as usual.

## Parts

| File | Job |
|---|---|
| `brain.py` | Decides what you mean, always as JSON |
| `app.py` | Carries out the decision |
| `sessions.py` | Lists live and closed sessions, opens closed ones |
| `courier.py` | Delivers prompts, starts new sessions |
| `approvals.py`, `server.py` | Hold permission requests until you answer |
| `process.py` | Keeps a Claude process running |

## Test

    python3 -m unittest discover tests
