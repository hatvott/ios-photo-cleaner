import SwiftUI
import UIKit
import PhotoCleanerCore

/// Game Giữ hay xóa: 30 giây, vuốt phải = giữ, vuốt trái = đánh dấu. Không xóa gì ngay.
struct SwipeGameView: View {
    let ids: [String]
    let onAgain: () -> Void
    @EnvironmentObject private var model: AppViewModel
    @State private var engine: SwipeGameEngine
    @State private var images: [String: UIImage] = [:]
    @State private var drag: CGSize = .zero
    @State private var recorded = false
    @State private var isRecord = false
    @State private var showReview = false
    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    init(ids: [String], onAgain: @escaping () -> Void) {
        self.ids = ids
        self.onAgain = onAgain
        _engine = State(initialValue: SwipeGameEngine(ids: ids))
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Time left: \(Int(engine.remaining.rounded(.up)))s")
                Spacer()
                Text("Score: \(engine.score)")
            }
            .font(.subheadline.monospacedDigit())
            .padding(.horizontal, 20)
            if engine.isFinished { finishedView } else { playView }
            Spacer(minLength: 0)
        }
        .padding(.top, 8)
        .task { await preload() }
        .onReceive(timer) { _ in
            engine.tick(0.1)
            if engine.isFinished { finish() }
        }
        .sheet(isPresented: $showReview) { GameReviewSheet(ids: engine.marked) }
    }

    private var playView: some View {
        VStack(spacing: 16) {
            if let id = engine.current {
                ZStack(alignment: .topLeading) {
                    GamePhoto(image: images[id])
                        .frame(width: 260, height: 340)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                    if drag.width < -30 { label("DELETE", Color.red) }
                    else if drag.width > 30 { label("KEEP", Theme.success) }
                }
                .offset(drag)
                .rotationEffect(.degrees(Double(drag.width) / 20))
                .gesture(
                    DragGesture()
                        .onChanged { drag = $0.translation }
                        .onEnded { value in
                            if value.translation.width > 100 { choose(.keep) }
                            else if value.translation.width < -100 { choose(.delete) }
                            else { withAnimation { drag = .zero } }
                        }
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Photo to review"))
            }
            HStack(spacing: 24) {
                Button { choose(.delete) } label: { buttonLabel("Delete", "xmark", .red) }
                Button { choose(.keep) } label: { buttonLabel("Keep", "checkmark", Theme.success) }
            }
            Text("Marked photos are only added to a list. Nothing is deleted until you confirm.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 24)
        }
    }

    private func label(_ key: LocalizedStringKey, _ color: Color) -> some View {
        Text(key).font(.footnote.bold()).padding(.horizontal, 10).padding(.vertical, 4)
            .background(color, in: RoundedRectangle(cornerRadius: 8)).foregroundStyle(.white).padding(12)
    }

    private func buttonLabel(_ key: LocalizedStringKey, _ icon: String, _ color: Color) -> some View {
        Label(key, systemImage: icon).font(.headline).foregroundStyle(color)
            .padding(.horizontal, 20).frame(minHeight: 48).background(color.opacity(0.12), in: Capsule())
    }

    private func choose(_ choice: SwipeGameEngine.Choice) {
        engine.decide(choice)
        drag = .zero
        if engine.isFinished { finish() }
    }

    private func finish() {
        guard !recorded else { return }
        recorded = true
        GameStatsStore.update { isRecord = $0.recordSwipe(score: engine.score) }
    }

    private var finishedView: some View {
        VStack(spacing: 10) {
            Text("Score: \(engine.score)").font(.title2.bold())
            if isRecord { Text("New best!").foregroundStyle(Theme.successText) }
            else { Text("Best: \(GameStatsStore.load().bestSwipeScore)").foregroundStyle(.secondary) }
            Text("Streak: \(GameStatsStore.load().streakDays) days").font(.footnote).foregroundStyle(.secondary)
            if !engine.marked.isEmpty {
                Button { showReview = true } label: {
                    Text("Review \(engine.marked.count) marked photos").font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color.red.opacity(0.12), in: Capsule()).foregroundStyle(.red)
                }
                .padding(.horizontal, 24)
            }
            Button(action: onAgain) {
                Text("Play again").font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                    .background(Theme.primary, in: Capsule()).foregroundStyle(.white)
            }
            .padding(.horizontal, 24)
        }
        .padding(.top, 24)
    }

    private func preload() async {
        let library = model.library
        for id in ids {
            if Task.isCancelled { return }
            if let image = await library.loadDisplayImage(localIdentifier: id, side: 600) { images[id] = image }
        }
    }
}

/// Xem lại ảnh đã đánh dấu trong game rồi mới xóa (hệ thống vẫn hỏi xác nhận, ảnh vào Recently Deleted).
struct GameReviewSheet: View {
    let ids: [String]
    @EnvironmentObject private var model: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var removed: Set<String> = []

    private var remaining: [String] { ids.filter { !removed.contains($0) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(remaining, id: \.self) { id in
                        AssetThumbnailView(id: id, library: model.library)
                            .overlay(alignment: .topTrailing) {
                                Button { removed.insert(id) } label: {
                                    Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.white, .black.opacity(0.5))
                                        .frame(width: 44, height: 44)
                                }
                                .accessibilityLabel(Text("Remove from list"))
                            }
                    }
                }
                .padding(8)
            }
            .navigationTitle(Text("Marked photos"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                Button(role: .destructive) {
                    let toDelete = remaining
                    Task {
                        let outcome = await model.delete(ids: toDelete)
                        if outcome.deletedCount > 0 { dismiss() }
                    }
                } label: {
                    Text("Delete \(remaining.count) photos").font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(remaining.isEmpty ? Color.gray : Color.red, in: Capsule()).foregroundStyle(.white)
                }
                .disabled(remaining.isEmpty)
                .padding(16).background(.bar)
            }
        }
    }
}
