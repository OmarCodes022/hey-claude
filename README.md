# Claude Voice

Claude on your Mac, hands-free. Say "Claude", wait for the sound, and talk.

![Every state of the pop-up](docs/popup-states.png)

It hears its name on your Mac, starts Claude Code's own voice call, and decides when that call may listen. Claude does the
rest: it talks, thinks, and works with your accounts, apps, files, browser and sessions.

- **One rule:** it listens for 4 seconds after its name, and after its answer. Any other time, say "Claude", also to
  interrupt it.
- **Dismiss** ends the talking, and the work goes on. **Stop** ends everything. By voice, shortcut or click.
- **Permissions** by a spoken yes or no.

## Run

    voice/build.sh && open "build/new/Claude Voice.app"
    voice/tests/run.sh

Needs macOS 26, Apple's command line tools, and Claude Code with a Claude login. It also needs a trained sound of the name,
which is not in this repository. Without it, start with the shortcut or a click.

## More

| Where | What |
|---|---|
| [voice/README.md](voice/README.md) | How it behaves, settings, and the parts |
| [docs/how-it-works.html](docs/how-it-works.html) | A diagram of all of it, with every exception |
| [PLAN.md](PLAN.md) | The idea, and what the tests taught |
| [HANDOFF.md](HANDOFF.md) | Where it stands, what is not proven, and what comes next |
| `hands-app/` | Works Mac apps by the names of their buttons. It moves to its own repository |
