import SwiftUI

/// One click for the usual lengths, or a time of your own. While it is paused, it only says until when, and how to go on.
struct PauseCard: View {
    @ObservedObject var model: Model
    @State private var isChoosing = false
    @State private var time = Pause.next(8, 0)

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            Card {
                if let end = model.app.pausedUntil {
                    Row(title: "Paused until \(Pause.text(end))", detail: "It hears nothing for another \(Pause.left(end))") {
                        Push(title: "Go on", kind: .main) { pause(until: nil) }
                    }
                } else {
                    Row(title: "Pause", detail: "It hears nothing at all") {
                        HStack(spacing: 6) {
                            Push(title: "1 hour", isSmall: true) { pause(until: .now + Pause.hour) }
                            Push(title: "4 hours", isSmall: true) { pause(until: .now + 4 * Pause.hour) }
                            Push(title: "1 day", isSmall: true) { pause(until: .now + Pause.day) }
                            Push(title: "Until\u{2026}", isSmall: true) { isChoosing.toggle() }
                        }
                    }
                    if isChoosing {
                        Line()
                        Row(title: "Until \(Pause.text(chosen))", detail: "That is in \(Pause.left(chosen))") {
                            HStack(spacing: 10) {
                                DatePicker(shown("Until"), selection: $time, displayedComponents: .hourAndMinute).datePickerStyle(.stepperField).labelsHidden().controlSize(.large).environment(\.locale, Phrase.locale)
                                Push(title: "Pause", kind: .main) { pause(until: chosen) }
                            }
                        }
                    }
                }
            }
        }
    }

    /// The next time the clock shows it, so it is always within a day.
    private var chosen: Date {
        let clock = Calendar.current.dateComponents([.hour, .minute], from: time)
        return Pause.next(clock.hour ?? 8, clock.minute ?? 0)
    }

    private func pause(until end: Date?) {
        isChoosing = false
        model.app.pause(until: end)
        model.objectWillChange.send()
    }
}
