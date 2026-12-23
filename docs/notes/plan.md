# Claude Voice: plan for starting from zero

Status: built in `voice/` and in use. The old code is gone, and stays in the Git history. `handoff.md` has the exact state.

## The idea

**Claude already talks, listens and does the work. We only make it hands-free.**

Claude Code has its own voice call. In one session it holds a natural conversation, and it has every tool that session has:
accounts, web, code, browser, Mac control, other sessions. We do not build a voice, a brain or tools. We add what is missing
around the call, and nothing between you and Claude.

## Architecture

```mermaid
flowchart TD
  You -- "Claude" --> App[Claude Voice: wake word, listening, pop-up]
  App -- starts and ends --> Call
  You <-- talk --> Call
  subgraph Session[One ordinary Claude, in a hidden terminal]
    Call[Voice call: listens, talks] <--> Claude[Claude: thinks, works, remembers]
  end
  Claude --> Tools[Mac apps, browser, accounts, code, web, sessions]
```

A call is two Claudes in one: one made for talking, and the session, which gets the work. Both are Anthropic's.

## What we build

1. **Wake word.** Listens on this Mac only, and starts the call. Nothing is sent anywhere before that.
2. **Start and end.** Keeps the session running, starts and hangs up the call, brings both back after a crash or sleep.
3. **Pop-up.** Shows what it hears and does, with Dismiss and Stop.
4. **Permissions by voice.** A must for the user. See below.

## How a call goes

One rule: it listens for 4 seconds after its name, and after its answer. Any other time, say "Claude", also to interrupt it. The pop-up has an orange edge
exactly while it hears you. `how-it-works.html` shows all of it, with every exception.

## Permissions by voice

One short question for the whole piece of work, answered with a plain yes or no, or with a button in the pop-up.

- Claude Code hands each question to our app through its permission hook. This worked in the old version.
- The voice of the call says that something needs a yes. Our app closes the ears of the call and hears the yes or no itself, on
  this Mac. If the call says nothing, the Mac's own voice asks.
- Unclear means no answer, and the buttons stay.
- Claude's card for using a new Mac app stays a click. A yes lasts up to 24 hours.

## What we do not build

Speech to text, a voice, conversation mode, "send", instant music commands, a name list, interrupting, a brain, a job list, helpers, routing rules, Mac control.

## Rules

1. If Claude has it, we use it. We only add what is missing.
2. No code for one kind of request.
3. Our app never decides what you meant and never changes what is said.
4. As few questions as possible. Claude's auto mode is the default.

## Checked on 23 December 2026, on this Mac

| Question | Result |
|---|---|
| Can our app start a call in a hidden terminal? | yes |
| Does it hear itself on the Mac's speakers? | no, not once in about 2 minutes |
| Does it hear itself on a wireless speaker? | yes, at once, and it loops |
| How fast does it answer? | under a second in talk |
| Does saying "hang up" end the call? | yes. Being told to be quiet only makes it sleep until "Hey Claude, wake up" |
| Does it do real work? | yes, it sent a Slack message to the user in about 17 seconds, and took a change while working |
| Does Claude's own Mac control work in a hidden terminal? | yes, in Calculator. A yes for an app lasts up to 24 hours |

## Built and tested on 23 December 2026

The app is in `voice/`: about 2,500 lines of Swift, in place of 6,300 lines before. See its README for how it behaves.

Tested out loud, with a second speaker playing the user, two friends talking, and the call answering:

| Situation | Result |
|---|---|
| "Claude", then a question | answered about a second after it ended, with the call open |
| "Claude", with no call open | loading at once, sound after 2.3 to 3.1 seconds, answers about 2 seconds after the question |
| Friends chat while it works | ignored, and it reported by itself when done |
| Three file changes that need a yes | one question, one yes |
| "No, don't do that" to a delete | not deleted |
| "Claude, stop" | the running command ended |
| Another app uses the microphone | it stepped aside, and came back |
| Name detector during a call | no false wakes in 3 minutes of tricky talk it was not trained on. 12 of 12 names near and far, and whispered |

What the tests taught:

- A muted call still speaks. That is why closed ears can work at all.
- During a call the microphone is 15 times quieter, and AVAudioEngine goes silent. A capture session does not.
- The microphone drops out when a call starts. So the sound only comes once the call can really hear.
- Whatever is typed into the session is reported by the voice like a message from somebody else ("the agent has answered
  in your chat"), whatever we tell it. So no request is typed: the call hears everything, and only after the sound. Only a short briefing is typed, between calls.
- An open call makes sound on its speaker about 6 to 8 dB quieter, so it must not stay open all day.
- Escape does not end background agents. Control-X Control-K twice does.
- Claude has no key to make the call silent. Listening in on its sound with a tap that mutes it works at once.
- The user began to answer its questions within 2 seconds, 6 times out of 6. So 4 seconds is enough, everywhere.
- Predictable beats clever: one rule, no guessing what was a question or whether somebody is still there.
- The app never changes the Mac's speaker. That belongs to the audio router. It only adapts its own listening.
- An open call uses about a quarter of a processor core. It ends after two quiet minutes.

## Next, and what is not proven yet

In `handoff.md`.

## Kept from the old version

The trained wake word files, the voice recordings (local only), and what we learned about sound. Hands moves to its own
project. The rest goes.
