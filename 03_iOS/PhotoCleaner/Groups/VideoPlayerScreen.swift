import AVKit
import SwiftUI

/// Phát một video toàn màn hình, có nút chọn/bỏ chọn xóa. Chỉ phát bản trên máy (không tải từ iCloud).
/// Tách khỏi PhotoViewerView để thanh tua của trình phát không tranh cử chỉ với vuốt chuyển trang.
struct VideoPlayerScreen: View {
    @EnvironmentObject private var model: AppViewModel
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var player: AVPlayer?
    @State private var failure: LocalizedStringKey?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .white.opacity(0.25))
                        .frame(width: 56, height: 48)
                }
                .accessibilityLabel(Text("Close"))
                .accessibilityIdentifier("video.close")
            }
            ZStack {
                if let player {
                    VideoPlayer(player: player)
                        .accessibilityIdentifier("video.player")
                } else if let failure {
                    VStack(spacing: 8) {
                        Image(systemName: "icloud.slash").font(.largeTitle)
                        Text(failure).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.secondary)
                    .padding()
                } else {
                    ProgressView().tint(.white)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let item = model.item(id: id) {
                VStack(spacing: 10) {
                    let size = model.sizeInfo(for: id)
                    Text(verbatim: item.accessibilityDescription(size: size))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    SelectionToggleButton(id: id)
                }
                .padding()
            }
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task(id: id) {
            let result = await model.library.loadPlayerItem(localIdentifier: id)
            switch result {
            case .item(let item):
                let newPlayer = AVPlayer(playerItem: item)
                player = newPlayer
                newPlayer.play()
            case .inCloud:
                failure = "This video is only in iCloud. Download it in the Photos app to play it here."
            case .unavailable:
                failure = "This video could not be loaded."
            case .cancelled:
                break
            }
        }
        .onDisappear { player?.pause() }
    }
}

/// Nút chọn/bỏ chọn xóa dùng chung cho màn xem ảnh lớn và màn phát video.
struct SelectionToggleButton: View {
    @EnvironmentObject private var model: AppViewModel
    let id: String

    var body: some View {
        let isOn = model.isSelected(id)
        Button {
            model.toggle(id)
        } label: {
            Label {
                isOn ? Text("Deselect") : Text("Select for deletion")
            } icon: {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
            }
            .frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(.borderedProminent)
        .tint(isOn ? .red : .accentColor)
        .controlSize(.large)
        .accessibilityValue(isOn ? Text("Selected for deletion") : Text("Not selected"))
    }
}
