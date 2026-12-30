import SwiftUI

/// Say its name ten times. In the setup, and again from the settings.
struct LearnView: View {
    @ObservedObject var model: Model
    var close: (() -> Void)?  // from the settings
    var burst: BigBurst?  // for pictures: one moment of it

    var body: some View {
        let isDone = model.learning == .done, isBusy = model.learning == .working
        SetupStep(model: model, title: "Say \u{201C}\(model.learnsName)\u{201D}", text: "Ten times, the way you would call it, with a short pause after each\(model.learnsLong ? ", and none between the two words" : ""). The recordings stay on this Mac, and are not kept.",
                  next: close == nil ? "Continue" : isDone ? "Done" : "Cancel", isReady: !isBusy && (close != nil || !model.isFirst || model.canBeCalled), go: close, isAlone: close != nil) {
            VStack(spacing: 4) {
                if let burst { burst } else {
                    LivingBurst(level: isBusy || isDone ? 0 : model.level, tries: isDone ? Model.names + 1 : isBusy ? Model.names : model.words.count, isWorking: isBusy)
                }
                HStack(spacing: 9) {
                    ForEach(0..<Model.names, id: \.self) { index in
                        let isSaid = isDone || isBusy || index < model.words.count
                        Circle().fill(isSaid ? orange : .white.opacity(0.15)).frame(width: 13, height: 13)
                            .overlay { if !isSaid, index == model.words.count { Circle().strokeBorder(orange, lineWidth: 2) } }
                    }
                }
                .accessibilityElement().accessibilityLabel(shown(isDone || isBusy ? "All recorded" : "\(model.words.count) of \(Model.names)"))
                Text(model.app.microphone.isAway ? shown("Another app uses the microphone") : model.learnHint).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.75)).padding(.top, 18)
                HStack(spacing: 10) {
                    if model.learning == .failed { Push(title: "Try again") { model.beginLearning() } }
                    if close == nil, model.isHardToLearn, !isDone, !isBusy { Push(title: "Hold a key instead") { model.holdKeyInstead() } }
                }
            }
        }
        .task { model.beginLearning() }
        .onDisappear { model.endLearning() }
    }
}
