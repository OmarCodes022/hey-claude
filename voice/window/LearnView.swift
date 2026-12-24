import SwiftUI

/// Say its name ten times. In the setup, and again from the settings.
struct LearnView: View {
    @ObservedObject var model: Model
    var close: (() -> Void)?  // from the settings

    var body: some View {
        let isDone = model.learning == .done, isBusy = model.learning == .working
        SetupStep(model: model, title: "Say \u{201C}\(model.learnsName)\u{201D}", text: "Ten times, the way you would call it, with a short pause after each\(model.learnsLong ? ", and none between the two words" : ""). The recordings stay on this Mac, and are not kept.",
                  next: isDone ? (close == nil ? "Continue" : "Done") : close == nil ? "Skip" : "Cancel", isReady: !isBusy, go: close, isAlone: close != nil) {
            VStack(spacing: 22) {
                TimelineView(.animation(minimumInterval: 1 / 30)) {
                    Burst(state: isBusy ? .thinking : .listening, level: isBusy || isDone ? 0 : model.level, time: $0.date.timeIntervalSinceReferenceDate).scaleEffect(2.4).frame(width: 96, height: 96)
                }
                HStack(spacing: 9) {
                    ForEach(0..<Model.names, id: \.self) { index in
                        let isSaid = isDone || isBusy || index < model.words.count
                        Circle().fill(isSaid ? orange : .white.opacity(0.15)).frame(width: 13, height: 13)
                            .overlay { if !isSaid, index == model.words.count { Circle().strokeBorder(orange, lineWidth: 2) } }
                    }
                }
                .accessibilityElement().accessibilityLabel(isDone || isBusy ? "All recorded" : "\(model.words.count) of \(Model.names)")
                Text(model.app.microphone.isPaused ? "Another app uses the microphone" : model.learnHint).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                if model.learning == .failed { Push(title: "Try again") { model.beginLearning() } }
            }
        }
        .task { model.beginLearning() }
        .onDisappear { model.endLearning() }
    }
}
