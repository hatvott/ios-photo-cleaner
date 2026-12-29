import SwiftUI
import UIKit
import PhotoCleanerCore

/// Game Ghép cặp: lưới 3x4, mỗi cặp là một ảnh của người dùng.
struct MemoryGameView: View {
    let ids: [String]
    let onAgain: () -> Void
    @EnvironmentObject private var model: AppViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var engine: MemoryGameEngine
    @State private var images: [Int: UIImage] = [:]
    @State private var seconds = 0
    @State private var recorded = false
    @State private var isRecord = false
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(ids: [String], onAgain: @escaping () -> Void) {
        self.ids = ids
        self.onAgain = onAgain
        var rng = SystemRandomNumberGenerator()
        _engine = State(initialValue: MemoryGameEngine(pairCount: ids.count, using: &rng))
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Steps: \(engine.steps)")
                Spacer()
                Text("Time: \(seconds / 60):\(String(format: "%02d", seconds % 60))")
            }
            .font(.subheadline.monospacedDigit())
            .padding(.horizontal, 20)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(engine.cards.indices, id: \.self) { i in cardView(i) }
            }
            .padding(.horizontal, 16)
            if engine.isComplete { finishedView }
            Spacer(minLength: 0)
        }
        .padding(.top, 8)
        .task { await loadImages() }
        .onReceive(timer) { _ in if !engine.isComplete { seconds += 1 } }
        .onChange(of: engine.isComplete) { done in
            guard done, !recorded else { return }
            recorded = true
            GameStatsStore.update { isRecord = $0.recordMemory(steps: engine.steps) }
        }
    }

    private func cardView(_ i: Int) -> some View {
        let card = engine.cards[i]
        let shown = card.isFaceUp || card.isMatched
        return ZStack {
            RoundedRectangle(cornerRadius: 12).fill(Theme.primary)
                .overlay(Image(systemName: "sparkles").foregroundStyle(.white.opacity(0.8)))
            GamePhoto(image: images[card.pairId])
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .opacity(shown ? 1 : 0)
            if card.isMatched {
                RoundedRectangle(cornerRadius: 12).stroke(Theme.success, lineWidth: 3)
            }
        }
        .frame(minHeight: 96)
        .aspectRatio(0.85, contentMode: .fit)
        .rotation3DEffect(.degrees(reduceMotion || shown ? 0 : 180), axis: (x: 0, y: 1, z: 0))
        .animation(reduceMotion ? .easeInOut(duration: 0.15) : .easeInOut(duration: 0.3), value: shown)
        .contentShape(Rectangle())
        .onTapGesture { tap(i) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown ? Text("Photo card \(card.pairId + 1)") : Text("Face-down card"))
        .accessibilityAddTraits(.isButton)
    }

    private func tap(_ i: Int) {
        let outcome = engine.flip(i)
        if outcome == .mismatch {
            Task {
                try? await Task.sleep(nanoseconds: 800_000_000)
                engine.resolveMismatch()
            }
        }
    }

    private var finishedView: some View {
        VStack(spacing: 8) {
            Text("Done in \(engine.steps) steps").font(.title3.bold())
            if isRecord { Text("New best!").foregroundStyle(Theme.successText) }
            else if let best = GameStatsStore.load().bestMemorySteps { Text("Best: \(best) steps").foregroundStyle(.secondary) }
            Text("Streak: \(GameStatsStore.load().streakDays) days").font(.footnote).foregroundStyle(.secondary)
            Button(action: onAgain) {
                Text("Play again").font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                    .background(Theme.primary, in: Capsule()).foregroundStyle(.white)
            }
            .padding(.horizontal, 24)
        }
        .padding(.top, 8)
    }

    private func loadImages() async {
        let library = model.library
        for (pair, id) in ids.enumerated() {
            if let image = await library.loadDisplayImage(localIdentifier: id, side: 300) { images[pair] = image }
        }
    }
}
