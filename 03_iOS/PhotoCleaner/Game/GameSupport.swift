import Foundation
import Photos
import SwiftUI
import UIKit
import PhotoCleanerCore

/// Điểm cao và chuỗi ngày chơi: chỉ lưu trên máy (UserDefaults).
enum GameStatsStore {
    private static let key = "game.stats.v1"

    static func load() -> GameStats {
        guard let data = UserDefaults.standard.data(forKey: key),
              let stats = try? JSONDecoder().decode(GameStats.self, from: data) else { return GameStats() }
        return stats
    }

    static func save(_ stats: GameStats) {
        if let data = try? JSONEncoder().encode(stats) { UserDefaults.standard.set(data, forKey: key) }
    }

    static func update(_ change: (inout GameStats) -> Void) {
        var stats = load()
        change(&stats)
        save(stats)
    }
}

/// Lịch sử các game đã ra, giữ trong bộ nhớ để không lặp một game quá 2 lần liên tiếp.
enum GameSession {
    static var picker = GamePicker()
}

extension PhotoLibraryService {
    /// Lấy ngẫu nhiên `count` id ảnh từ 600 ảnh mới nhất (đọc lười, chỉ lấy id). Ảnh chỉ có trên iCloud sẽ không hiện (không dùng mạng).
    func sampleImageIdentifiers(count: Int) -> [String] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 600
        let assets = PHAsset.fetchAssets(with: .image, options: options)
        var ids: [String] = []
        ids.reserveCapacity(assets.count)
        assets.enumerateObjects { asset, _, _ in ids.append(asset.localIdentifier) }
        return Array(ids.shuffled().prefix(count))
    }
}

/// Ảnh trong game: nạp từ PhotoKit, có thể làm mờ theo công tắc trong Cài đặt.
struct GamePhoto: View {
    let image: UIImage?
    @AppStorage("game.blur") private var blur = false

    var body: some View {
        Color(.secondarySystemFill)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill().blur(radius: blur ? 18 : 0)
                } else {
                    ProgressView()
                }
            }
            .clipped()
    }
}
