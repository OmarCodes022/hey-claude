import Foundation

// Every situation that must feel right, without sound or Claude. Run: tests/run.sh

var failures = 0
func check(_ what: String, _ isTrue: Bool, line: Int = #line) {
    if !isTrue { failures += 1; print("FAILED line \(line): \(what)") }
}

/// Plays a story in small steps of time, and keeps what the flow wanted.
struct Story {
    var flow = Flow(), now = 1_000.0, talk = Flow.Talk.listening, busy = false, actions: [Flow.Action] = []
    init(_ talk: Flow.Talk = .listening) { self.talk = talk; run(0.1) }
    mutating func run(_ seconds: Double, voice: Bool = false) {
        for _ in 0..<Int((seconds / 0.05).rounded()) { now += 0.05; actions += flow.update(talk, isBusy: busy, isVoice: voice, at: now) }
    }
    mutating func call() { actions += flow.called(at: now) }
    mutating func user(_ seconds: Double = 2) { run(seconds, voice: true); run(0.7) }
    mutating func claude(_ seconds: Double = 2) { talk = .thinking; run(0.2); talk = .speaking; run(seconds); talk = .listening; run(0.1) }
}

// The one rule: it listens for 4 seconds after its name, and after it talked

var s = Story()
check("ears are closed until it is called", !s.flow.isOpen)
s.talk = .speaking; s.run(20, voice: true); check("no sound interrupts it while it talks", !s.flow.isOpen)
s.call(); check("only its name does", s.flow.isOpen && s.flow.isSilent && s.actions.last == .openEars)
s.run(9, voice: true); check("then you can go on, and it stays quiet", s.flow.isOpen && s.flow.isSilent)
s.talk = .listening; s.run(3.8); check("it listens for 4 seconds after", s.flow.isOpen)
s.run(0.4); check("not longer", !s.flow.isOpen)

s = Story(); s.call(); check("a sound and open ears", s.actions == [.chime, .openEars])
s.run(3.8); check("the same 4 seconds after its name", s.flow.isOpen)
s.call(); check("no second sound while it listens", s.actions.filter { $0 == .chime }.count == 1)
s.run(4.2); check("nothing said: closed", !s.flow.isOpen)

s = Story(); s.call(); s.user(15); check("a long request is not cut off", s.flow.isOpen)
for _ in 0..<12 { s.user(9) }; check("not even one of two minutes, with short pauses", s.flow.isOpen)
s.claude(); s.run(3); s.user(4); check("nor is going on", s.flow.isOpen)
s.run(3); check("a pause while you think gets the same 4 seconds", s.flow.isOpen)
s.user(1); s.run(3); check("every time", s.flow.isOpen); s.run(1); check("but not more", !s.flow.isOpen)

s = Story(); s.call(); s.user(); s.busy = true; s.claude(); s.run(3.7); check("the same after \"on it\"", s.flow.isOpen)
s.run(0.5); check("closed while it works", !s.flow.isOpen)
s.run(60, voice: true); check("a chat with a friend changes nothing", !s.flow.isOpen)
s.call(); check("you can always call it", s.flow.isOpen); s.run(5)
s.busy = false; s.claude(); check("the same after a result", s.flow.isOpen)
s = Story(); s.call(); s.run(60, voice: true); check("a noisy room does not keep them open", !s.flow.isOpen)

s = Story(); s.flow.wait = 0; s.call(); s.run(3.8); check("without waiting, the name still gives you time", s.flow.isOpen)
s.user(); s.talk = .speaking; s.run(1); s.call(); check("and you can interrupt", s.flow.isOpen)
s.run(5); s.talk = .listening; s.run(5); s.claude(); check("but it ends with its last word", !s.flow.isOpen)

// The call

