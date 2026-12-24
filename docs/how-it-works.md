# How it works

Claude already talks, listens and works. Claude Code has a voice call for that. **This app only makes it hands-free:** it hears
the name, starts the call, and decides when the call may listen.

```mermaid
flowchart LR
  You -- "Claude" --> App["This app<br>on your Mac"]
  App -- "opens and closes its ears" --> Call
  You <-- "talk" --> Call["Voice call<br>of Claude Code"]
  Call -- "gives it work" --> Session["Claude Code session<br>in a hidden terminal"]
  Session --> Tools["Files, apps, web,<br>your accounts"]
```

## One request

```mermaid
flowchart TD
  A(["You say its name"]) --> B{"Is a call open?"}
  B -- no --> C["Starts the call, about 3 seconds"] --> D
  B -- yes --> D["Sound. It listens"]
  D --> E{"Does it need work?"}
  E -- no --> H["It answers"]
  E -- yes --> F["It works, and only hears its name"]
  F -- "needs a permission" --> G["Asks you: yes or no"] --> F
  F --> H
  H --> I["It listens for 4 seconds"]
  I -- "you go on" --> E
  I -- "you say nothing" --> J["Only hears its name.<br>After two quiet minutes the call ends"]
```

## Hearing the name

A very small neural network looks at the last second of sound, 12 times a second. It only knows this one word, and nothing it
hears is kept. When it believes that it heard its name, a larger one looks again, and both have to agree. That one also learned what
sighs, coughs and snoring sound like. In the setup, both learn your voice from ten recordings, on your Mac.

- **"Hey Claude":** the second network learns the longer name from ten more recordings. "Claude" alone is one of its counterexamples.
- **In a video:** the app compares the microphone with what other apps play, and ignores a name that came out of the speaker.
- **While Claude talks:** its voice is taken out of the sound, and the same two networks look at what is left. They also listen to
  Claude's clean sound, so Claude cannot call itself.

## Working with Claude Code

Claude Code runs as usual, in a terminal that you do not see. The app types `/voice call` there and reads the screen, to know
whether it listens, thinks, talks or works. What is said comes from the file in which Claude Code keeps the conversation. When
that is late, the Mac writes down the words from the sound.

Permission questions come through a hook of Claude Code. Your yes or no is heard on your Mac.

This depends on the words on Claude Code's screen. When an update changes them, the app needs one too.

## Every state of the pop-up

![Every state of the pop-up](images/every-state.png)
