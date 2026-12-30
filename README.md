<div align="center">
  <img src="docs/images/icon.png" width="136" alt="The logo: an armchair with a voice in its back">
  <h1>Hey Claude</h1>
  <p><strong>Just talk.</strong><br>Your Mac, hands-free. Ask out loud, and Claude does it.</p>
  <p>
    <a href="#install"><strong>Install</strong></a> ·
    <a href="https://omarcodes022.github.io/hey-claude/">Website</a> ·
    <a href="docs/guide.md">Guide</a> ·
    <a href="docs/how-it-works.md">How it works</a>
  </p>
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/film-still.webp">
    <img src="docs/images/film.webp" width="830" alt="Somebody asks from an armchair, and the computer across the room does it: photos, the calendar, a message, the downloads">
  </picture>
</div>

<br>

Say **"Claude"** from wherever you are, and ask. It works in your apps, your files and your browser, and tells you out loud what came of it.
It is your own Claude Code, now with ears and a voice.

<div align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/request-still.webp">
    <img src="docs/images/request.webp" width="680" alt="The pop-up, from the name to the answer">
  </picture>
</div>

## What you can ask

| Say "Claude", then | It uses |
|---|---|
| "What's on my calendar today?" | the accounts you connected to Claude |
| "Play some jazz, and turn it down a bit" | your music app |
| "Tell Sam I'm ten minutes late" | your messages |
| "Put today's photos in a folder called Beach" | your files |
| "What will the weather be like this weekend?" | the web. Nothing opens on your screen |
| "Fix the failing test in my website" | code and commands |

- **It hears its name over the music your Mac plays,** and while it talks. It listens only for that name then, not for a cough or a friend.
- **It works while you do something else,** and on several things at once. Say "dismiss" to make it quiet, and "stop everything" to end it all.
- **You can go on talking.** After an answer it listens for 4 more seconds, without its name.

## It learns your voice

<table>
  <tr>
    <td width="300" align="center"><picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/learning-still.webp">
    <img src="docs/images/learning.webp" width="260" alt="The burst that listens while you say the name">
  </picture></td>
    <td>
      <p><strong>Say "Claude" ten times,</strong> and it knows how you say it. That takes a minute, and the recordings never leave your Mac.</p>
      <p>Do you talk about Claude a lot? Then let it only answer to <strong>"Hey Claude"</strong>. In a loud place, hold a key and talk instead.</p>
    </td>
  </tr>
</table>

## A setup of a few minutes

<div align="center">
  <img src="docs/images/setup.webp" width="410" alt="A page of the setup: three switches, all of them on">
  <img src="docs/images/settings.webp" width="410" alt="The settings: how you talk, its name, and how long it listens">
</div>

## Install

Paste this into Terminal:

```bash
curl -fsSL https://omarcodes022.github.io/hey-claude/install.sh | bash
```

It downloads the finished app, checks its signature, puts it into Applications and opens it. Then the setup shows you the rest. Later it updates itself, when you press Update.
You can [read the script](docs/install.sh) first: it is short.

You need a Mac with an Apple chip, macOS 26 or newer, and [Claude Code](https://code.claude.com) with its voice call, signed in with a Claude plan that has [voice calls](https://code.claude.com/docs/en/desktop#talk-to-claude-in-a-voice-call), like Pro, Max, Ultra or Team.
An API key is not enough. The setup looks for Claude Code, your sign-in and the voice call, and says what is missing.

<details>
<summary>Other ways to install</summary>

**Build it yourself.** You need Apple's command line tools (`xcode-select --install`).

```bash
git clone https://github.com/OmarCodes022/hey-claude.git
cd hey-claude
./install.sh
```

**With a DMG.** It is in the [releases](https://github.com/OmarCodes022/hey-claude/releases/latest). macOS stops an app from a browser that Apple has not checked, so this way takes a few steps more:

1. Open the DMG, and drag the armchair onto **Applications**.
2. Open **Hey Claude** there. macOS says "Not Opened": press **Done**.
3. Go to **System Settings, Privacy & Security**, scroll down, and press **Open Anyway**. Only this once.

</details>

[Updating and removing](docs/guide.md#updating) are in the guide.

## You decide

- **How much it asks** is up to you: it just works without asking, and the setup says so. You can [change that](docs/guide.md#how-much-it-asks) at any time.
- **It listens to anybody it hears,** not only to you. Also [while your Mac is locked](docs/guide.md#while-the-mac-is-locked), once you have turned that on in Claude Code.
- **Listening for its name stays on your Mac.** What it hears after that, and for 4 seconds after its answers, goes to Anthropic, through your own Claude Code. So does what Claude reads on your Mac for you. The app has no server, and nothing about you comes to us.
  [What leaves your Mac](docs/how-it-works.md#what-leaves-your-mac)

## Made with Mitten

<table>
  <tr>
    <td width="110" align="center"><a href="https://github.com/OmarCodes022/mitten"><img src="docs/images/mitten.svg" width="84" alt="The logo of Mitten: a yellow mitten with a pointer on it"></a></td>
    <td><strong><a href="https://github.com/OmarCodes022/mitten">Mitten</a></strong> is our own tool with which Claude sees your screen as text and uses your apps by the names of their buttons. That is why it is fast. It only takes a picture of a window that tells nothing, like a game.
    It is a project of its own, and works with Claude Code without Hey Claude too.</td>
  </tr>
</table>

## More

[Guide](docs/guide.md): every feature and every setting · [How it works](docs/how-it-works.md): what happens inside · [Working on it](voice/README.md): the code

## License

Copyright (C) 2026 OmarCodes022. The code is free software under the [AGPL-3.0](LICENSE): use it, read it, change it and pass it on. If you pass on a changed version, or offer it over a network, its code has to be open under the same license.

The logo, the armchair, is not part of that. The files the app learns a voice with come from others and [keep their own licenses](voice/learning/README.md).

<sub>Hey Claude is an independent project. It is not made or endorsed by Anthropic.</sub>
