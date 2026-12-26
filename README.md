<img src="docs/images/icon.png" width="112" alt="The logo: an armchair with a voice in its back">

# Hey Claude

**Just talk.** Your Mac, hands-free: say "Claude", ask out loud, and Claude does it in your apps, files and browser.

![You ask from an armchair, and the computer across the room does it](docs/images/first-page.png)

It is Claude Code with ears and a voice. The app is called Hey Claude, and you call it with **"Claude"**. If you like, it only answers
to "Hey Claude" instead.

## The first minute

1. Say **"Claude"**, and wait for the sound.
2. Ask. An orange edge means that it hears you.
3. Do something else while it works. It speaks up when it is done.
4. Say more within 4 seconds after its answer, or don't.

![A request, from its name to the answer](docs/images/a-request.png)

| Say | It uses |
|---|---|
| "What's on my calendar today?" | the accounts you connected to Claude |
| "Tell Sam I'm ten minutes late" | your messages |
| "What will the weather be like this weekend?" | the web |
| "Put today's photos in a folder called Beach" | your files |
| "Fix the failing test in my website" | code and commands |

**To interrupt it, say its name.** A cough or a friend does not. **"Dismiss"** makes it quiet, and the work goes on. **"Stop"** ends everything.

## How much it may do

Read this before you install it. The setup asks you to give Claude access to your Mac.

- **If you give it, Claude does not ask before it does something.** It changes and deletes files, runs commands and sends messages right away.
  Claude Code advises that only for a Mac you can easily restore, so have a backup.
- **If you choose "Not now", it asks you before risky things,** and you say yes or no.
- **It listens to anybody it hears,** not only to you. Also while your Mac is locked, once Claude Code's own switch for that is on.

You can change all of it at any time: [how much it asks](docs/guide.md#how-much-it-asks) and [the locked Mac](docs/guide.md#while-the-mac-is-locked).

Listening for its name stays on your Mac. What you say after the sound goes to Anthropic, as in any voice call with Claude. More in
[what leaves your Mac](docs/how-it-works.md#what-leaves-your-mac).

## What you need

- A Mac with an Apple chip and macOS 26 or newer
- [Claude Code](https://code.claude.com), signed in with a Claude plan. An API key is not enough
- A version of Claude Code with the voice call. Type `/voice call` in it to see if you have it. It is new, and an update can change it
- Apple's command line tools: `xcode-select --install`

## Install

Open the app **Terminal** and paste these lines, one after another:

```bash
git clone https://github.com/OmarCodes022/hey-claude.git
cd hey-claude
./install.sh
```

It looks at your Mac first and says what is missing. Then it builds the app, puts it into Applications and opens the setup.
`./install.sh --check` only looks, and changes nothing.

[Updating](docs/guide.md#updating), also from the time when the app was called Claude Voice, and [removing](docs/guide.md#removing) are in the guide.

## More

- [Guide](docs/guide.md): everything you can do with it, every setting, and what to do when something does not work
- [How it works](docs/how-it-works.md): the way of a request, how it hears its name, privacy, and limits
- [Working on it](voice/README.md): the code, building and testing
- [Changelog](CHANGELOG.md): what changed, with measurements

Hey Claude is an independent project. It is not made or endorsed by Anthropic.
