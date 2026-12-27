import Foundation

/// Claude Code can lose its sign-in, and without it there is no call. It only says so on its hidden screen.
extension Controller {
    func askToSignIn() { tell("Claude Code is not signed in with your Claude plan", more: .signIn) }

    /// Anthropic's own page, in your browser. Nothing of that goes through this app. Pressed again, it opens again: you may have closed the page.
    func signIn() {
        signIns += 1
        let mine = signIns
        tell("Finish it in your browser", until: { [weak self] in self?.signIns != mine })
        Task {
            let isIn = await Checks.signIn()
            guard isIn || mine == signIns else { return }  // a later one is still open
            signIns += 1
            guard isIn else { return askToSignIn() }
            restartsSoon = true  // it reads its sign-in when it starts
            tell("Signed in. \(settings.howToCall)")
        }
    }
}
