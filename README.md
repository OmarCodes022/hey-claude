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
- [Claude Code](https://code.claude.com), signed in with a Claude plan, and with its voice call. That is new, and may change with any update. Type `/voice call` in Claude Code to see if you have it
- Apple's command line tools: `xcode-select --install`

Not sure? `./install.sh --check` looks at all of it and changes nothing.

## Install

```bash
git clone https://github.com/OmarCodes022/claude-voice.git
cd claude-voice
./install.sh
```

It checks your Mac first and tells you what is missing. Then it builds the app, puts it into Applications and opens the setup: it
checks Claude Code, learns your voice, and lets you try it. Three questions come up that only you can answer:

1. **Microphone:** to hear its name, and you
2. **Sound of other apps:** so that a video cannot call it, and to show what Claude says
3. **Trust the folder** `Claude Voice` in your home folder, where Claude works

To update, run `git pull && ./install.sh`. To remove it, run `./install.sh --remove`. It asks before it removes
your settings and your voice. The folder `Claude Voice` and the chats of Claude Code stay.

Two things change on your Mac besides the app: it makes a signing certificate in your keychain, so that macOS remembers what you allowed.
And if you have hooks that ping when Claude Code is done, they stay quiet in this app. You can turn that off, and removing it undoes it.

In the setup you say "Claude" ten times, and it learns your voice on your Mac. "Hey Claude" can be learned in the settings.

## Privacy

- Listening for its name, your yes or no, and the live words on the screen all stay on your Mac.
- What you say after the sound goes to Anthropic, as in any voice call with Claude. Only while the edge is orange. So does what Claude
  reads and does for you, as in any session of Claude Code.
- A log of what was said and done stays on your Mac, in `~/Library/Application Support/Claude Voice/log.txt`.

## More

- [The guide](docs/guide.md): everything it does, settings and shortcuts
- [How it works](docs/how-it-works.md): the parts, with pictures
- [Working on it](voice/README.md): build, test, and what each file does

Claude Voice is an independent project. It is not made or endorsed by Anthropic.
