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
                finishedLoading = false
                image = nil
                image = await library.loadDisplayImage(localIdentifier: id, side: pixelSide)
                finishedLoading = true
            }
    }
}
