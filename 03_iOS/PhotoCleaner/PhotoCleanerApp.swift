import SwiftUI
import PhotoCleanerCore

/// Gom các dịch vụ dùng chung. Tạo 1 lần khi app khởi động.
final class AppEnvironment {
    let thresholds: Thresholds
    let library: PhotoLibraryService
    let store: IndexStore
    let featurePrints: FeaturePrintService
    let coordinator: ScanCoordinator
    let detection: DetectionService
    let sizeRefiner: SizeRefiner

    init(thresholds: Thresholds, store: IndexStore) {
        self.thresholds = thresholds
        self.store = store
        let library = PhotoLibraryService(thumbnailLongSide: CGFloat(thresholds.thumbnailLongSide))
        self.library = library
        let featurePrints = FeaturePrintService(library: library, store: store)
        self.featurePrints = featurePrints
        self.coordinator = ScanCoordinator(
            library: library,
            store: store,
            config: ScanConfig(
                algoVersion: thresholds.algorithmVersion, blurGrid: thresholds.blurGrid,
                blurSide: thresholds.blurNormalizedSide
            )
        )
        self.detection = DetectionService(store: store, featurePrints: featurePrints, thresholds: thresholds)
        self.sizeRefiner = SizeRefiner(library: library, store: store)
    }

    static func make() throws -> AppEnvironment {
        AppEnvironment(thresholds: loadThresholds(), store: try IndexStore.defaultStore())
    }

    /// Đọc thresholds.json trong bundle; lỗi thì dùng giá trị tạm trong code.
    static func loadThresholds() -> Thresholds {
        guard let url = Bundle.main.url(forResource: "thresholds", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? Thresholds.decode(from: data)
        else { return Thresholds.fallback }
        return decoded
    }
}

@main
struct PhotoCleanerApp: App {
    private let startup: Result<AppEnvironment, Error>
    // Tạo ngay khi app khởi động (không tạo lười): StoreService phải nghe Transaction.updates từ đầu. Xem Store/TICH_HOP.md.
    // TODO(Mac): kiểm @StateObject với lớp @MainActor biên dịch sạch ở Swift 5.9 (strict concurrency targeted).
    @StateObject private var store = StoreService()
    @StateObject private var quota = DeletionQuota()

    init() {
        let result = Result { try AppEnvironment.make() }
        startup = result
        if case .success(let environment) = result {
            BackgroundScan.register(coordinator: environment.coordinator)
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch startup {
                case .success(let environment):
                    RootView(env: environment)
                case .failure(let error):
                    Text("Could not open the photo index: \(error.localizedDescription)")
                        .padding()
                }
            }
            .environmentObject(store)
            .environmentObject(quota)
            // Phát ngay giá trị hiện tại, rồi mỗi lần đổi: mở khóa thì DeletionQuota thôi giới hạn.
            .onReceive(store.$isUnlocked) { quota.isUnlocked = $0 }
        }
    }
}