s = Story(.off); s.call(); check("the call starts, without a sound yet", s.actions == [.startCall, .openEars])
s.talk = .connecting; s.run(5); s.talk = .listening; s.run(0.1); check("the sound comes when it can hear you", s.actions.last == .chime)
s.run(3.7); check("the time counts from then", s.flow.isOpen)
s.talk = .off; s.run(0.1); check("a lost call closes them", !s.flow.isOpen)
s = Story(); s.call(); s.run(30); check("no hang up too early", !s.actions.contains(.hangUp))
s.run(105); check("the call ends by itself", s.actions.contains(.hangUp))
s = Story(); s.busy = true; s.run(900); check("not while it works", !s.actions.contains(.hangUp))
s = Story(.off); s.call(); s.talk = .connecting; s.run(11); check("it waits for a slow call", s.flow.isOpen)
s.run(2); check("but not forever", !s.flow.isOpen && s.actions.last == .failed && !s.actions.contains(.chime))
s = Story(.off); s.call(); s.run(13); check("also when nothing happens at all", s.actions.last == .failed)

// Dismiss and stop

s = Story(); s.busy = true; s.talk = .speaking; s.run(1)
s.actions += s.flow.dismiss(at: s.now); s.run(3); check("what it was saying is not heard", s.flow.isSilent && !s.flow.isOpen)
s.talk = .listening; s.run(0.2); check("and it does not listen after that", !s.flow.isOpen && !s.flow.isSilent)
s.busy = false; s.claude(); check("the next result is heard again", s.flow.isOpen)

s = Story(); s.busy = true; s.claude(); s.run(2); s.actions += s.flow.dismiss(at: s.now, for: 4); check("dismissed while it works", !s.flow.isOpen)
s.talk = .speaking; s.run(1); check("other words are not heard", s.flow.isSilent); s.talk = .listening; s.run(0.5)
s.busy = false; s.flow.expectResult(); s.talk = .speaking; s.run(1); check("but the result is, even a second later", !s.flow.isSilent)

s = Story(); s.call(); s.user(); s.actions += s.flow.dismiss(at: s.now, for: 4); check("cancel closes them", !s.flow.isOpen)
s.talk = .thinking; s.run(0.3); s.talk = .speaking; s.run(1); check("its reply to that is not heard", s.flow.isSilent && !s.flow.isOpen)
s.talk = .listening; s.run(4); check("then it is normal again", !s.flow.isSilent && !s.flow.isOpen)
s.call(); check("the name always works", s.flow.isOpen && !s.flow.isSilent)

s = Story(); s.talk = .speaking; s.run(3); s.call(); s.run(1); check("the name cuts it short", s.flow.isSilent && s.flow.isOpen)
s.talk = .listening; s.run(3.7); check("and you have time to talk", s.flow.isOpen && !s.flow.isSilent)

s.flow.said("Yes, I can hear you loud and clear.")
check("its own words", s.flow.isEcho("I can hear you loud")); check("yours", !s.flow.isEcho("Clear.") && !s.flow.isEcho("Can you open Discord?"))

for (said, command) in [("Cancel.", Command.dismiss), ("Never mind.", .dismiss), ("Shut the fuck up.", .dismiss), ("Claude, be quiet, please.", .dismiss), ("Cancel, stop.", .stop),
                        ("Stop!", .stop), ("No, stop. Stop.", .stop), ("Stop everything.", .stop)] as [(String, Command)] { check(said, Command(said) == command) }
for said in ["Stop the music.", "Cancel my meeting tomorrow.", "Okay.", "", "Yes.", "Stop, and then open Discord.", "No."] { check(said, Command(said) == nil) }

// Shortcuts

check("written in any way", Shortcut("Ctrl + Alt + C") == Shortcut("control+option+c") && Shortcut("esc") == Shortcut("escape"))
check("shown like in a menu", Shortcut("control+option+c")?.label == "\u{2303}\u{2325}C" && Shortcut("command+shift+space")?.label == "\u{21E7}\u{2318}Space")
for text in ["c", "shift+c", "space", "control+", "", "banana", "control+banana+c"] { check("not \(text)", Shortcut(text) == nil) }
for text in ["f5", "escape", "command+1", "option+up"] { check(text, Shortcut(text) != nil) }
check("terminals keep Control-C", Shortcut("control+c")!.belongsToTerminals && !Shortcut("control+option+c")!.belongsToTerminals)

