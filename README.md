# Claude Voice

Talk to Claude on your Mac, hands-free. Say its name, wait for the sound, and ask.

![A request, from its name to the answer](docs/images/a-request.png)

It can do what Claude Code can do on your Mac, by voice:

| Say "Claude", and then | |
|---|---|
| "What's on my calendar today?" | with the accounts you connected to Claude |
| "Open Slack" | and other apps |
| "What does the weather look like this weekend?" | from the web |
| "Tell Sam I'm ten minutes late" | in your messages |
| "Fix the failing test in my website project" | code, files and commands |

You can go on with something else while it works. It speaks up when it is done.

## How it behaves

- **One rule:** it listens for 4 seconds after its name, and after its answer. An orange edge means it hears you.
- **To interrupt it, say its name.** Nothing else stops it, so a cough or a friend does not.
- **Dismiss** makes it quiet, and the work goes on. **Stop** ends everything. By voice, with a key, or with a click.
- **When it needs a permission, it asks.** Say yes or no.

![More of what you can see](docs/images/more.png)

[The guide](docs/guide.md) has all of it, with the settings and shortcuts.

## What you need

- A Mac with an Apple chip and macOS 26 or newer
- [Claude Code](https://code.claude.com), signed in with a Claude plan, and with its voice call. Type `/voice call` in Claude Code to see if you have it
- Apple's command line tools: `xcode-select --install`

## Install

```bash
git clone https://github.com/OmarCodes022/claude-voice.git
cd claude-voice
voice/build.sh && open "build/new/Claude Voice.app"
```

macOS asks for the microphone, and for the sound of other apps, so that a video cannot call it.

> **Not ready for everyone yet.** The trained sound of its name is not part of this repository. Until there is one for every
> voice, start it with `Control-Option-C` or a click on the burst in the menu bar.

## Privacy

- Listening for its name, your yes or no, and the live words on the screen all stay on your Mac.
- What you say after the sound goes to Anthropic, as in any voice call with Claude. Only while the edge is orange.
- A log of what was said and done stays on your Mac, in `~/Library/Application Support/Claude Voice/log.txt`.

## More

- [The guide](docs/guide.md): everything it does, settings and shortcuts
- [How it works](docs/how-it-works.md): the parts, with pictures
- [Working on it](voice/README.md): build, test, and what each file does

Claude Voice is an independent project. It is not made or endorsed by Anthropic.
