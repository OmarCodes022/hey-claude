import SwiftUI

/// Details for the music cards, sent by the Python side.
struct Card: Equatable {
    var title = ""
    var artist = ""
    var isPlaying = true
    var level = 0

    init(_ message: [String: Any] = [:]) {
        title = message["title"] as? String ?? ""
        artist = message["artist"] as? String ?? ""
        isPlaying = message["playing"] as? Bool ?? true
        level = message["level"] as? Int ?? 0
    }
}

/// The rounded square on the left of a card.
private struct Tile: View {
    let symbol: String
    var isBright = true

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(
                LinearGradient(colors: [orange, Color(red: 0.72, green: 0.27, blue: 0.36)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .saturation(isBright ? 1 : 0.25)
            .opacity(isBright ? 1 : 0.7)
    }
}

/// The song that is playing, with bars that move only while it plays.
struct SongCard: View {
    let card: Card
    let time: Double

    var body: some View {
        HStack(spacing: 13) {
            Tile(symbol: "music.note", isBright: card.isPlaying)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white.opacity(0.95))
                Text(card.isPlaying ? card.artist : "Paused  ·  \(card.artist)")
                    .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.55))
            }
            .lineLimit(1)
            HStack(alignment: .center, spacing: 3) {
                ForEach(0..<4) { bar in
                    Capsule().fill(orange.opacity(card.isPlaying ? 1 : 0.45)).frame(width: 3.5, height: height(bar))
                }
            }
            .frame(height: 24)
            .padding(.leading, 8)
        }
    }

    private func height(_ bar: Int) -> CGFloat {
        guard card.isPlaying else { return 4 }
        let position = Double(bar)
        return 13 + 6 * sin(time * (4.2 + position * 0.9) + position * 2) + 3 * sin(time * 7.3 + position)
    }
}

struct VolumeCard: View {
    let level: Int

    var body: some View {
        HStack(spacing: 13) {
            Tile(symbol: level == 0 ? "speaker.slash.fill" : level < 50 ? "speaker.wave.1.fill" : "speaker.wave.3.fill")
            Capsule().fill(.white.opacity(0.14)).frame(width: 150, height: 7)
                .overlay(alignment: .leading) {
                    Capsule().fill(orange).frame(width: max(level == 0 ? 0 : 7, 1.5 * CGFloat(level)))
                }
            Text("\(level)").font(.system(size: 15, weight: .semibold)).monospacedDigit()
                .foregroundStyle(.white.opacity(0.95)).frame(width: 30, alignment: .trailing)
        }
    }
}
