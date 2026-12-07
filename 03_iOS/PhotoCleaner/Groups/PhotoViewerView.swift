import SwiftUI
import UIKit

/// Xem ảnh lớn, vuốt qua lại trong danh sách (cả nhóm hoặc cả loại), chụm để phóng, chạm đôi để phóng/thu.
/// Chọn/bỏ chọn xóa ngay trong màn này. Nền đen như app Ảnh của hệ thống.
struct PhotoViewerView: View {
    @EnvironmentObject private var model: AppViewModel
    @Environment(\.dismiss) private var dismiss
    let request: ViewerRequest
    @State private var current: String

    init(request: ViewerRequest) {
        self.request = request
        _current = State(initialValue: request.start)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TabView(selection: $current) {
                // Chỉ trang đang xem và 2 trang kề bên giữ ảnh trong bộ nhớ (ảnh ~2048 px, vuốt qua hàng trăm ảnh sẽ
                // tích tụ hàng trăm MB nếu mỗi trang giữ ảnh của nó mãi).
                let currentIndex = request.ids.firstIndex(of: current) ?? 0
                ForEach(Array(request.ids.enumerated()), id: \.element) { index, id in
                    ZoomableImage(id: id, library: model.library, item: model.item(id: id),
                                  isActive: abs(index - currentIndex) <= 1)
                        .tag(id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()
        }
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.5))
                    .padding(16)
            }
            .accessibilityLabel(Text("Close"))
        }
        .overlay(alignment: .bottom) { infoBar }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var infoBar: some View {
        if let item = model.item(id: current) {
            let size = model.sizeInfo(for: current)
            let isOn = model.isSelected(current)
            VStack(spacing: 10) {
                VStack(spacing: 2) {
                    Text(item.note)
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                    Text(detailText(item: item, size: size))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if let position = positionText {
                        Text(position)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Button {
                    model.toggle(current)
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
            .padding()
            .background(.ultraThinMaterial)
        }
    }

    private var positionText: String? {
        guard request.ids.count > 1, let index = request.ids.firstIndex(of: current) else { return nil }
        return String(localized: "\(index + 1) of \(request.ids.count)", comment: "Vị trí ảnh đang xem; %lld là số thứ tự và tổng")
    }

    private func detailText(item: CleanupItem, size: SizeInfo) -> String {
        var parts: [String] = [Fmt.size(size.bytes, estimated: !size.isExact)]
        if item.pixelWidth > 0 { parts.append("\(item.pixelWidth)×\(item.pixelHeight)") }
        if let date = item.creationDate { parts.append(Fmt.date(date)) }
        return parts.joined(separator: " · ")
    }
}

/// Một trang ảnh có phóng to. Chỉ nạp ảnh từ máy (không dùng mạng): ảnh chỉ có trên iCloud hiện thông báo.
private struct ZoomableImage: View {
    let id: String
    let library: PhotoLibraryService
    let item: CleanupItem?
    /// False khi trang nằm xa trang đang xem: bỏ ảnh để giải phóng bộ nhớ.
    let isActive: Bool
    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?
    @State private var failed = false
    @State private var scale: CGFloat = 1
    @State private var baseScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var baseOffset: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .scaleEffect(scale)
                        .offset(offset)
                        .gesture(zoom(in: geo.size, imageSize: image.size))
                        .gesture(pan(in: geo.size, imageSize: image.size), including: scale > 1 ? .all : .none)
                        .onTapGesture(count: 2) { toggleZoom() }
                        .accessibilityLabel(Text(accessibilityText))
                        .accessibilityAddTraits(.isImage)
                } else if failed {
                    VStack(spacing: 8) {
                        Image(systemName: "icloud.slash").font(.largeTitle)
                        Text("This photo is only in iCloud, or could not be loaded.")
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.secondary)
                    .padding()
                } else {
                    ProgressView().tint(.white)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .task(id: "\(id)|\(isActive)") {
                guard isActive else {
                    image = nil
                    failed = false
                    scale = 1; baseScale = 1
                    resetPan()
                    return
                }
                if image != nil { return }
                // Cạnh tối đa ~2048 px: đủ nét cho màn hình, không nạp ảnh gốc khổng lồ. Sàn 256 phòng khi khung chưa có kích thước.
                let side = min(2048, max(256, max(geo.size.width, geo.size.height) * displayScale))
                let loaded = await library.loadDisplayImage(localIdentifier: id, side: side)
                // Task bị hủy (trang rời khỏi vùng đệm) trả nil: không phải "ảnh chỉ có trên iCloud".
                if Task.isCancelled { return }
                image = loaded
                failed = loaded == nil
            }
        }
    }

    private var accessibilityText: String {
        item?.accessibilityDescription(size: SizeInfo(bytes: item?.byteSize ?? 0, isExact: !(item?.sizeIsEstimated ?? true)))
            ?? String(localized: "Photo", comment: "VoiceOver: loại là ảnh")
    }

    private func zoom(in container: CGSize, imageSize: CGSize) -> some Gesture {
        MagnificationGesture()
            .onChanged { value in
                scale = min(5, max(1, baseScale * value))
                offset = Self.clampedOffset(offset, scale: scale, container: container, imageSize: imageSize)
            }
            .onEnded { _ in
                baseScale = scale
                if scale <= 1 { resetPan() } else { baseOffset = offset }
            }
    }

    private func pan(in container: CGSize, imageSize: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                let raw = CGSize(width: baseOffset.width + value.translation.width,
                                 height: baseOffset.height + value.translation.height)
                offset = Self.clampedOffset(raw, scale: scale, container: container, imageSize: imageSize)
            }
            .onEnded { _ in baseOffset = offset }
    }

    /// Kẹp độ dịch để mép ảnh (đã phóng) không kéo vào trong khung: tính theo kích thước ảnh sau scaledToFit.
    static func clampedOffset(_ offset: CGSize, scale: CGFloat, container: CGSize, imageSize: CGSize) -> CGSize {
        guard container.width > 0, container.height > 0, imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let fit = min(container.width / imageSize.width, container.height / imageSize.height)
        let maxX = max(0, (imageSize.width * fit * scale - container.width) / 2)
        let maxY = max(0, (imageSize.height * fit * scale - container.height) / 2)
        return CGSize(width: min(maxX, max(-maxX, offset.width)),
                      height: min(maxY, max(-maxY, offset.height)))
    }

    private func toggleZoom() {
        withAnimation(.easeInOut(duration: 0.2)) {
            if scale > 1 {
                scale = 1
                baseScale = 1
                resetPan()
            } else {
                scale = 2.5
                baseScale = 2.5
            }
        }
    }

    private func resetPan() {
        offset = .zero
        baseOffset = .zero
    }
}
