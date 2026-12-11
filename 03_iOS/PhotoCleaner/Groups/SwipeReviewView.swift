import SwiftUI
import UIKit
import PhotoCleanerCore

/// Chế độ vuốt (theo SwipeModeContent bản Android): trái = đánh dấu xóa, phải = giữ, hoàn tác được.
/// Không xóa gì ở đây: chỉ đổi lựa chọn, xóa vẫn qua DeletePreviewView và hộp xác nhận của iOS.
struct SwipeReviewView: View {
    @EnvironmentObject private var model: AppViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let kind: CleanupKind
    /// Dựng một lần khi mở màn (giữ nguyên vị trí khi sang màn xem lại rồi quay về).
    @State private var deck: SwipeDeck?
    @GestureState private var drag: CGFloat = 0
    @State private var video: VideoRequest?

    private static let threshold: CGFloat = 100

    private struct VideoRequest: Identifiable {
        let id: String
    }

    var body: some View {
        VStack(spacing: 12) {
            if let deck {
                if let id = deck.current {
                    Text("\(deck.reviewedCount + 1) of \(deck.count)")
                        .font(.headline)
                    card(id: id)
                    feedback(deck)
                    choiceButtons
                    Text("Swipe left to delete, right to keep. Nothing is deleted until you review and confirm.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                } else {
                    finished(deck)
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { SelectionBar(kind: kind) }
        .fullScreenCover(item: $video) { VideoPlayerScreen(id: $0.id) }
        .onAppear {
            if deck == nil {
                deck = SwipeDeck(ids: model.swipeCandidates(for: kind))
            } else {
                deck?.prune { model.item(id: $0) != nil }
            }
        }
    }

    // MARK: - Thẻ ảnh

    private func card(id: String) -> some View {
        let item = model.item(id: id)
        let isOn = model.isSelected(id)
        return SwipeCardImage(id: id, library: model.library)
            .id(id)
            .overlay {
                if item?.isVideo == true {
                    PlayButton { video = VideoRequest(id: id) }
                }
            }
            .overlay(alignment: .topLeading) {
                stamp(Text("Keep"), symbol: "checkmark", color: Theme.success)
                    .opacity(Double(max(0, min(1, drag / Self.threshold))))
            }
            .overlay(alignment: .topTrailing) {
                stamp(Text("Mark to delete"), symbol: "trash", color: .red)
                    .opacity(Double(max(0, min(1, -drag / Self.threshold))))
            }
            .overlay(alignment: .bottom) {
                if isOn {
                    Label {
                        Text("Selected for deletion")
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.red)
                    }
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.regularMaterial, in: Capsule())
                    .padding(8)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .contentShape(Rectangle())
            .offset(x: drag)
            .rotationEffect(.degrees(reduceMotion ? 0 : Double(drag / 20)))
            .gesture(
                DragGesture(minimumDistance: 10)
                    .updating($drag) { value, state, _ in state = value.translation.width }
                    .onEnded { value in
                        if value.translation.width <= -Self.threshold {
                            decide(.delete)
                        } else if value.translation.width >= Self.threshold {
                            decide(.keep)
                        }
                    }
            )
            // Một phần tử duy nhất cho VoiceOver; cử chỉ và nút phát thay bằng các hành động.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: item?.accessibilityDescription(size: model.sizeInfo(for: id)) ?? ""))
            .accessibilityValue(isOn ? Text("Selected for deletion") : Text("Not selected"))
            .accessibilityActions {
                Button("Mark to delete") { decide(.delete) }
                Button("Keep") { decide(.keep) }
                if item?.isVideo == true {
                    Button("Play video") { video = VideoRequest(id: id) }
                }
            }
    }

    private func stamp(_ text: Text, symbol: String, color: Color) -> some View {
        Label {
            text
        } icon: {
            Image(systemName: symbol)
        }
        .font(.headline)
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(color, in: RoundedRectangle(cornerRadius: 10))
        .padding(12)
        .accessibilityHidden(true)
    }

    // MARK: - Nút và hoàn tác

    private var choiceButtons: some View {
        HStack(spacing: 12) {
            Button {
                decide(.delete)
            } label: {
                Label("Mark to delete", systemImage: "trash")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 28)
            }
            .tint(.red)
            .accessibilityIdentifier("swipe.delete")
            Button {
                decide(.keep)
            } label: {
                Label("Keep", systemImage: "checkmark")
                    .frame(maxWidth: .infinity, minHeight: 28)
            }
            .tint(Theme.success)
            .accessibilityIdentifier("swipe.keep")
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }

    /// Quyết định vừa rồi và nút hoàn tác; giữ chỗ khi chưa có để thẻ ảnh không nhảy.
    private func feedback(_ deck: SwipeDeck) -> some View {
        HStack {
            if let choice = deck.lastChoice {
                (choice == .delete ? Text("Marked for deletion") : Text("Kept"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                undo()
            } label: {
                Label("Undo", systemImage: "arrow.uturn.backward")
            }
            .disabled(!deck.canUndo)
            .accessibilityIdentifier("swipe.undo")
        }
        .frame(minHeight: 44)
    }

    @ViewBuilder
    private func finished(_ deck: SwipeDeck) -> some View {
        Spacer()
        if deck.count == 0 {
            Text("Nothing to review here.")
                .foregroundStyle(.secondary)
        } else {
            Text("All reviewed")
                .font(.title2.bold())
            Text("\(deck.markedCount) marked for deletion")
                .foregroundStyle(.secondary)
            feedback(deck)
        }
        Text("Photos marked Keep and favorites are not shown here.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        Spacer()
    }

    private func decide(_ choice: SwipeDeck.Choice) {
        guard let id = deck?.current,
              let change = deck?.decide(choice, wasSelected: model.isSelected(id)) else { return }
        model.setSelected(change.id, change.isSelected)
    }

    private func undo() {
        guard let change = deck?.undo() else { return }
        model.setSelected(change.id, change.isSelected)
    }
}

/// Ảnh lớn trên thẻ vuốt, chỉ lấy bản trên máy.
private struct SwipeCardImage: View {
    let id: String
    let library: PhotoLibraryService
    @State private var image: UIImage?
    @State private var finishedLoading = false

    var body: some View {
        ZStack {
            Color(.secondarySystemFill)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else if finishedLoading {
                VStack(spacing: 8) {
                    Image(systemName: "icloud.slash").font(.largeTitle)
                    Text("This photo is only in iCloud, or could not be loaded.")
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.secondary)
                .padding()
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: id) {
            let loaded = await library.loadDisplayImage(localIdentifier: id, side: 1200)
            if Task.isCancelled { return }
            image = loaded
            finishedLoading = true
        }
    }
}
