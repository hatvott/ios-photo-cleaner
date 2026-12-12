import SwiftUI

/// Ô ảnh trong lưới: chạm để chọn/bỏ chọn xóa; nút kính lúp (hoặc hành động VoiceOver "Xem lớn") mở ảnh lớn.
/// Đánh dấu "Giữ" cho ảnh nên giữ, "Xem kỹ" cho ảnh vùng biên.
struct AssetCell: View {
    @EnvironmentObject private var model: AppViewModel
    let item: CleanupItem
    /// Hiện dòng chú thích dưới ảnh (dung lượng, lý do giữ).
    var showCaption = true
    /// Id nhóm chứa ô này; có thì ảnh không phải ảnh giữ cho phép "Giữ ảnh này" (nhấn giữ hoặc VoiceOver).
    var groupId: String? = nil
    let onZoom: () -> Void

    var body: some View {
        let isOn = model.isSelected(item.id)
        let size = model.sizeInfo(for: item.id)
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .topLeading) {
                Button {
                    model.toggle(item.id)
                } label: {
                    AssetThumbnailView(id: item.id, library: model.library)
                        .overlay(alignment: .topTrailing) { selectionMark(isOn) }
                        .overlay(alignment: .bottomLeading) { badges }
                        .overlay {
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(isOn ? Color.red : Color.clear, lineWidth: 3)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(item.accessibilityDescription(size: size)))
                .accessibilityValue(isOn ? Text("Selected for deletion") : Text("Not selected"))
                .accessibilityHint(Text("Double-tap to select or deselect."))
                .accessibilityAction(named: item.isVideo ? Text("Play video") : Text("View full size")) { onZoom() }
                .contextMenu {
                    if let groupId, item.kind.isGrouped, !item.isKeeper {
                        Button { model.makeKeeper(item.id, inGroup: groupId) } label: {
                            Label("Keep this one instead", systemImage: "checkmark.shield")
                        }
                    }
                }

                // Video có nút phát ở giữa thay cho nút phóng to.
                if !item.isVideo {
                    Button(action: onZoom) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.caption.weight(.semibold))
                            .padding(6)
                            .background(.regularMaterial, in: Circle())
                            .padding(6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHidden(true) // VoiceOver dùng hành động "View full size" ở trên.
                }
            }
            .overlay {
                if item.isVideo { PlayButton(action: onZoom) }
            }
            if showCaption { caption(size: size) }
        }
        .background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: CellFramesKey.self,
                    value: [item.id: proxy.frame(in: .named("categoryDragSpace"))]
                )
            }
        )
    }

    private func selectionMark(_ isOn: Bool) -> some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
            .font(.title3)
            .foregroundStyle(Color.white, isOn ? Color.red : Color.black.opacity(0.35))
            .shadow(radius: 1)
            .padding(6)
    }

    @ViewBuilder
    private var badges: some View {
        HStack(spacing: 4) {
            if item.isKeeper {
                Badge(symbol: "checkmark.shield.fill", color: .green, text: Text("Keep"))
            }
            if item.isBorderline {
                Badge(symbol: "exclamationmark.triangle.fill", color: .orange, text: Text("Review"))
            }
        }
        .padding(6)
    }

    private func caption(size: SizeInfo) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(Fmt.size(size.bytes, estimated: !size.isExact))
                .font(.caption)
                .foregroundStyle(.secondary)
            if item.isKeeper, let reason = item.keeperReason {
                Text(reason.shortText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else if item.isVideo, let duration = item.duration, duration > 0 {
                Text(Fmt.duration(duration))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(2)
        .accessibilityHidden(true) // đã nằm trong nhãn của nút ảnh
    }
}

/// Nút phát đặt giữa ảnh đại diện của video (ô lưới, thẻ vuốt, xem ảnh lớn).
struct PlayButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "play.fill")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.black.opacity(0.55), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Play video"))
        .accessibilityIdentifier("cell.play")
    }
}

private struct Badge: View {
    let symbol: String
    let color: Color
    let text: Text

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbol).foregroundStyle(color)
            text.foregroundStyle(.primary)
        }
        .font(.caption2.weight(.semibold))
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(.regularMaterial, in: Capsule())
    }
}
