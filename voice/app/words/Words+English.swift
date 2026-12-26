/// Written as people write it. Longer phrases win over the words in them.
extension Words {
    static let english = Words(
        locale: "en-US",
        yes: ["yes", "yeah", "yep", "yup", "sure", "sure thing", "okay", "ok", "all right", "alright", "fine", "allow", "allow it", "allow that", "go ahead", "go for it", "do it",
              "do that", "please do", "approve", "approved", "that's fine", "it's fine", "of course", "absolutely", "definitely", "yes you can", "you can", "yes you may", "you may", "i allow it",
              "i allow that", "sounds good", "no problem", "not a problem"],
        no: ["no", "nope", "nah", "not", "don't", "never", "stop", "cancel", "deny", "refuse", "wait", "hold"],
        dismiss: ["cancel", "dismiss", "dismissed", "you're dismissed", "never mind", "nevermind", "forget it", "quiet", "be quiet", "shut up", "shush", "hush",
                  "stop talking", "stop listening", "not you", "wasn't talking to you", "i wasn't talking to you", "that's all"],
        stop: ["stop", "stop it", "stop that", "stop everything", "stop working", "stop all", "stop the job", "stop the work", "cancel everything", "cancel the job", "abort"],
        polite: ["claude", "please", "um", "uh", "oh", "hey", "well", "just", "now", "then", "thanks", "thank you", "so"],
        fillers: ["okay", "ok", "no", "yeah", "the", "fuck"],
        expected: ["yes", "no", "go ahead", "not now"])
}