var (keys, problems) = HotKeys.read([:])
check("the usual ones", keys.count == 3 && problems.isEmpty && keys[.stop]?.label == "\u{2303}C")
(keys, problems) = HotKeys.read(["talk": "f6", "stop": "off"])
check("your own, and one switched off", keys[.talk]?.label == "F6" && keys[.stop] == nil && keys[.dismiss]?.label == "esc" && problems.isEmpty)
(keys, problems) = HotKeys.read(["talk": "x", "stop": "escape"])
check("wrong or twice: the usual one, and it says so", keys[.talk]?.label == "\u{2303}\u{2325}C" && keys[.stop]?.label == "\u{2303}C" && problems.count == 2)

// What the screen says

let status = "  ✔ Call · listening · ctrl+x m to mute · ctrl+x h to hang up"
check("listening", Session.read([status]).talk == .listening)
check("muted and speaking", Session.read(["  ◯ Call muted · speaking · ctrl+x m to unmute · ctrl+x h to hang up"]).talk == .speaking)
check("muted", Session.read(["  ◯ Call muted · ctrl+x m to unmute · ctrl+x h to hang up"]).isMuted)
check("no call", Session.read(["❯ hello"]).talk == .off)
check("busy", Session.read(["  auto mode on (shift+tab to cycle) · esc to interrupt"]).isBusy)
check("a background agent", Session.read(["  ◯ general-purpose  Run tick loop command             9s · ↓ 42.1k tokens"]).isWorking)
check("one that ended", !Session.read(["  ◯ general-purpose  Run tick loop command     stopped · 13s · ↓ 42.1k tokens", status]).isWorking)
var steady = Steady()
let talking = Session.read(["  ◯ Call muted · speaking · ctrl+x m to unmute · ctrl+x h to hang up", "  manual mode on · esc to interrupt"]), half = Session.read(["❯ "])
check("a half drawn screen changes nothing", steady.settle(half, after: talking, at: 10).talk == .speaking && steady.settle(half, after: talking, at: 10.3).isWorking)
check("and it is forgotten once all is back", steady.settle(talking, after: talking, at: 10.4) == talking && steady.settle(half, after: talking, at: 11).talk == .speaking)
check("a call that stays away is over", steady.settle(half, after: talking, at: 11.6).talk == .off)
check("a list to choose from is not ready", !Session.read(["❯ 1. No, exit", "  Enter to confirm · Esc to cancel"]).isReady)
check("the locked Mac is off until you turn it on", !Permissions.hook(whileLocked: false).contains("voiceRequestsWhileLocked"))
check("and on after that", Permissions.hook(whileLocked: true).contains("\"voiceRequestsWhileLocked\":true"))
check("the reply to the briefing", Briefing.isReply("labubu Ready.") && !Briefing.isReply("The file is ready, and I sent it to them as you asked."))
var job = Job(); job.start(at: 10); job.update(isWorking: true, talkStart: 10.3, talkEnd: 12, at: 12)
check("its first words are not the result", job.isOpen && job.isOnlyStart(10.3, at: 12))
job.done(at: 13); job.update(isWorking: false, talkStart: 10.3, talkEnd: 12, at: 16); check("done, but not told yet", job.isOpen)
check("then its words get a screen", !job.isOnlyStart(17, at: 17.1)); job.update(isWorking: false, talkStart: 17, talkEnd: 17, at: 17); check("told", !job.isOpen)
job.start(at: 20); job.update(isWorking: false, talkStart: 20.2, talkEnd: 21, at: 24); check("a job that ends without a word", !job.isOpen)
s = Story(); s.call(); s.user(); s.actions += s.flow.close(); s.busy = true
s.talk = .speaking; for _ in 0..<20 { s.now += 0.05; s.actions += s.flow.update(.speaking, isBusy: true, isVoice: false, hasJob: true, at: s.now) }
s.talk = .listening; for _ in 0..<20 { s.now += 0.05; s.actions += s.flow.update(.listening, isBusy: true, isVoice: true, hasJob: true, at: s.now) }
check("while it works only its name opens the ears", !s.flow.isOpen); s.call(); check("and that does at once", s.flow.isOpen)
var hover = Hover()
let small = CGRect(x: 100, y: 0, width: 200, height: 60), large = CGRect(x: 50, y: 0, width: 300, height: 200)
hover.update(CGPoint(x: 90, y: 30), on: small); check("next to it is not on it", !hover.isOn)
hover.update(CGPoint(x: 101, y: 30), on: small); hover.update(CGPoint(x: 101, y: 30), on: large); check("it grows under the mouse", hover.isOn)
hover.update(CGPoint(x: 60, y: 150), on: small); check("and does not flicker when it shrinks again", hover.isOn)
hover.update(CGPoint(x: 20, y: 150), on: small); check("until you really leave", !hover.isOn)
check("captions show the last words", Captions.end(of: "one two three four", longest: 11) == "\u{2026} three four" && Captions.end(of: "short") == "short")
check("the briefing is one line", !Briefing.voice.contains("\n"))
check("needs a key", Session.read(["  enter to confirm · esc to cancel"]).needsClick)

