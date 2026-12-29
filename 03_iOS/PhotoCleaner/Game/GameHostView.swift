import SwiftUI
import UIKit
import PhotoCleanerCore

/// Khung chứa game chờ quét: chọn ngẫu nhiên Ghép cặp hoặc Giữ hay xóa, hiện banner khi quét xong.
struct GameHostView: View {
    @EnvironmentObject private var model: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var kind: GameKind = .memory
    @State private var ids: [String] = []
    @State private var loading = true
    @State private var round = 0

    private var scanFinished: Bool { !model.isScanning && !model.isDetecting }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            if scanFinished {
                Button { dismiss() } label: {
                    Text("Scan finished. Tap to see results.")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Theme.successText.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(Theme.successText)
                }
                .padding(.horizontal, 16)
            }
            content.frame(maxHeight: .infinity)
        }
        .background(Theme.background.ignoresSafeArea())
        .task { await startRound() }
    }

    private var topBar: some View {
        HStack {
            Text(kind == .memory ? LocalizedStringKey("Match pairs") : LocalizedStringKey("Keep or delete")).font(.headline)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary).frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text("Close"))
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder private var content: some View {
        if loading {
            ProgressView()
        } else if ids.count < (kind == .memory ? 6 : 5) {
            Text("Not enough photos on this iPhone to play.")
                .multilineTextAlignment(.center).padding().foregroundStyle(.secondary)
        } else if kind == .memory {
            MemoryGameView(ids: Array(ids.prefix(6)), onAgain: { Task { await startRound() } }).id(round)
        } else {
            SwipeGameView(ids: ids, onAgain: { Task { await startRound() } }).id(round)
        }
    }

    @MainActor private func startRound() async {
        loading = true
        var rng = SystemRandomNumberGenerator()
        kind = GameSession.picker.next(using: &rng)
        GameStatsStore.update { $0.recordPlay(on: Date()) }
        let library = model.library
        let count = kind == .memory ? 6 : 60
        ids = await Task.detached(priority: .utility) { library.sampleImageIdentifiers(count: count) }.value
        round += 1
        loading = false
    }
}
