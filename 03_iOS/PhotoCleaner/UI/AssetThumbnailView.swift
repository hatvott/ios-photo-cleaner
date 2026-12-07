import SwiftUI
import UIKit

/// Ô vuông hiển thị ảnh, nạp bất đồng bộ từ PhotoKit (không dùng mạng). Kích thước theo khung chứa (aspect 1:1).
/// Không có nhãn VoiceOver riêng: ô chứa (AssetCell, viewer) tự mô tả.
struct AssetThumbnailView: View {
    let id: String
    let library: PhotoLibraryService
    /// Cạnh dài yêu cầu (pixel). 300 đủ cho ô ~100 pt ở 3x.
    var pixelSide: CGFloat = 300
    @State private var image: UIImage?
    @State private var finishedLoading = false
    @State private var loadedId: String?

    var body: some View {
        Color(.secondarySystemFill)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else if finishedLoading {
                    // Ảnh chỉ có trên iCloud (không dùng mạng) hoặc không đọc được.
                    Image(systemName: "icloud.slash")
                        .foregroundStyle(.secondary)
                }
            }
            .clipped()
            .accessibilityHidden(true)
            .task(id: id) {
                // Ô còn sống sau khi đẩy màn khác lên (NavigationStack): task bị hủy rồi chạy lại khi quay về.
                // Đã có ảnh đúng id thì giữ, không nhấp nháy và không nạp lại.
                if loadedId == id, image != nil { return }
                finishedLoading = false
                image = nil
                let loaded = await library.loadDisplayImage(localIdentifier: id, side: pixelSide)
                // Bị hủy giữa chừng trả nil: không phải "ảnh chỉ có trên iCloud", để task chạy lại nạp tiếp.
                if Task.isCancelled { return }
                image = loaded
                loadedId = id
                finishedLoading = true
            }
    }
}