var grid = Grid(rows: 3, columns: 10)
grid.feed("hello\r\n\u{1B}[2Kwor"); grid.feed("ld\u{1B}[1;1HJ\u{1B}"); grid.feed("[3;4Hx\u{1B}]0;title\u{07}y")
check("cursor codes, also cut in two", grid.lines == ["Jello     ", "world     ", "   xy     "])
grid.feed("\r\nz"); check("it scrolls", grid.lines[1].hasPrefix("   xy") && grid.lines[2].hasPrefix("z"))

// Permissions

for yes in ["Yes.", "Yeah, go ahead.", "Okay", "Sure", "yes yes", "Yes, please."] { check(yes, Listener.meaning(of: yes) == true) }
for no in ["No.", "No, don't do that.", "Not now", "Don't.", "yes no wait don't"] { check(no, Listener.meaning(of: no) == false) }
for no in ["Yeah, no.", "Yes, no", "Okay, no", "Sure, cancel", "Yeah, stop.", "Okay wait", "No, yes", "Hold on"] { check(no, Listener.meaning(of: no) == false) }
check("an answer that was played", Playback.isSource([0.7, 0.8, 0.6]))
check("your answer over music", !Playback.isSource([0.6, 0.3, 0.2]))
check("your answer in silence", !Playback.isSource([0, 0]) && !Playback.isSource([]))
for other in ["", "So what are we having for dinner tonight", "Pizza"] { check(other, Listener.meaning(of: other) == nil) }

let slack = Step(tool: "mcp__claude_ai_Slack__slack_send_message", input: ["text": "hi"])
check("in words: \(slack.title)", slack.title == "use Slack to send message" && !slack.isSerious)
let push = Step(tool: "Bash", input: ["command": "git push origin main"])
check("a push is always asked", push.isSerious && push.title == "run a git push command")
check("Claude's own card is a click", Step(tool: "mcp__computer-use__request_access", input: [:]).isClickOnly)
let write = Step(tool: "Write", input: ["file_path": "/tmp/a b.txt"])
check("one question", Step.question(for: [slack, slack]) == "I need to use Slack to send message. Is that fine?")
check("one question for many", Step.question(for: [slack, push, write]) == "I need to use Slack to send message, run a git push command, and 1 more thing. Is that fine?")

print(failures == 0 ? "All good" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
