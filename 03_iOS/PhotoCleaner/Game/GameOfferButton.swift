import SwiftUI
import PhotoCleanerCore

/// Nút "Chơi trong lúc chờ" ở màn tiến độ quét. Chỉ hiện khi ước tính còn từ 20 giây trở lên; không tự mở game.
struct GameOfferButton: View {
    @EnvironmentObject private var model: AppViewModel
    @State private var startedAt = Date()
    @State private var startFraction = 0.0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 2)) { context in
            // Tiến độ tính từ lúc màn này hiện (quét tiếp sau khi dừng không bị ước tính sai).
            let f = model.coverage.processedFraction
            let eff = startFraction < 1 ? (f - startFraction) / (1 - startFraction) : 0
            if model.hasAccess, ScanGate.shouldOffer(elapsed: context.date.timeIntervalSince(startedAt), processedFraction: eff) {
                Button {
                    model.isGamePresented = true
                } label: {
                    Label("Play while you wait", systemImage: "gamecontroller")
                        .font(.subheadline.bold())
                        .padding(.horizontal, 20)
                        .frame(minHeight: 44)
                        .background(.white.opacity(0.18), in: Capsule())
                }
                .accessibilityIdentifier("dash.play")
            }
        }
        .onAppear {
            startedAt = Date()
            startFraction = model.coverage.processedFraction
        }
    }
}
